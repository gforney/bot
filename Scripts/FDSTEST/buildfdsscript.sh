#!/bin/bash
set -euo pipefail

usage() {
  printf 'Usage: %s -n ndays -q queue\n' "$0" >&2
  exit 2
}

ndays=
queue=
while getopts ':n:q:' option; do
  case $option in
    n) ndays=$OPTARG ;;
    q) queue=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && "$ndays" =~ ^[0-9]+$ && -n "$queue" ]] || usage

script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
fds_repo=$(cd -- "$script_dir/../../fds" && pwd)
build_date=$(date -d "$ndays days ago" +%F)
head=$(git -C "$fds_repo" rev-parse --verify HEAD)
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

run_script=$(mktemp -- .buildfdsrevs.sh.XXXXXX)
trap 'rm -f -- "$run_script"' EXIT

{
  printf '%s\n' '#!/bin/bash' 'set -euo pipefail' ''
  printf "sbatch --partition=%q --job-name=%q --cpus-per-task=4 /dev/stdin %q %q %q %q <<'BUILD_JOB'\n" \
    "$queue" "buildfds_$ndays" "$fds_repo" "$build_date" "$revision" "$ndays"
  cat <<'JOB_SCRIPT'
#!/bin/bash
set -euo pipefail

fds_repo=$1
build_date=$2
revision=$3
ndays=$4
target=impi_intel_linux
output_dir="$HOME/FDSAPPS"
export FIREMODELS="${FIREMODELS:-$(dirname -- "$fds_repo")}"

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

build_root=$(mktemp -d)
app_temp=
trap 'rm -rf -- "$build_root"; rm -f -- ${app_temp:+"$app_temp"}' EXIT
checkout="$build_root/fds"

printf 'Building FDS for %s at %s\n' "$build_date" "$revision"
git clone --shared --no-checkout -- "$fds_repo" "$checkout"
git -C "$checkout" checkout --detach "$revision"
cd -- "$checkout/Build/$target"
./make_fds.sh

test -x "fds_$target"
mkdir -p -- "$output_dir"
app_temp=$(mktemp -- "$output_dir/.fds_$ndays.XXXXXX")
install -m 755 -- "fds_$target" "$app_temp"
mv -fT -- "$app_temp" "$output_dir/fds_$ndays"
printf 'Saved %s\n' "$output_dir/fds_$ndays"
BUILD_JOB
JOB_SCRIPT
} > "$run_script"

chmod +x -- "$run_script"
mv -fT -- "$run_script" buildfdsrevs.sh
trap - EXIT
