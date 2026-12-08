#!/bin/bash
set -euo pipefail

usage() {
  echo "Usage: $0  -n n [-s s] -q slurm_queue [-d timing_root] [-M maxjobs] [-o]"
  echo "   $0 creates a script used to build versions of fds for a specified number"
  echo "   of fds repo revisions"
  echo ""
  echo "Options:"
  echo "-d root_dir - directory containing FDS and case directories [default: $HOME/TIMINGS]"
  echo "-n n        - create n fds versions, one version per day starting today"
  echo "-M maxjobs  - maximum number of fds versions to build at a time [default: 40]"
  echo "-o          - build FDS with OpenMP and name executables fdso_yy_ddd"
  echo "-q q        - build fds in slurm queue named q"
  echo "-s s        - skip s days per fds version [default: 1]"
  exit 2
}

njobs=
skip=1
queue=
output_dir="$HOME/TIMINGS"
max_jobs=40
target=impi_intel_linux
app_prefix=fds
while getopts 'd:h:M:n:oq:s:' option; do
  case $option in
    d) [[ -n "$OPTARG" ]] || usage; output_dir=$OPTARG ;;
    h) usage ;;
    M) max_jobs=$OPTARG ;;
    n) njobs=$OPTARG ;;
    o) target=impi_intel_linux_openmp; app_prefix=fdso ;;
    q) queue=$OPTARG ;;
    s) skip=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && "$njobs" =~ ^[1-9][0-9]*$ && "$skip" =~ ^[1-9][0-9]*$ && -n "$queue" && "$max_jobs" =~ ^[1-9][0-9]*$ ]] || usage

# Resolve paths relative to the directory where this script is run.
[[ "$output_dir" = /* ]] || output_dir="$PWD/$output_dir"

today=$(date +%F)
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
fds_repo=$(cd -- "$script_dir/../../../fds" && pwd)
source_root=${FIREMODELS:-$(dirname -- "$fds_repo")}
head=$(git -C "$fds_repo" rev-parse --verify HEAD)
history=$(git -C "$fds_repo" log --first-parent --format='%ct %H' "$head")

run_script=$(mktemp -- .buildfdsrevs.sh.XXXXXX)
trap 'rm -f -- "$run_script"' EXIT

{
  printf '%s\n' '#!/bin/bash' 'set -euo pipefail' ''
  printf 'output_dir=%q\n' "$output_dir"
  printf 'max_jobs=%q\n' "$max_jobs"
  printf 'target=%q\n' "$target"
  cat <<'JOB_SCRIPT'
apps_dir="$output_dir/FDSS"
mkdir -p -- "$apps_dir"

wait_for_slurm_slot() {
  local job_count
  while true; do
    if ! job_count=$(squeue --noheader --array --user="$(id -un)" --states=PENDING,RUNNING --format='%i' | wc -l); then
      printf 'Cannot check the Slurm queue. Stopping submissions.\n' >&2
      return 1
    fi
    if (( job_count < max_jobs )); then
      return 0
    fi
    sleep 60 || return 1
  done
}

dispatch_build() {
  local queue=$1 source_root=$2 build_date=$3 revision=$4 app_name=$5 job_name=$6 job_id
  local log_file="$apps_dir/slurm-%j_${build_date}_${app_name##*_}.out"
  if job_id=$(sbatch --parsable --partition="$queue" --job-name="$job_name" --nodes=1 --ntasks=1 --cpus-per-task=16 \
    --output="$log_file" --error="$log_file" /dev/stdin "$source_root" "$build_date" "$revision" "$app_name" "$output_dir" "$target"
  ); then
    printf 'Submitted %s as Slurm job %s\n' "$job_name" "$job_id"
  else
    printf 'Submission failed for %s.\n' "$job_name" >&2
    return 1
  fi
}

run_build() {
  local app_path="$apps_dir/$5"
  if [[ -f "$app_path" && -x "$app_path" ]]; then
    printf 'Skipping existing executable %s\n' "$app_path"
    return 0
  fi
  wait_for_slurm_slot || exit 1
  dispatch_build "$@" <<'BUILD_JOB'
#!/bin/bash
set -euo pipefail

source_root=$1
build_date=$2
revision=$3
app_name=$4
output_dir=$5
target=$6
apps_dir="$output_dir/FDSS"
app_path="$apps_dir/$app_name"
failure_marker="$apps_dir/${app_name^^}_failed"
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
mkdir -p -- "$apps_dir"
app_temp=$(mktemp -- "$apps_dir/.$app_name.XXXXXX")
install -m 755 -- "fds_$target" "$app_temp"
mv -fT -- "$app_temp" "$app_path"
app_temp=
rm -f -- "$failure_marker"
printf 'Saved %s\n' "$app_path"
BUILD_JOB
}
build_failed=0
JOB_SCRIPT

  for ((job = 0; job < njobs; job++)); do
    ndays=$((job * skip))
    day_fields=$(date -d "$today 00:00 $ndays days ago" "+%F ${app_prefix}_%y_%j %s f${app_prefix#fds}%y%m%j")
    read -r build_date app_name day_start job_name <<< "$day_fields"
    # Use the first-parent revision available at local midnight on the build date.
    revision=$(awk -v cutoff="$day_start" '$1 <= cutoff { print $2; exit }' <<< "$history")
    if [[ -z "$revision" ]]; then
      printf 'No FDS revision available at the start of %s in the first-parent history.\n' "$build_date" >&2
      exit 1
    fi
    printf 'run_build %q %q %q %q %q %q || build_failed=1\n' "$queue" "$source_root" "$build_date" "$revision" "$app_name" "$job_name"
  done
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
printf 'Generated buildfdsrevs.sh with %s Slurm submissions.\n' "$njobs"
