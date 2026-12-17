#!/bin/bash
FDSEDITION=FDS6

revision=$1
GITROOT=~/$2
LABEL=$3
scan_bundle=$4

NIGHTLYDIR=$GITROOTDIR/bot/Bundlebot/nightly
SCRIPTDIR=$NIGHTLYDIR/Scripts

smvbin=smvbin

errlog=/tmp/smv_errlog.$$

platform="linux"
platform2="LINUX"
COMPILER=intel
if [ "`uname`" == "Darwin" ]
then
  platform="osx"
  platform2="OSX"
  COMPILER=gnu
fi

# -------------------- CP -------------------

CP ()
{
  FROMDIR=$1
  FROMFILE=$2
  TODIR=$3
  TOFILE=$4
  if [ "$TOFILE" == "" ]; then
    TOFILE=$FROMFILE
  fi

  if [ ! -e $FROMDIR/$FROMFILE ]; then
    echo "***error: the file $FROMFILE does not exist"
  else
    cp $FROMDIR/$FROMFILE $TODIR/$TOFILE
  fi
  if [ -e $TODIR/$TOFILE ]; then
    echo "*** $TOFILE copied"
  else
    echo "***error: the file $TOFILE failed to copy from $FROMDIR/$FROMFILE">>$errlog
    echo "">>$errlog
  fi
}

# -------------------- IS_PROGRAM_INSTALLED -------------------

IS_PROGRAM_INSTALLED()
{
  program=$1
  notfound=`$program -help 2>&1 | tail -1 | grep "not found" | wc -l`
  if [ $notfound -eq 0 ] ; then
    echo 1
  else
    echo 0
  fi
  exit
}

# -------------------- CPDIR -------------------

CPDIR ()
{
  FROMDIR=$1
  TODIR=$2
  if [ ! -e $FROMDIR ]; then
    echo "***error: the directory $FROMDIR does not exist"
  else
    if ! (
      set -o pipefail
      if [ -d "$TODIR" ]; then
        tar --exclude='.gitignore' -cf - -C "$(dirname "$FROMDIR")" "$(basename "$FROMDIR")" |
          tar -xf - -C "$TODIR"
      else
        mkdir -- "$TODIR" &&
          tar --exclude='.gitignore' -cf - -C "$FROMDIR" . | tar -xf - -C "$TODIR"
      fi
    ); then
      echo "***error: could not copy $FROMDIR to $TODIR" >&2
      return 1
    fi
  fi
  if [ -e $TODIR ]; then
    echo "*** $TODIR copied"
  else
    echo "***error: the directory $TODIR failed to copy from $FROMDIR">>$errlog
    echo "">$errlog
  fi
}


SMVDIR=$GITROOTDIR/smv/Build/smokeview/${COMPILER}_${platform}
PART2ISODIR=$GITROOTDIR/smv/Build/part2iso/${COMPILER}_${platform}
PNGINFODIR=$GITROOTDIR/smv/Build/pnginfo/${COMPILER}_${platform}
FDS2FEDDIR=$GITROOTDIR/smv/Build/fds2fed/${COMPILER}_${platform}
WIND2FDSDIR=$GITROOTDIR/smv/Build/wind2fds/${COMPILER}_${platform}
FORBUNDLE=$GITROOTDIR/smv/Build/for_bundle
UTILSCRIPTDIR=$GITROOTDIR/smv/Utilities/Scripts
PLATFORMDIR=$revision\_${LABEL}
MAKEINSTALLER=$SCRIPTDIR/make_smv_installer.sh
UPLOADDIR=$HOME/.bundle/bundles

if [ ! -d $UPLOADDIR ]; then
  mkdir -p $UPLOADDIR
fi

cd $UPLOADDIR

rm -rf $PLATFORMDIR
mkdir -p $PLATFORMDIR/$smvbin

echo 
echo "***copying files"
echo 
CPDIR $FORBUNDLE/textures  $PLATFORMDIR/smvbin/textures
CPDIR $FORBUNDLE/colorbars $PLATFORMDIR/smvbin/colorbars

