@echo off
set fds_hash=%1
set smv_hash=%2

if "x%use_only_tags%" == "x" goto end_use_only_tag
set fds_hash=
set smv_hash=
:end_use_only_tag

if NOT "x%fds_hash%" == "x" goto skip_fds_hash
  set FDS_HASH=%fds_hash%
:skip_fds_hash

if NOT "x%smv_hash%" == "x" goto skip_smv_hash
  set SMV_HASH=%smv_hash%
:skip_smv_hash

set CURDIR=%CD%

::***clone fds and smv repos

cd %GITROOTDIR%\bot\Scripts
call setup_repos -T -n

::***setup fds repo

cd %GITROOTDIR%\fds
git checkout -b nightly %fds_hash%
git describe --abbrev=7 --dirty --long
git branch -a

::***setup smv repo

cd %GITROOTDIR%\smv
git checkout -b nightly %smv_hash%
git describe --abbrev=7 --dirty --long
git branch -a

cd %CURDIR%

