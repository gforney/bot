#!/bin/bash
set -euo pipefail

usage() {
  printf 'Usage: %s -q queue -c case.fds\n' "$0" >&2
  exit 2
}

queue=
case_file=
while getopts ':q:c:' option; do
  case $option in
    q) queue=$OPTARG ;;
    c) case_file=$OPTARG ;;
    *) usage ;;
  esac
done
shift "$((OPTIND - 1))"
[[ $# -eq 0 && -n "$queue" && "$case_file" == *.fds ]] || usage
if [[ ! -f "$case_file" || ! -r "$case_file" ]]; then
  printf 'Cannot read case file %s\n' "$case_file" >&2
  exit 1
fi

apps_dir="$HOME/FDSAPPS"
if [[ ! -d "$apps_dir" ]]; then
  printf 'FDS application directory does not exist: %s\n' "$apps_dir" >&2
  exit 1
fi
case_name=${case_file##*/}
case_name=${case_name%.fds}

shopt -s nullglob
for app in "$apps_dir"/fds_*; do
  day_number=${app##*/fds_}
  [[ -f "$app" && -x "$app" && "$day_number" =~ ^[0-9]+$ ]] || continue

  chid="$case_name$day_number"
  dest="$apps_dir/$chid.fds"
  if [[ "$case_file" -ef "$dest" ]]; then
    printf 'Generated case would overwrite the input file: %s\n' "$dest" >&2
    exit 1
  fi

  temp=$(mktemp -- "$apps_dir/.runcases.XXXXXX")
  trap 'rm -f -- "$temp"' EXIT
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
  ' -- "$chid" "$case_file" > "$temp"
  mv -fT -- "$temp" "$dest"
  trap - EXIT

  printf 'qfds.sh -e %q -q %q -d %q %q\n' "$app" "$queue" "$apps_dir" "$chid.fds"
done
