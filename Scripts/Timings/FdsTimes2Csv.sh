#!/bin/bash
set -euo pipefail

usage() {
  printf 'Usage: %s [-d DIR] -b basename -o file (default DIR: $HOME/TIMINGS)\n' "$0" >&2
  exit 2
}

runs_dir="$HOME/TIMINGS"
basename=
output_file=
while getopts ':d:b:o:' option; do
  case $option in
    d) runs_dir=$OPTARG ;;
    b) basename=$OPTARG ;;
    o) output_file=$OPTARG ;;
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
for run_dir in "$runs_dir/${basename}_"[0-9][0-9]_[0-9][0-9][0-9]; do
  [[ -d "$run_dir" ]] || continue
  date_suffix=${run_dir: -6}
  yyddd=${date_suffix/_/}
  for out_file in "$run_dir"/*.out; do
    [[ -f "$out_file" ]] || continue
    elapsed=$(awk '
      /^[[:space:]]*Total Elapsed Wall Clock Time \(s\):/ {
        elapsed = $NF
      }
      END {
        if (elapsed ~ /^[0-9]+(\.[0-9]+)?$/) print elapsed
      }
    ' < "$out_file")
    if [[ -n "$elapsed" ]]; then
      printf '%s,%s\n' "$yyddd" "$elapsed"
      break
    fi
  done
done > "$output_file"
