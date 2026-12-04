#!/bin/bash
set -euo pipefail

if [[ $# -lt 2 || $# -gt 3 || ! $1 =~ ^[1-9][0-9]*$ || ! $2 =~ ^[1-9][0-9]*$ ||
      ! ${3-0} =~ ^[0-9]+$ ]]; then
  printf 'Usage: %s napps nskip [start_days_ago] (napps and nskip must be positive, start_days_ago defaults to 0)\n' "$0" >&2
  exit 2
fi

napps=$1
nskip=$2
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
fds_repo="$script_dir/../../../fds"
output_dir="$HOME/FDSAPPS"
target=impi_intel_linux
head=$(git -C "$fds_repo" rev-parse --verify HEAD)
start_days_ago=${3-0}
build_date=$(date -d "$start_days_ago days ago" +%F)

build_root=$(mktemp -d)
trap 'rm -rf -- "$build_root"' EXIT
checkout="$build_root/fds"
git clone --shared --no-checkout -- "$fds_repo" "$checkout"
export FIREMODELS="${FIREMODELS:-$(cd -- "$fds_repo/.." && pwd)}"

# Read newest first so the earliest commit wins for each local date.
git -C "$checkout" log --first-parent --format='%cd %ct %H' \
  --date=format-local:%F "$head" | sort -k2,2nr > "$build_root/history"
declare -A first_commit
while read -r commit_date timestamp revision; do
  first_commit[$commit_date]=$revision
  oldest_date=$commit_date
done < "$build_root/history"

mkdir -p -- "$output_dir"
attempted=0
failed=0
revision=${first_commit[$build_date]:-}
if [[ "$start_days_ago" =~ ^0+$ ]]; then
  revision=$head
fi
while (( attempted < napps )); do
  if [[ "$build_date" < "$oldest_date" ]]; then
    printf 'FDS history ended after %s of %s requested builds.\n' "$attempted" "$napps" >&2
    exit 1
  fi
  if [[ -n "$revision" ]]; then
    day_of_year=$(date -d "$build_date" +%j)
    day_number=$((10#$day_of_year - 1))
    app="fds_$day_number"
    if [[ -e "$output_dir/$app" || -L "$output_dir/$app" ]]; then
      printf 'Skipping %s for %s. Already exists.\n' "$app" "$build_date"
    else
      log="$output_dir/${app}_build.out"
      printf 'Building %s for %s at %s\n' "$app" "$build_date" "$revision"
      if (
        printf 'Date: %s\nRevision: %s\nTarget: %s\n' "$build_date" "$revision" "$target"
        git -C "$checkout" checkout --detach --force "$revision" &&
          git -C "$checkout" clean -dxf &&
          cd -- "$checkout/Build/$target" &&
          bash ./make_fds.sh &&
          test -x "fds_$target" &&
          install -m 755 -- "fds_$target" "$output_dir/$app"
      ) > "$log" 2>&1; then
        printf 'Saved %s\n' "$output_dir/$app"
      else
        printf 'Build failed for %s. See %s.\n' "$build_date" "$log" >&2
        failed=1
      fi
    fi
    attempted=$((attempted + 1))
    if (( attempted == napps )); then
      break
    fi
  else
    printf 'No FDS revision on %s. Skipping.\n' "$build_date" >&2
  fi

  build_date=$(date -d "$build_date $nskip days ago" +%F)
  revision=${first_commit[$build_date]:-}
done

exit "$failed"
