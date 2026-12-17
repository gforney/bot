#!/bin/bash
smv_hash=$1
release=$2

branch_name=release
if [ "$release" != "release" ]; then
  branch_name=nightly
fi

cd $GITREPOROOT/bot/Scripts
./setup_repos.sh -U

cd $GITREPOROOT/smv

git checkout -b $branch_name $smv_hash

git describe --abbrev=7 --dirty --long
git branch -a
