#!/bin/bash
set -euo pipefail

# Directory settings
script_dir=$(cd -- "$(dirname -- "$0")" && pwd)
workspace_dir=$(cd -- "$script_dir/../../.." && pwd)
runs_dir="$HOME/TIMINGS"
fds_repo="${FIREMODELS:-$workspace_dir}/fds"
wiki_dir="$workspace_dir/gtestwiki"
wiki_page=Fds-Times.md


usage() {
  echo "Usage: $0 [-d caseroot] -b basename [-o Fds-Times.md] [-C]"
  echo "Writes FDS run times to a Markdown table."
  echo ""
  echo "Options:"
  echo " -b basename     Base name of the FDS input file, such as casename"
  echo " -C              Copy the generated wiki to gtestwiki, commit and push"
  echo " -d caseroot     Directory containing the case run folders [default: \$HOME/TIMINGS]"
  echo "                Example: \$HOME/TIMINGS/FDS006/CASENAME for casename.fds"
  echo " -o Fds-Times.md  Output Markdown file [default: Fds-Times.md]"
  exit 2
}

basename=
output_file=$wiki_page
commit_wiki=0
while getopts ':d:b:o:C' option; do
  case $option in
    d) runs_dir=$OPTARG ;;
    b) basename=$OPTARG ;;
    o) output_file=$OPTARG ;;
    C) commit_wiki=1 ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && -n "$runs_dir" && -n "$basename" && "$basename" != */* && -n "$output_file" ]] || usage

if [[ ! -d "$runs_dir" ]]; then
  printf 'Run directory does not exist: %s\n' "$runs_dir" >&2
  exit 1
fi

export LC_ALL=C
shopt -s nullglob
found_timing=0
{
  printf '%s\n' "# Run Times for ${basename}.fds" '' '| Date | FDS version | Time (s) |' '| --- | --- | ---: |'
  # The fixed-width date suffix sorts chronologically in the glob.
  run_dirs=("$runs_dir/${basename}_"[0-9][0-9]_[0-9][0-9][0-9])
  for ((index = ${#run_dirs[@]} - 1; index >= 0; index--)); do
    run_dir=${run_dirs[index]}
    [[ -d "$run_dir" ]] || continue
    date_suffix=${run_dir: -6}
    year="20${date_suffix%_*}"
    day_of_year=${date_suffix#*_}
    run_date=$(date -u -d "$year-01-01 +$((10#$day_of_year - 1)) days" '+%b %d, %Y')

    for out_file in "$run_dir"/*.out; do
      [[ -f "$out_file" ]] || continue
      result=$(awk '
        /^[[:space:]]*Revision[[:space:]]*:/ {
          if (match($0, /FDS-[0-9]+\.[0-9]+\.[0-9]+(-[0-9]+)?-g[[:xdigit:]]+/)) {
            revision = substr($0, RSTART, RLENGTH)
          } else if (match($0, /FDS-[0-9]+\.[0-9]+\.[0-9]+/)) {
            revision = substr($0, RSTART, RLENGTH)
          }
        }
        /^[[:space:]]*Total Elapsed Wall Clock Time \(s\):/ {
          elapsed = $NF
        }
        END {
          if (revision != "" && elapsed ~ /^[0-9]+(\.[0-9]+)?$/) print revision, elapsed
        }
      ' < "$out_file")
      if [[ -n "$result" ]]; then
        read -r revision elapsed <<< "$result"
        if [[ "$revision" =~ -g([[:xdigit:]]{1,9})$ ]] &&
           commit=$(git -C "$fds_repo" rev-parse --short=10 --verify "${BASH_REMATCH[1]}^{commit}" 2>/dev/null); then
          revision="${revision%-g*}-g$commit"
        fi
        printf '| %s | %s | %s |\n' "$run_date" "$revision" "$elapsed"
        found_timing=1
        break
      fi
    done
  done
} > "$output_file"

if (( ! commit_wiki )); then
  exit 0
fi
if (( ! found_timing )); then
  printf 'No completed runs found. Skipping the local wiki update.\n' >&2
  exit 0
fi
if [[ ! -e "$wiki_dir/.git" ]]; then
  printf 'Wiki checkout not found: %s\n' "$wiki_dir" >&2
  exit 1
fi

if [[ ! "$output_file" -ef "$wiki_dir/$wiki_page" ]]; then
  cp -- "$output_file" "$wiki_dir/$wiki_page"
fi
git -C "$wiki_dir" add -- "$wiki_page"
if git -C "$wiki_dir" diff --cached --quiet -- "$wiki_page"; then
  printf 'Wiki page is already up to date: %s\n' "$wiki_dir/$wiki_page"
else
  git -C "$wiki_dir" commit --only -m "Update FDS run times for ${basename}.fds" -- "$wiki_page"
fi
