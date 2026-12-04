#!/bin/bash
set -euo pipefail

usage() {
  printf 'Usage: %s -n ndays [-n ndays ...] -q queue\n' "$0" >&2
  exit 2
}

offsets=()
queue=
while getopts ':n:q:' option; do
  case $option in
    n)
      [[ $OPTARG =~ ^[0-9]+$ ]] || usage
      offsets+=("$OPTARG")
      ;;
    q) queue=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && ${#offsets[@]} -gt 0 && -n "$queue" ]] || usage

script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
fds_repo=$(cd -- "$script_dir/../../../fds" && pwd)
head=$(git -C "$fds_repo" rev-parse --verify HEAD)

run_script=$(mktemp -- .buildfdsrevs.sh.XXXXXX)
trap 'rm -f -- "$run_script"' EXIT

{
  printf '%s\n' '#!/bin/bash' 'set -euo pipefail' ''
  cat <<'JOB_SCRIPT'
submit_build() {
  local queue=$1 ndays=$2 job_id
  shift 2
  if job_id=$(sbatch --parsable --partition="$queue" --job-name="buildfds_$ndays" --cpus-per-task=4 \
    /dev/stdin "$@" "$ndays" <<'BUILD_JOB'
#!/bin/bash
set -euo pipefail

fds_repo=$1
build_date=$2
revision=$3
ndays=$4
target=impi_intel_linux
output_dir="$HOME/FDSAPPS"
source_root=${FIREMODELS:-$(dirname -- "$fds_repo")}

# Hold one of four node-local slots until the job exits.
node=${SLURMD_NODENAME:-$(hostname)}
lock_dir="/tmp/fds-build-$UID-$node"
(umask 077; mkdir -p -- "$lock_dir")
command -v flock >/dev/null || { echo 'FDS builds require flock.' >&2; exit 1; }

while :; do
  for slot in 1 2 3 4; do
    exec {slot_fd}>>"$lock_dir/slot-$slot"
    if flock -n -E 75 "$slot_fd"; then
      break 2
    else
      lock_status=$?
    fi
    exec {slot_fd}>&-
    if (( lock_status != 75 )); then
      exit "$lock_status"
    fi
  done
  sleep 5
done

build_root=$(mktemp -d -- "${SLURM_TMPDIR:-${TMPDIR:-/tmp}}/fds-build.XXXXXX")
app_temp=
trap 'rm -rf -- "$build_root"; rm -f -- ${app_temp:+"$app_temp"}' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
export FIREMODELS="$build_root"
checkout="$FIREMODELS/fds"

printf 'Building FDS for %s at %s\n' "$build_date" "$revision"
git clone --shared --no-checkout -- "$fds_repo" "$checkout"
git -C "$checkout" checkout --detach "$revision"

# Library build scripts modify their source checkouts and install under FIREMODELS.
for dependency in hypre:master sundials:main; do
  library=${dependency%:*}
  branch=${dependency#*:}
  if [[ -d "$source_root/$library" ]]; then
    git clone --shared --branch "$branch" -- "$source_root/$library" "$FIREMODELS/$library"
  elif [[ -d "$source_root/libs/$library" ]]; then
    mkdir -p -- "$FIREMODELS/libs"
    cp -aL -- "$source_root/libs/$library" "$FIREMODELS/libs/"
  fi
done

cd -- "$checkout/Build/$target"
./make_fds.sh

test -x "fds_$target"
mkdir -p -- "$output_dir"
app_temp=$(mktemp -- "$output_dir/.fds_$ndays.XXXXXX")
install -m 755 -- "fds_$target" "$app_temp"
mv -fT -- "$app_temp" "$output_dir/fds_$ndays"
printf 'Saved %s\n' "$output_dir/fds_$ndays"
BUILD_JOB
  ); then
    printf 'Submitted buildfds_%s for %s as Slurm job %s\n' "$ndays" "$2" "$job_id"
  else
    printf 'Submission failed for buildfds_%s (%s).\n' "$ndays" "$2" >&2
    return 1
  fi
}
submission_failed=0
JOB_SCRIPT

  for ndays in "${offsets[@]}"; do
    build_date=$(date -d "$ndays days ago" +%F)
    revision=$head
    if [[ ! "$ndays" =~ ^0+$ ]]; then
      revision=$(git -C "$fds_repo" log --first-parent --format='%cd %ct %H' \
        --date=format-local:%F "$head" |
        awk -v day="$build_date" '
          $1 == day && (!revision || $2 <= earliest) {
            earliest = $2
            revision = $3
          }
          END { print revision }
        ')
      if [[ -z "$revision" ]]; then
        printf 'No FDS revision on %s in the first-parent history.\n' "$build_date" >&2
        exit 1
      fi
    fi
    printf 'submit_build %q %q %q %q %q || submission_failed=1\n' "$queue" "$ndays" "$fds_repo" "$build_date" "$revision"
  done
  printf '%s\n' 'exit "$submission_failed"'
} > "$run_script"

chmod +x -- "$run_script"
mv -fT -- "$run_script" buildfdsrevs.sh
trap - EXIT
printf 'Generated buildfdsrevs.sh with %s Slurm submissions.\n' "${#offsets[@]}"
