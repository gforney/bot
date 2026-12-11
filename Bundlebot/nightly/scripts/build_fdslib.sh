#!/bin/bash
BUILDLIB=$1
if [ "$BUILDLIB" != "hypre" ]; then
  BUILDLIB="sundials"
fi

cd ../../../fds/Build/Scripts

# Decide compilers
source ../Scripts/set_compilers.sh

export FIREMODELS="$(readlink -f "$(pwd)/../../../")"

if [ "$BUILDLIB" == "hypre" ]; then
   # build hypre
   source ../Scripts/HYPRE/build_hypre.sh confmake.sh true
else
   # build sundials
   source ../Scripts/SUNDIALS/build_sundials.sh confmake.sh true
fi

