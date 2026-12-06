#!/bin/bash
set -euo pipefail

usage() {
  printf 'Usage: %s -n njobs [-s skip] -q queue|local [-d output_dir] (defaults: skip=1, output_dir=$HOME/TIMINGS)\n' "$0" >&2
  exit 2
}

njobs=
skip=1
queue=
output_dir="$HOME/TIMINGS"
while getopts ':n:s:q:d:' option; do
  case $option in
    n) njobs=$OPTARG ;;
    s) skip=$OPTARG ;;
    q) queue=$OPTARG ;;
    d) output_dir=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && "$njobs" =~ ^[1-9][0-9]*$ && "$skip" =~ ^[1-9][0-9]*$ && -n "$queue" && -n "$output_dir" ]] || usage

# Resolve paths relative to the directory where this script is run.
[[ "$output_dir" = /* ]] || output_dir="$PWD/$output_dir"

today=$(date +%F)
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
fds_repo=$(cd -- "$script_dir/../../../fds" && pwd)
source_root=${FIREMODELS:-$(dirname -- "$fds_repo")}
head=$(git -C "$fds_repo" rev-parse --verify HEAD)
if (( njobs > 1 )); then
  history=$(git -C "$fds_repo" log --first-parent --format='%cd %ct %H' \
    --date=format-local:%F "$head")
fi

run_script=$(mktemp -- .buildfdsrevs.sh.XXXXXX)
trap 'rm -f -- "$run_script"' EXIT

{
  printf '%s\n' '#!/bin/bash' 'set -euo pipefail' ''
  printf 'output_dir=%q\n' "$output_dir"
  cat <<'JOB_SCRIPT'
mkdir -p -- "$output_dir"

dispatch_build() {
  local queue=$1 build_date=$3 app_name=$5 job_id
  shift
  if [[ "$queue" == local ]]; then
    bash -s -- "$@" "$output_dir"
    return $?
  fi

  local log_file="$output_dir/slurm-%j_${build_date}_${app_name##*_}.out"
  if job_id=$(sbatch --parsable --partition="$queue" --job-name="buildfds_$build_date" --nodes=1 --ntasks=1 --cpus-per-task=32 \
    --output="$log_file" --error="$log_file" /dev/stdin "$@" "$output_dir"
  ); then
    printf 'Submitted buildfds_%s as Slurm job %s\n' "$build_date" "$job_id"
  else
    printf 'Submission failed for buildfds_%s.\n' "$build_date" >&2
    return 1
  fi
}

run_build() {
  local app_path="$output_dir/$5"
  if [[ -f "$app_path" && -x "$app_path" ]]; then
    printf 'Skipping existing executable %s\n' "$app_path"
    return 0
  fi
  dispatch_build "$@" <<'BUILD_JOB'
#!/bin/bash
set -euo pipefail

source_root=$1
build_date=$2
revision=$3
app_name=$4
target=impi_intel_linux
output_dir=$5
app_path="$output_dir/$app_name"
failure_marker="$output_dir/${app_name}_failed.txt"
build_root=
app_temp=

finish_build() {
  local status=$?
  if (( status != 0 )); then
    : > "$failure_marker" || printf 'Could not write failure marker %s\n' "$failure_marker" >&2
  fi
  rm -rf -- ${build_root:+"$build_root"} || :
  rm -f -- ${app_temp:+"$app_temp"} || :
  exit "$status"
}
trap finish_build EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ -f "$app_path" && -x "$app_path" ]]; then
  printf 'Skipping existing executable %s\n' "$app_path"
  exit 0
fi

scratch_dir="$HOME/FDS_BUILD_SCRATCH"
mkdir -p -- "$scratch_dir"
build_root=$(mktemp -d -- "$scratch_dir/fds-build.XXXXXX")
export FIREMODELS="$build_root"
checkout="$FIREMODELS/fds"
printf 'Build workspace %s\n' "$build_root"

printf 'Building FDS for %s at %s\n' "$build_date" "$revision"
(
  flock -s 9 || {
    printf 'Could not acquire a shared lock on %s/.fds_base.lock.\n' "$scratch_dir" >&2
    exit 1
  }
  cp -a -- "$scratch_dir/fds_base" "$checkout"
  for library in hypre sundials; do
    if [[ -d "$source_root/$library" ]]; then
      cp -a -- "$scratch_dir/${library}_base" "$FIREMODELS/$library"
    fi
  done
) 9<>"$scratch_dir/.fds_base.lock"
git -C "$checkout" checkout --detach "$revision"

for library in hypre sundials; do
  if [[ ! -d "$FIREMODELS/$library" && -d "$source_root/libs/$library" ]]; then
    mkdir -p -- "$FIREMODELS/libs"
    cp -aL -- "$source_root/libs/$library" "$FIREMODELS/libs/"
  fi
done

cd -- "$checkout/Build/$target"
./make_fds.sh

test -x "fds_$target"
mkdir -p -- "$output_dir"
app_temp=$(mktemp -- "$output_dir/.$app_name.XXXXXX")
install -m 755 -- "fds_$target" "$app_temp"
mv -fT -- "$app_temp" "$app_path"
app_temp=
rm -f -- "$failure_marker"
printf 'Saved %s\n' "$app_path"
BUILD_JOB
}
build_failed=0
build_pids=()

wait_for_builds() {
  local pid
  for pid in "${build_pids[@]}"; do
    wait "$pid" || build_failed=1
  done
  build_pids=()
}

start_local_build() {
  run_build "$@" &
  build_pids+=("$!")
  if (( ${#build_pids[@]} == 4 )); then
    wait_for_builds
  fi
}
JOB_SCRIPT

  declare -A scheduled_apps=()
  build_count=0

  for ((job = 0; job < njobs; job++)); do
    ndays=$((job * skip))
    build_date=$(date -u -d "$today $ndays days ago" +%F)
    revision=$head
    if (( job > 0 )); then
      revision=$(awk -v day="$build_date" '
        $1 == day && (!exact || $2 <= earliest) {
          earliest = $2
          exact = $3
        }
        $1 < day && (!previous || $1 > previous_day || ($1 == previous_day && $2 > latest)) {
          previous_day = $1
          latest = $2
          previous = $3
        }
        END { print (exact ? exact : previous) }
      ' <<< "$history")
      if [[ -z "$revision" ]]; then
        printf 'No FDS revision on or before %s in the first-parent history.\n' "$build_date" >&2
        exit 1
      fi
    fi
    app_name=$(git -C "$fds_repo" show -s --format=fds_%cd --date=format:%y_%j "$revision")
    # Multiple dates can select the same executable.
    [[ -z "${scheduled_apps[$app_name]:-}" ]] || continue
    scheduled_apps[$app_name]=1
    build_count=$((build_count + 1))
    if [[ "$queue" == local ]]; then
      printf 'start_local_build %q %q %q %q %q\n' "$queue" "$source_root" "$build_date" "$revision" "$app_name"
    else
      printf 'run_build %q %q %q %q %q || build_failed=1\n' "$queue" "$source_root" "$build_date" "$revision" "$app_name"
    fi
  done
  if [[ "$queue" == local ]]; then
    printf '%s\n' 'wait_for_builds'
  fi
  printf '%s\n' 'exit "$build_failed"'
} > "$run_script"

# Keep the bases stable while jobs copy them, and retain pinned FDS commits.
scratch_dir="$HOME/FDS_BUILD_SCRATCH"
mkdir -p -- "$scratch_dir"
base_dir="$scratch_dir/fds_base"
(
  flock -x 9 || {
    printf 'Could not acquire an exclusive lock on %s/.fds_base.lock.\n' "$scratch_dir" >&2
    exit 1
  }
  staging_dir=$(mktemp -d -- "$scratch_dir/.prepare-bases.XXXXXX")
  trap 'rm -rf -- "$staging_dir"' EXIT
  if [[ ! -e "$base_dir" && ! -L "$base_dir" ]]; then
    git clone --shared --no-checkout -- "$fds_repo" "$staging_dir/fds_base"
    printf '%s\n' '/Build/' '/Source/' |
      git -C "$staging_dir/fds_base" sparse-checkout set --no-cone --stdin
    git -C "$staging_dir/fds_base" checkout --detach "$head"
    git -C "$staging_dir/fds_base" update-ref "refs/fds-builds/$head" "$head"
    mv -T -- "$staging_dir/fds_base" "$base_dir"
  else
    if [[ ! -d "$base_dir/.git" || ! "$(git -C "$base_dir" remote get-url origin)" -ef "$fds_repo" ]]; then
      printf 'FDS base at %s does not match %s.\n' "$base_dir" "$fds_repo" >&2
      exit 1
    fi
    git -C "$base_dir" fetch --no-auto-gc --tags "$fds_repo" "$head:refs/fds-builds/$head"
    git -C "$base_dir" checkout --detach "$head"
  fi

  for dependency in hypre:master sundials:main; do
    library=${dependency%:*}
    branch=${dependency#*:}
    library_repo="$source_root/$library"
    library_base="$scratch_dir/${library}_base"
    [[ -d "$library_repo" ]] || continue

    if [[ ! -e "$library_base" && ! -L "$library_base" ]]; then
      git clone --shared --branch "$branch" -- "$library_repo" "$staging_dir/$library"
      mv -T -- "$staging_dir/$library" "$library_base"
    else
      if [[ ! -d "$library_base/.git" || ! "$(git -C "$library_base" remote get-url origin)" -ef "$library_repo" ]]; then
        printf 'Library base at %s does not match %s.\n' "$library_base" "$library_repo" >&2
        exit 1
      fi
      git -C "$library_base" fetch --no-auto-gc --tags origin "+refs/heads/$branch:refs/remotes/origin/$branch"
      git -C "$library_base" checkout -B "$branch" "refs/remotes/origin/$branch"
    fi
  done
) 9<>"$scratch_dir/.fds_base.lock"

chmod +x -- "$run_script"
mv -fT -- "$run_script" buildfdsrevs.sh
trap - EXIT
if [[ "$queue" == local ]]; then
  printf 'Generated buildfdsrevs.sh with %s local builds (up to four at a time).\n' "$build_count"
else
  printf 'Generated buildfdsrevs.sh with %s Slurm submissions.\n' "$build_count"
fi
