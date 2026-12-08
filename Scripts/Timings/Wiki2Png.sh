#!/bin/bash
set -euo pipefail

usage() {
  echo "Usage: $0 [-i Fds-Times.md] [-o fds_times.png]"
  echo "Creates a PNG plot of FDS run times."
  echo ""
  echo "Options:"
  echo " -h         - output help info"
  echo " -i wiki    - wiki containing times to be plotted [default: Fds-Times.md]"
  echo " -o pngfile - png file containing plot [default: fds_times.png]"
  exit 2
}

input_file=Fds-Times.md
output_file=fds_times.png
while getopts 'hi:o:' option; do
  case $option in
    h) usage ;;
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
  printf 'Wiki2PngPlot.sh: Python 3 is required. Make python3 available on PATH.\n' >&2
  exit 1
fi

python3 - "$input_file" "$output_file" <<'PYTHON'
import math
import sys
from datetime import datetime

try:
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
except ImportError as error:
    sys.exit(f"Wiki2PngPlot.sh: Matplotlib is required for python3 ({error}).")

input_file, output_file = sys.argv[1:]
runs = []
title = ''
try:
    with open(input_file, encoding="utf-8-sig") as source:
        for line_number, line in enumerate(source, 1):
            line = line.strip()
            if line.startswith("# "):
                if not title:
                    title = line[2:].strip()
                continue
            if not line:
                continue
            fields = [field.strip() for field in line.split("|")]
            if len(fields) != 5 or fields[0] or fields[-1]:
                sys.exit(f"{input_file}:{line_number}: expected a three-column Markdown table")
            date, revision, time = fields[1:-1]
            if (date, revision, time) in (
                ("Date", "FDS version", "Time (s)"),
                ("Date", "FDS revision", "Time (s)"),
                ("---", "---", "---:"),
            ):
                continue
            try:
                seconds = float(time)
            except ValueError:
                sys.exit(f"{input_file}:{line_number}: invalid timing {time!r}")
            if not math.isfinite(seconds):
                sys.exit(f"{input_file}:{line_number}: timing must be finite")
            year_format = "%y" if len(date.rsplit(" ", 1)[-1]) == 2 else "%Y"
            try:
                run_date = datetime.strptime(date, f"%b %d, {year_format}")
            except ValueError:
                sys.exit(f"{input_file}:{line_number}: invalid date {date!r}")
            runs.append((run_date, seconds))
except OSError as error:
    sys.exit(str(error))

if not runs:
    sys.exit(f"{input_file}: no timing data")

runs.sort(key=lambda run: run[0])
dates, timings = zip(*runs)
labels = [f"{date.month}/{date.day}/{date.year % 100:02d}" for date in dates]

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
if title:
    ax.set_title(title)
ax.set_xlabel("Run date")
ax.set_ylabel("Elapsed wall-clock time (s)")
ax.grid(axis="y", alpha=0.25)
try:
    fig.savefig(output_file, format="png", dpi=150)
except OSError as error:
    sys.exit(str(error))
PYTHON
