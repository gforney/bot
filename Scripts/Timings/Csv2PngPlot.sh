#!/bin/bash
set -euo pipefail

usage() {
  echo "Usage: $0 -i times.csv -o timeplot.png"
  echo "  $0 creates a plot of fds run times"
  echo ""
  echo "Options:"
  echo " -i times.csv    - csv file containing run times for cases that were run"
  echo " -o timeplot.png - file containing plot of fds run times"
  exit 2
}

input_file=
output_file=
while getopts ':i:o:' option; do
  case $option in
    i) input_file=$OPTARG ;;
    o) output_file=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && -n "$input_file" && -n "$output_file" ]] || usage
if [[ "$input_file" == "$output_file" || "$input_file" -ef "$output_file" ]]; then
  printf 'Input and output must be different files.\n' >&2
  exit 1
fi

if ! python3 -c 'import sys; sys.exit(sys.version_info[0] != 3)' >/dev/null 2>&1; then
  printf 'Csv2Png.sh: Python 3 is required. Make python3 available on PATH.\n' >&2
  exit 1
fi

python3 - "$input_file" "$output_file" <<'PYTHON'
import csv
import math
import sys

try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
except ImportError as error:
    sys.exit(f"Csv2Png.sh: Matplotlib is required for python3 ({error}).")

input_file, output_file = sys.argv[1:]
labels = []
timings = []
try:
    with open(input_file, encoding="utf-8-sig", newline="") as source:
        rows = csv.reader(source)
        for row in rows:
            if not row or all(not field.strip() for field in row):
                continue
            if len(row) < 2:
                sys.exit(f"{input_file}:{rows.line_num}: expected two columns")
            try:
                seconds = float(row[1])
            except ValueError:
                sys.exit(f"{input_file}:{rows.line_num}: invalid timing {row[1]!r}")
            if not math.isfinite(seconds):
                sys.exit(f"{input_file}:{rows.line_num}: timing must be finite")
            labels.append(row[0].strip())
            timings.append(seconds)
except OSError as error:
    sys.exit(str(error))

if not timings:
    sys.exit(f"{input_file}: no timing data")

low, high = min(timings), max(timings)
if low == high:
    padding = max(abs(low) * 0.01, 0.001)
    low, high = low - padding, high + padding

positions = range(len(timings))
tick_step = max(1, math.ceil((len(timings) - 1) / 9))
ticks = list(range(0, len(timings) - 1, tick_step)) + [len(timings) - 1]

fig, ax = plt.subplots(figsize=(9, 4.5), layout="constrained")
ax.plot(positions, timings, marker="o", markersize=4)
ax.set_ylim(low, high)
ax.set_xticks(ticks, [labels[index] for index in ticks], rotation=45, ha="right")
ax.set_xlabel("Run date (yyddd)")
ax.set_ylabel("Elapsed wall-clock time (s)")
ax.grid(axis="y", alpha=0.25)
try:
    fig.savefig(output_file, format="png", dpi=150)
except OSError as error:
    sys.exit(str(error))
PYTHON
