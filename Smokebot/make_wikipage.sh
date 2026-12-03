#!/bin/bash

historydir=$HOME/.smokebot/history
history_limit=180
body_only=

while getopts 'b' option; do
  case $option in
    b) body_only=1 ;;
    *) exit 2 ;;
  esac
done
shift "$((OPTIND - 1))"
if [ "$#" -ne 0 ]; then
  printf 'Usage: %s [-b]\n' "${0##*/}" >&2
  exit 2
fi

read_history() {
  local file
  for file in "$historydir"/*.txt; do
    [ -f "$file" ] || continue
    case ${file##*/} in
      *compiler*|*_warnings.txt|*_errors.txt) continue ;;
    esac
    head -n 10 -- "$file"
  done
}

format_status() {
  awk -F ';' '{
    icon = ":green_circle:"
    if ($8 == "2") icon = ":purple_circle:"
    if ($8 == "3") icon = ":red_circle:"
    printf "%s **%s**\n\n", icon, $1
    printf "- [SMV Revision: %s](https://github.com/firemodels/smv/commit/%s)\n", $5, $4
    if ($2 != "") printf "- SMV Revision date: %s\n", $2
    if ($9 != "") printf "- Total time: %s s\n", $9
    if ($10 != "") printf "- Host: %s\n", $10
    print ""
  }'
}

if [ ! -d "$historydir" ]; then
  printf 'History directory not found: %s\n' "$historydir" >&2
  exit 1
fi

history=$(read_history | awk -F ';' '{ sub(/\r$/, "") } NF >= 8 && $8 ~ /^[123]$/' |
  sort -t ';' -k 7,7nr | head -n "$history_limit")
if [ -z "$history" ]; then
  printf 'No Smokebot build statuses found in %s\n' "$historydir" >&2
  exit 1
fi

if [ -z "$body_only" ]; then
  printf '## Smokebot Summary\n\n---\n\n'
  printf '### Status - %s\n\n' "$(date)"
  printf '%s\n' "$history" | head -n 1 | format_status

  printf '### Time History\n\n'
  printf '| SMV revision | Total time (s) |\n| --- | ---: |\n'
  printf '%s\n' "$history" | awk -F ';' '$9 != "" {
    printf "| [%s](https://github.com/firemodels/smv/commit/%s) | %s |\n", $5, $4, $9
  }'
  printf '\n### Status History\n\n'
fi

printf '%s\n' "$history" | format_status
