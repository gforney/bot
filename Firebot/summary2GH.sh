#!/bin/bash

CURDIR=`pwd`

cd ../../fds/Manuals
MANDIR=`pwd`

DIR=$HOME/.firebot
if [ ! -d $DIR ]; then
  mkdir $DIR
fi

rm -f $DIR/FDS_Summary.tar
tar cvf $DIR/FDS_Summary.tar FDS_Summary --exclude 'FDS_Summary/manuals' >& /dev/null
echo ***Uploading FDS_Summary.tar
gh release upload FDS_TEST $DIR/FDS_Summary.tar -R github.com/$GH_OWNER/$GH_REPO --clobber

cd $CURDIR
