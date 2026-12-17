#!/bin/bash

#-----------------------------------
#          GETREVISION
#-----------------------------------

GETREVISION(){
  REPO=$1
  cd $REPO
  REVISION=`git describe`
  echo "$REVISION" | awk -F'-' '{
    last_index=NF; 
    for(i=1;i<NF;i++) { 
        printf "%s%s", $i, (i<NF-1?"-":"") 
    } 
    printf "\n"
  }'
}

#-----------------------------------
#          GETHASH
#-----------------------------------

GETHASH(){
  REPO=$1
  cd $REPO
  REVISION=`git describe`
  echo "$REVISION" | awk -F'-' '{print $NF}'
}

cat << EOF  
FDS_HASH     `GETHASH     $GITROOTDIR/fds`
FDS_REVISION `GETREVISION $GITROOTDIR/fds`
SMV_HASH     `GETHASH     $GITROOTDIR/smv`
SMV_REVISION `GETREVISION $GITROOTDIR/smv`
EOF

