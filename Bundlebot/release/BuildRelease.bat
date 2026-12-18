@echo off
setlocal
for %%I in ("%~dp0..\..\..") do set "GITROOTDIR=%%~fI"

if "%~1"=="-h" (
  call "%GITROOTDIR%\bot\Bundlebot\nightly\BuildNightly.bat" -h
  exit /b 0
)
set "FORCE_LOCK="
if "%~1"=="-f" set "FORCE_LOCK=-f"
call "%GITROOTDIR%\bot\Bundlebot\bundle_lock.bat" acquire %FORCE_LOCK% || exit /b 1
call :run_bundle %*
set "BUNDLE_BUILD_RESULT=%ERRORLEVEL%"
if defined BUNDLE_LOCK_OWNED call "%GITROOTDIR%\bot\Bundlebot\bundle_lock.bat" release
exit /b %BUNDLE_BUILD_RESULT%

:run_bundle
call %GITROOTDIR%\bot\Bundlebot\release\config.bat

echo cleaning bot repo
git -C %GITROOTDIR%\bot clean -dxf

set UPLOADBUNDLE=-u
:: uncomment following line to test script (does not upload bundle to github or run gh command)
:: set UPLOADBUNDLE=

call %GITROOTDIR%\bot\Bundlebot\nightly\BuildNightly.bat -R %UPLOADBUNDLE% %FORCE_LOCK%
set "BUNDLE_NIGHTLY_RESULT=%ERRORLEVEL%"
if not "%BUNDLE_NIGHTLY_RESULT%"=="0" exit /b %BUNDLE_NIGHTLY_RESULT%

if "X%UPLOADBUNDLE%" == "X" goto :EOF
set "TITLE=Bundle Test - %BUNDLE_FDS_TAG%/%BUNDLE_FDS_HASH% - %BUNDLE_SMV_TAG%/%BUNDLE_SMV_HASH%"
gh release edit FDS_TEST -t "%TITLE%" -R github.com/%username%/test_bundles
:EOF
