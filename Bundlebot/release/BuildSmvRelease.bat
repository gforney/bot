@echo off
setlocal
for %%I in ("%~dp0..\..\..") do set "GITROOTDIR=%%~fI"
set SCRIPTDIR=%GITROOTDIR%\bot\Bundlebot\release\Scripts

if "%~1"=="-h" (
  echo BuildSmvRelease uses the settings in config.bat.
  exit /b 0
)
call "%GITROOTDIR%\bot\Bundlebot\bundle_lock.bat" acquire || exit /b 1
pushd %GITROOTDIR%\bot\Bundlebot\release
call :run_bundle %*
set "BUNDLE_BUILD_RESULT=%ERRORLEVEL%"
popd
if defined BUNDLE_LOCK_OWNED call "%GITROOTDIR%\bot\Bundlebot\bundle_lock.bat" release
exit /b %BUNDLE_BUILD_RESULT%

:run_bundle
call %GITROOTDIR%\bot\Bundlebot\release\config.bat

set scan_bundle=1

set basename=%BUNDLE_SMV_TAG%_win
set fullfilebase=%userprofile%\.bundle\bundles\%basename%
set CURDIR=%CD%
set OUTDIR=%GITROOTDIR%\bot\Bundlebot\release\output

:: update web repo
if NOT exist %GITROOTDIR%\webpages echo *** error webpages repos does not exist
if NOT exist %GITROOTDIR%\webpages exit /b
cd %GITROOTDIR%\webpages
git remote update
git merge origin/nist-pages
cd %CURDIR%


:: clone smv repo
call "%SCRIPTDIR%\clone_smv_repo.bat" %BUNDLE_SMV_HASH% release %BUNDLE_SMV_TAG%

:: build apps
set progs=LIBS pnginfo part2iso fds2fed wind2fds smokeview
for %%x in ( %progs% ) do (
  cd %GITROOTDIR%\smv\Build\%%x\intel_win
  echo *** building %%x
  call make_%%x > %OUTDIR%\stage4_%%x 2>&1
) 

:: make bundle
call %SCRIPTDIR%\make_smv_bundle.bat %BUNDLE_SMV_TAG% %scan_bundle%

:: upload bundles

echo uploading %fullfilebase%.exe
gh release upload SMOKEVIEW_TEST %fullfilebase%.exe  -R github.com/%username%/test_bundles --clobber

