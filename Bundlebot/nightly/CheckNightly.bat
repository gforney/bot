@echo off
for %%I in ("%~dp0..\..\..") do set "GITROOTDIR=%%~fI"
set "grep=%GITROOTDIR%\bot\Scripts\grep.bat"

::-----------------------------------------------------------------------
::start of script
::-----------------------------------------------------------------------

call :getopts %*
if defined stopscript exit /b %ERRORLEVEL%

cd /d %GITROOTDIR%\bot\Bundlebot\nightly
set gawk=%GITROOTDIR%\bot\Scripts\bin\gawk.exe
set INFO=FDS_INFO.txt
if exist %INFO% erase %INFO%
if exist FDS_REVISION.txt erase FDS_REVISION.txt
if exist SMV_REVISION.txt erase SMV_REVISION.txt

gh release download FDS_TEST -p %INFO% -D .  -R github.com/firemodels/test_bundles
"%grep%" FDS_REVISION %INFO% | %gawk% "{print $2}" > FDS_REVISION.txt
set /p FDS_REVISION=<FDS_REVISION.txt
"%grep%" SMV_REVISION %INFO% | %gawk% "{print $2}" > SMV_REVISION.txt
set /p SMV_REVISION=<SMV_REVISION.txt
set VIRUSLOG=output\%FDS_REVISION%_%SMV_REVISION%_nightly_win_log.txt

set SCANSUMMARY=scansummary.log
if exist %SCANSUMMARY% erase %SCANSUMMARY%

if not exist %VIRUSLOG% (
  echo ***error: scan log %VIRUSLOG% does not exist 1>&2
  exit /b 1
)
call :SCANVIRUSLOG %VIRUSLOG% || exit /b 1

::copy virus logs 

set VIRUSSTATUS="No Windows viruses found in %FDS_REVISION%_%SMV_REVISION%_nightly_win bundle"
if NOT %ninfected% == 0 set VIRUSSTATUS="***error: %ninfected% viruses found in %FDS_REVISION%_%SMV_REVISION%_nightly_win bundle"

goto eof
::-----------------------------------------------------------------------
:usage
::-----------------------------------------------------------------------

  echo.
  echo CheckNightly usage
  echo.
  echo This script checks if nightly fds/smv bundles were generated
  echo.
  echo Options:
  echo -h - display this message
  exit /b 0

::-----------------------------------------------------------------------
:SCANVIRUSLOG
::-----------------------------------------------------------------------
  set SCANLOGFILE=%1
  "%grep%" "Infected files" %SCANLOGFILE% | %gawk% -F: "{print $2}" > ninfected.txt
  set ninfected=
  set /p ninfected=<ninfected.txt
  if not defined ninfected exit /b 1
  if %ninfected% NEQ 0 echo "***error: %ninfected% infected files found in %SCANLOGFILE%" >> %SCANSUMMARY%
  call "%grep%" -v OK$ %SCANLOGFILE%                                                               >> %SCANSUMMARY%
  exit /b 0

::-----------------------------------------------------------------------
:getopts
::-----------------------------------------------------------------------
  set stopscript=
  if (%1)==() exit /b
  set valid=0
  set arg=%1
 
  if "%1" EQU "-h" (
    call :usage
    set stopscript=1
    exit /b
  )
  shift
  if %valid% == 0 (
    echo.
    echo ***Error: the input argument %arg% is invalid
    echo.
    echo Usage:
    call :usage
    set stopscript=1
    exit /b 1
  )
  if not (%1)==() goto getopts
  exit /b 0

:eof

