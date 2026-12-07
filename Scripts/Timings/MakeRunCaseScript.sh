#!/bin/bash
set -euo pipefail

usage() {
  echo "Usage: $0 -q queue -c case.fds [-p n | -n nprocs] [-d apps_dir] [-o scriptname] [-M maxjobs]"
  echo "$0 creates a script used to run an fds case on a number of fds versions"
  echo ""
  echo "Options:"
  echo "-q queue      - run cases in slurm queue named queue"
  echo "-c case.fds   - full path of fds input file to be run"
  echo "-p n          - use n processes to run case (same usage as with qfds.sh)"
  echo "-n nprocs     - use nprocs per node to run case (same usage as with qfds.sh)"
  echo "-d apps_dir   - directory containing fds applications [Default: $HOME/TIMINGS/FDSndates]"
  echo "-o scriptname - name of script created by this script used to run cases [Default: runcases.sh]"
  echo "-M maxjobs    - run no more than maxjobs cases at a time [default: 40]"
  exit 2
}

queue=
case_file=
mpi_processes=1
apps_dir=
output_script=runcases.sh
node_options=()
max_jobs=40
while getopts ':q:c:p:n:d:o:M:' option; do
  case $option in
    q) queue=$OPTARG ;;
    c) case_file=$OPTARG ;;
    p) mpi_processes=$OPTARG ; node_options=() ;;
    n) mpi_processes=$OPTARG ; node_options=(-n "$OPTARG") ;;
    d) [[ -n "$OPTARG" ]] || usage; apps_dir=$OPTARG ;;
    o) output_script=$OPTARG ;;
    M) max_jobs=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && -n "$queue" && -n "$output_script" && "$case_file" == *.fds && "$mpi_processes" =~ ^[1-9][0-9]*$ && "$max_jobs" =~ ^[1-9][0-9]*$ ]] || usage
if [[ ! -f "$case_file" || ! -r "$case_file" ]]; then
  printf 'Cannot read case file %s\n' "$case_file" >&2
  exit 1
fi

if [[ "$case_file" -ef "$output_script" ]]; then
  printf 'Output script would overwrite the input file: %s\n' "$output_script" >&2
  exit 1
fi

shopt -s nullglob
if [[ -z "$apps_dir" ]]; then
  newest_app=
  for app in "$HOME/TIMINGS"/FDS[0-9]*/FDSS/fds_[0-9][0-9]_[0-9][0-9][0-9]; do
    [[ -f "$app" && -x "$app" ]] || continue
    candidate=${app%/FDSS/*}
    [[ "${candidate##*/}" =~ ^FDS[0-9]{3,}$ ]] || continue
    if [[ -z "$newest_app" || "$app" -nt "$newest_app" ]]; then
      newest_app=$app
      apps_dir=$candidate
    fi
  done
  if [[ -z "$apps_dir" ]]; then
    printf 'No FDS executables found under %s. Specify a build directory with -d.\n' "$HOME/TIMINGS" >&2
    exit 1
  fi
fi

if [[ ! -d "$apps_dir" ]]; then
  printf 'FDS application directory does not exist: %s\n' "$apps_dir" >&2
  exit 1
fi
# Keep paths in the generated script valid when it is run from another directory.
[[ "$apps_dir" = /* ]] || apps_dir="$PWD/$apps_dir"
case_name=${case_file##*/}
case_name=${case_name%.fds}
fds_dir="$apps_dir/FDSS"
case_root="$apps_dir/${case_name^^}"

run_script=$(mktemp -- "$(dirname -- "$output_script")/.runcases.sh.XXXXXX")
case_temp=
trap 'rm -f -- "$run_script" ${case_temp:+"$case_temp"}' EXIT
printf '%s\n' '#!/bin/bash' 'set -o pipefail' > "$run_script"
printf 'FDSDIR=%q\nCASEDIR=%q\nmax_jobs=%q\n\n' "$fds_dir" "$case_root" "$max_jobs" >> "$run_script"
cat >> "$run_script" <<'RUN_HEADER'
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

RUN_HEADER

found_app=0
for app in "$fds_dir"/fds_[0-9][0-9]_[0-9][0-9][0-9]; do
  [[ -f "$app" && -x "$app" ]] || continue
  date_suffix=${app##*/fds}
  found_app=1

  chid="$case_name$date_suffix"
  case_dir="$case_root/$chid"
  dest="$case_dir/$chid.fds"
  if [[ "$case_file" -ef "$dest" ]]; then
    printf 'Generated case would overwrite the input file: %s\n' "$dest" >&2
    exit 1
  fi

  mkdir -p -- "$case_dir"
  case_temp=$(mktemp -- "$case_dir/.runcases.XXXXXX")
  perl -0777 -e '
    my ($chid, $path) = @ARGV;
    open my $input, "<:raw", $path or die "Cannot read $path: $!\n";
    binmode STDOUT, ":raw";
    my $case = <$input> // "";
    $chid =~ s/\x27/\x27\x27/g;
    $case =~ s{
      ( ^[ \t]*&HEAD\b
        (?: \x27(?:[^\x27]|\x27\x27)*\x27 | "(?:[^"]|"")*" | ![^\r\n]* | [^/\x27"!] )*?
        \bCHID\s*=\s*
      )
      (?: \x27(?:[^\x27]|\x27\x27)*\x27 | "(?:[^"]|"")*" )
    }{$1\x27$chid\x27}imx or die "Cannot find CHID in &HEAD of $path\n";
    print $case;
  ' -- "$chid" "$case_file" > "$case_temp"
  mv -fT -- "$case_temp" "$dest"
  case_temp=

  printf '%s\n' 'wait_for_slurm_slot || exit 1'
  printf 'qfds.sh -j TM_ -e "$FDSDIR"/%q -t -q %q -p %q ' "${app##*/}" "$queue" "$mpi_processes"
  if (( ${#node_options[@]} )); then
    printf '%q ' "${node_options[@]}"
  fi
  printf -- '-d "$CASEDIR"/%q %q > "$CASEDIR"/%q 2>&1\n' "$chid" "$chid.fds" "${chid}_slurm.out"
done >> "$run_script"

if (( ! found_app )); then
  printf 'No executable FDS apps found in %s (expected names like fds_26_339).\n' "$fds_dir" >&2
  exit 1
fi

chmod +x -- "$run_script"
mv -fT -- "$run_script" "$output_script"
trap - EXIT