cp $FORBUNDLE/*.png $PLATFORMDIR/$smvbin/.
#cp $FORBUNDLE/*.po $PLATFORMDIR/$smvbin/.

CP $FORBUNDLE       objects.svo       $PLATFORMDIR/$smvbin
CP $FORBUNDLE       volrender.ssf     $PLATFORMDIR/$smvbin
CP $FORBUNDLE       .smokeview_bin    $PLATFORMDIR/$smvbin

if [ "$platform" == "osx" ]; then
  CP  $SMVDIR       smokeview_${platform}       $PLATFORMDIR/$smvbin smokeview
else
  CP  $SMVDIR        smokeview_${platform}      $PLATFORMDIR/$smvbin smokeview
fi
CP  $PNGINFODIR    pnginfo_${platform}           $PLATFORMDIR/$smvbin pnginfo
CP  $FDS2FEDDIR    fds2fed_${platform}           $PLATFORMDIR/$smvbin fds2fed
CP  $PART2ISODIR        part2iso_${platform}          $PLATFORMDIR/$smvbin part2iso
CP  $WIND2FDSDIR   wind2fds_${platform}          $PLATFORMDIR/$smvbin wind2fds

CURDIR=`pwd`

# scan for viruses

if [ "$scan_bundle" == "1" ]; then
  clam_status=`IS_PROGRAM_INSTALLED clamscan`
  if [ $clam_status -eq 1 ]; then
    scanlog=$NIGHTLYDIR/output/${PLATFORMDIR}_log.txt
    vscanlog=$NIGHTLYDIR/output/${PLATFORMDIR}.log
    csvlog=$NIGHTLYDIR/output/${PLATFORMDIR}.csv
    bundledir=$HOME/.bundle/bundles/${PLATFORMDIR}
  
 
    if [ "$TEST_VIRUS" != "" ]; then
      $SCRIPTDIR/gen_eicar.sh $bundledir/eicar.com
    fi

    echo ""
    echo "*** scanning $PLATFORMDIR for viruses/malware"
    echo "" 
    clamscan -r $UPLOADDIR/$PLATFORMDIR > $scanlog 2>&1
    sed 's/.*SMV-/SMV-/' $scanlog      > $vscanlog
    echo ""
    echo "*** adding sha256 hashes"
    echo "" 
    (
      set -euo pipefail
      if [ "$(uname)" == "Darwin" ]; then
        sha256_command=(shasum -a 256)
      else
        sha256_command=(sha256sum)
      fi
      while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        file_path="${line%%[[:space:]]*}"
        file_path="${file_path%:}"
        full_file_path="$HOME/.bundle/bundles/$file_path"
        if [[ ! -f "$full_file_path" ]]; then
          printf '%s\n' "$line"
          continue
        fi
        status="${line#"$file_path"}"
        status="${status#"${status%%[![:space:]]*}"}"
        sha256=$("${sha256_command[@]}" "$full_file_path" | awk '{print $1}')
        printf '%s,%s,%s\n' "$file_path" "$sha256" "$status"
      done < "$vscanlog"
    ) > "$csvlog"
    sed -i.bak '/SCAN SUMMARY/,$d; s|.*SMV[^/]*/||g'     $csvlog
    sort -f -o $csvlog $csvlog
    sed -n '/SCAN SUMMARY/,$p' $vscanlog >> $csvlog
    ninfected=`grep 'Infected files' $vscanlog | awk -F: '{print $2}'`
    if [ "$ninfected" == "" ]; then
      ninfected=0
    fi
    if [[ $ninfected -eq 0 ]]; then
      echo "*** no viruses were found in $UPLOAD_DIR/$PLATFORMDIR"
    else
      returncode=1
      echo "***error: $ninfected files found with a virus and/or malware in $UPLOAD_DIR/$PLATFORMDIR"
    fi
  else
    echo "***warning: clamscan not found"
    echo "            bundle will not be scanned for viruses or malware"
  fi
fi

rm -f $PLATFORMDIR.tar $PLATFORMDIR.tar.gz
echo ""
echo "*** building installer"
echo ""
tar cvf $PLATFORMDIR.tar $PLATFORMDIR
gzip $PLATFORMDIR.tar
$MAKEINSTALLER ${platform2} $revision $PLATFORMDIR.tar.gz $PLATFORMDIR.sh FDS/$FDSEDITION
echo "    `hostname`:$UPLOADDIR/$PLATFORMDIR.sh"

if [ -e $errlog ]; then
  numerrs=`cat $errlog | wc -l `
  if [ $numerrs -gt 0 ]; then
    echo ""
    echo "----------------------------------------------------------------"
    echo "---------------- bundle generation errors ----------------------"
    cat $errlog
    echo "----------------------------------------------------------------"
    echo "----------------------------------------------------------------"
    echo ""
  fi
  rm $errlog
fi