@echo off
setlocal
for %%I in ("%~dp0..\..\..") do set "GITROOTDIR=%%~fI"

if "%~1"=="-h" (
  call "%GITROOTDIR%\bot\Bundlebot\nightly\BuildSmvNightly.bat" -h
  exit /b 0
)
call "%GITROOTDIR%\bot\Bundlebot\bundle_lock.bat" acquire || exit /b 1
call :run_bundle %*
set "BUNDLE_BUILD_RESULT=%ERRORLEVEL%"
if defined BUNDLE_LOCK_OWNED call "%GITROOTDIR%\bot\Bundlebot\bundle_lock.bat" release
exit /b %BUNDLE_BUILD_RESULT%

:run_bundle

set outfile=%userprofile%\.bundle\bundle_smv_nightly.out

set CURDIRW=%CD%

echo.                                                        >  %outfile% 2>&1
echo ------------------------------------------------------  >> %outfile% 2>&1
echo ------------------------------------------------------  >> %outfile% 2>&1
echo Updating bot repo                                       >> %outfile% 2>&1
cd /d %GITROOTDIR%\bot\Scripts
call update_repos -b -m > Nul 2>&1

call %GITROOTDIR%\bot\Bundlebot\nightly\BuildSmvNightly.bat %*                                      >> %outfile% 2>&1
set "BUNDLE_WRAPPED_RESULT=%ERRORLEVEL%"
cd /d %CURDIRW%
exit /b %BUNDLE_WRAPPED_RESULT%
