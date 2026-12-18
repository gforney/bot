#!/bin/bash

GITROOTDIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)" || exit 1
export GITROOTDIR

source "$(dirname "${BASH_SOURCE[0]}")/../bundle_lock.sh" || exit 1

OWNER=`whoami`

stop_release=0
while getopts "hko:" option; do
  case "$option" in
    h) echo "Usage: BuildRelease.sh [-h] [-k] [-n] [-o owner]"; exit 0 ;;
    k) stop_release=1 ;;
    o) OWNER=$OPTARG ;;
    *) exit 1 ;;
  esac
done
shift "$((OPTIND - 1))"

if [ "$stop_release" = 1 ]; then
  bundle_stop BuildRelease.pid
  exit $?
fi

if [ "$(uname -s)" = "Darwin" ] && [ "$(uname -m)" = "x86_64" ]; then
  echo "Error: bundles cannot be built on Intel Macs, only ARM Macs are supported." >&2
  exit 1
fi

bundle_lock_acquire BuildRelease.pid || exit 1

# build a release bundle using revision and tags defined in config.sh .
source "$GITROOTDIR/bot/Bundlebot/release/config.sh"
export DISABLEPUSH=1

# for testing build bundle with a specified hash and tag
#export BUNDLE_FDS_HASH=889da6ae0
#export BUNDLE_FDS_TAG=FDS-6.9.1test
#export BUNDLE_SMV_HASH=xxxxx
#export BUNDLE_SMV_TAG=SMV-6.9.1test

CURDIR=`pwd`

echo ***cleaning bot repo
cd $CURDIR/../../Firebot
git clean -dxf  >& /dev/null
cd $CURDIR/output
git clean -dxf  >& /dev/null
cd $CURDIR/../nightly
git clean -dxf  >& /dev/null

cd $CURDIR/../nightly
./BuildNightly.sh -c -R -o "$OWNER" -r test_bundles -u || exit $?

cd $CURDIR
TITLE="Bundle Test - $BUNDLE_FDS_TAG/$BUNDLE_FDS_HASH - $BUNDLE_SMV_TAG/$BUNDLE_SMV_HASH"
gh release edit FDS_TEST  -t "$TITLE" -R "github.com/$OWNER/test_bundles"
