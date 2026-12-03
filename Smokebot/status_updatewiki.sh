#!/bin/bash
set -e

wiki_repo=${1:-}
wiki_branch=master
page=Smokebot-Status.md

if [ "$#" -gt 1 ]; then
  printf 'Usage: %s [WIKI_REPO]\n' "${0##*/}" >&2
  exit 2
fi

script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
invocation_dir=$PWD
if [ -z "$wiki_repo" ]; then
  printf 'Warning: no wiki checkout supplied. Writing %s/%s instead.\n' \
    "$script_dir" "$page" >&2
  cd -- "$script_dir"
elif [ ! -e "$wiki_repo" ]; then
  printf 'Warning: wiki checkout does not exist: %s. Writing %s/%s instead.\n' \
    "$wiki_repo" "$script_dir" "$page" >&2
  wiki_repo=
  cd -- "$script_dir"
else
  cd -- "$wiki_repo"
  if [ "$(git rev-parse --show-prefix)" != "" ] ||
     [ "$(git rev-parse --is-inside-work-tree)" != true ]; then
    printf 'Expected the root of a wiki checkout: %s\n' "$wiki_repo" >&2
    exit 1
  fi

  current_branch=$(git symbolic-ref --quiet --short HEAD || true)
  if [ "$current_branch" != "$wiki_branch" ]; then
    printf 'Expected branch %s in %s, found %s\n' "$wiki_branch" "$wiki_repo" "${current_branch:-detached HEAD}" >&2
    exit 1
  fi
fi

newpage=$(mktemp)
trap 'rm -f -- "$newpage"' EXIT
(cd -- "$invocation_dir" && bash "$script_dir/make_wikipage.sh") > "$newpage"

# Ignore line endings and the generated status timestamp when comparing pages.
if [ -f "$page" ] && cmp -s \
  <(sed -e 's/\r$//' -e '/^### Status - /d' "$page") \
  <(sed '/^### Status - /d' "$newpage"); then
  chmod 644 -- "$page"
  exit 0
fi

if [ -n "$wiki_repo" ] && [ -n "$(git status --porcelain -- "$page")" ]; then
  printf 'Commit or set aside local changes to %s before updating it.\n' "$page" >&2
  exit 1
fi

if [ "${OS:-}" = Windows_NT ]; then
  sed 's/$/\r/' "$newpage" > "$page"
else
  cp -- "$newpage" "$page"
fi
chmod 644 -- "$page"

if [ -n "$wiki_repo" ] && [ "$(id -un)" = firebot ]; then
  git remote update
  git merge origin/master
  git add -- "$page"
  git commit --only -m "smokebot: update smokebot status wiki page $(date)" -- "$page"
  git push origin "$wiki_branch"
fi
