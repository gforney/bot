#!/bin/bash

GITROOTDIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)" || exit 1
export GITROOTDIR
NIGHTLYDIR=$GITROOTDIR/bot/Bundlebot/nightly

source "$(dirname "${BASH_SOURCE[0]}")/../bundle_lock.sh" || exit 1
force=
while getopts 'BcCfhkIm:no:r:RTuU' option; do
  case "$option" in
    h|k) exec $NIGHTLYDIR/BuildNightly.sh "$@" ;;
    f) force=-f ;;
    \?) exit 1 ;;
  esac
done
bundle_lock_acquire "" "$force" || exit 1

cd $GITROOTDIR/bot/Scripts
./update_repos.sh -m -b
cd $NIGHTLYDIR

./BuildNightly.sh "$@"
