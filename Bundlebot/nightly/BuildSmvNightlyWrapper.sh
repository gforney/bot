#!/bin/bash

GITROOTDIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)" || exit 1
export GITROOTDIR
NIGHTLYDIR=$GITROOTDIR/bot/Bundlebot/nightly

source "$(dirname "${BASH_SOURCE[0]}")/../bundle_lock.sh" || exit 1
while getopts 'ChknuUR' option; do
  case "$option" in
    h|k) exec $NIGHTLYDIR/BuildSmvNightly.sh "$@" ;;
  esac
done
bundle_lock_acquire || exit 1

cd $GITROOTDIR/bot/Scripts
./update_repos.sh -m -b
cd $NIGHTLYDIR

./BuildSmvNightly.sh "$@"
