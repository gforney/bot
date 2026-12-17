#!/bin/bash
BUILDLIB=$1
if [ "$BUILDLIB" != "hypre" ]; then
  BUILDLIB="sundials"
fi

cd $GITROOTDIR/fds/Build/Scripts

# Decide compilers
source set_compilers.sh

# Set FIREMODELS environment variable if it is not already exists.
if [ -z "${FIREMODELS}" ]; then
    export FIREMODELS=$GITROOTDIR
fi 

if [ "$BUILDLIB" == "hypre" ]; then
   # build hypre
   source $GITROOTDIR/Scripts/HYPRE/build_hypre.sh confmake.sh true
else
   # build sundials
   source $GITROOTDIR/Scripts/SUNDIALS/build_sundials.sh confmake.sh true
fi

