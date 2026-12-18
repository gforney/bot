@echo off
setlocal
set "grep=%GITROOTDIR%\bot\Scripts\grep.bat"
set gawk=%GITROOTDIR%\bot\Scripts\bin\gawk.exe
set OUTDIR=%GITROOTDIR%\bot\Bundlebot\nightly\output
set error=0
set SHASH=%1
set SREVISION=%2


if "x%SHASH%" == "x" goto else1
echo %SHASH%     > %OUTDIR%\SMV_HASH
echo %SREVISION% > %OUTDIR%\SMV_REVISION
goto eof
:else1
call :getfile SMV_INFO.txt
"%grep%" SMV_HASH     %OUTDIR%\SMV_INFO.txt | %gawk% "{print $2}" > %OUTDIR%\SMV_HASH
"%grep%" SMV_REVISION %OUTDIR%\SMV_INFO.txt | %gawk% "{print $2}" > %OUTDIR%\SMV_REVISION
goto eof

::-----------------------------------------------------------------------
:getfile
::-----------------------------------------------------------------------
set file=%1
if exist %OUTDIR%\%file% erase %OUTDIR%\%file%

echo downloading %file%
gh release download SMOKEVIEW_TEST -p %file% -R github.com/firemodels/test_bundles -D %OUTDIR% --clobber
if NOT exist %OUTDIR%\%file% echo failed
exit /b

:eof

if "%error%" == "1" exit /b 1
exit /b 0
