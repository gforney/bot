#!/bin/bash
set -euo pipefail

if [[ $# -ne 2 || -z "$1" || -z "$2" ]]; then
  echo "Usage: $0 INDIR OUTDIR"
  echo " copies only .out files from INDIR to OUTDIR preseving directory structure"
  exit 2
fi
if [[ ! -d "$1" ]]; then
  printf 'Input directory does not exist: %s\n' "$1" >&2
  exit 1
fi

input_dir=$(realpath -- "$1")
output_dir=$(realpath -m -- "$2")
if [[ "$output_dir" == "$input_dir" || "$output_dir" == "${input_dir%/}/"* ]]; then
  printf 'Output directory must be outside the input directory: %s\n' "$output_dir" >&2
  exit 1
fi

mkdir -p -- "$output_dir"
cd -- "$input_dir"
find . -type f -name '*.out' -exec cp --parents -t "$output_dir" -- {} +
