#!/bin/bash

GITROOTDIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)" || exit 1
export GITROOTDIR

source "$GITROOTDIR/bot/Bundlebot/release/config.sh"

GETREV ()
{
repo=$1
CONFIGVERSION=$2
CONFIGTAG=$3
cd $GITROOTDIR/$repo
REPO=$(echo "$repo" | awk '{print toupper($0)}')
REPOVERSION=`git describe --dirty --long`
HASH=`git rev-parse --short HEAD`

echo "repo   $REPOVERSION"
echo "config $CONFIGTAG"
echo "repo   $HASH"
echo "config $CONFIGVERSION"
echo ""
}

GETREV cad $BUNDLE_CAD_HASH $BUNDLE_CAD_TAG
GETREV exp $BUNDLE_EXP_HASH $BUNDLE_EXP_TAG
GETREV fds $BUNDLE_FDS_HASH $BUNDLE_FDS_TAG
GETREV fig $BUNDLE_FIG_HASH $BUNDLE_FIG_TAG
GETREV out $BUNDLE_OUT_HASH $BUNDLE_OUT_TAG
GETREV smv $BUNDLE_SMV_HASH $BUNDLE_SMV_TAG
