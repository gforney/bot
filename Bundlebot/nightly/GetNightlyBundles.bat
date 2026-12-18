@echo off
for %%I in ("%~dp0..\..\..") do set "GITROOTDIR=%%~fI"

set BUNDLEDIR=%GITROOTDIR%\bot\Bundlebot\nightly\bundles

echo cleaning bundles directory
git -C %BUNDLEDIR% clean -dxf > Nul

echo downloading Linux and OSX bundles
gh release download FDS_TEST -p FDS*.sh     -D %BUNDLEDIR%  -R github.com/firemodels/test_bundles

echo downloading Windows bundle
gh release download FDS_TEST -p FDS*.exe    -D %BUNDLEDIR%  -R github.com/firemodels/test_bundles

echo downloading .pdf files
gh release download FDS_TEST -p FDS*.pdf    -D %BUNDLEDIR%  -R github.com/firemodels/test_bundles

echo downloading .tar.gz files
gh release download FDS_TEST -p FDS*.tar.gz -D %BUNDLEDIR%  -R github.com/firemodels/test_bundles

echo downloading .tar files
gh release download FDS_TEST -p FDS*.tar    -D %BUNDLEDIR%  -R github.com/firemodels/test_bundles
