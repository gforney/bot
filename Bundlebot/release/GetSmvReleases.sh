#!/bin/bash

GITROOTDIR="$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)" || exit 1
export GITROOTDIR

option=$1

if [ "$option" != "nightly" ]; then
  APPOWNER=`whoami`
else
  APPOWNER=firemodels
fi

source "$GITROOTDIR/bot/Bundlebot/release/config.sh"

cd smvbundles
BUNDLEDIR=`pwd`

echo ***cleaning $BUNDLEDIR
git clean -dxf

cd $GITROOTDIR/bot/Bundlebot/release

BUNDLE_BASE=${BUNDLE_SMV_TAG}_

DOWNLOADFILE ()
{
  OWNER=$1
  FILE=$2
  echo downloading $FILE
  gh release download SMOKEVIEW_TEST -p $FILE -D $BUNDLEDIR  -R github.com/$OWNER/test_bundles
}

DOWNLOADFILE  $APPOWNER ${BUNDLE_BASE}lnx.sh
DOWNLOADFILE  $APPOWNER ${BUNDLE_BASE}lnx_manifest.html

DOWNLOADFILE  $APPOWNER ${BUNDLE_BASE}osx.sh
DOWNLOADFILE $APPOWNER ${BUNDLE_BASE}osx_manifest.html

DOWNLOADFILE  $APPOWNER ${BUNDLE_BASE}win.exe
DOWNLOADFILE $APPOWNER ${BUNDLE_BASE}win_manifest.html

echo ***files downloaded to $BUNDLEDIR
exit 0
