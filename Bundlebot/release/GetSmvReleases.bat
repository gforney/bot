@echo off

for %%I in (%~dp0..\..\..) do set "GITROOTDIR=%%~fI"
call %GITROOTDIR%\bot\Bundlebot\release\config.bat

set BUNDLEDIR=%GITROOTDIR%\bot\Bundlebot\release\smvbundles

echo ***cleaning %BUNDLEDIR%
git -C %BUNDLEDIR% clean -dxf


set BUNDLE_BASE=%BUNDLE_SMV_TAG%_

call :downloadfile %BUNDLE_BASE%lnx.sh
call :downloadfile %BUNDLE_BASE%lnx_manifest.html

call :downloadfile %BUNDLE_BASE%osx.sh
call :downloadfile %BUNDLE_BASE%osx_manifest.html

call :downloadfile %BUNDLE_BASE%win.exe
call :downloadfile %BUNDLE_BASE%win_manifest.html

call :downloadfile SMV_User_Guide.pdf
call :downloadfile SMV_Technical_Reference_Guide.pdf
call :downloadfile SMV_Verification_Guide.pdf

echo ***files downloaded to %BUNDLEDIR%
goto eof

::----------------------------------------------------------
:downloadfile
::----------------------------------------------------------
set ffile=%1
  echo downloading %ffile%
  gh release download SMOKEVIEW_TEST -p %ffile% -D %BUNDLEDIR%  -R github.com/%username%/test_bundles
  exit /b 0

:eof
