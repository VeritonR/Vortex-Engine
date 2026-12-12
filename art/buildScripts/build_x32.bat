@echo off
setlocal
pushd "%~dp0..\.." || exit /b 1
haxelib run lime build windows -32 -release -D 32bits -D HXCPP_M32
set "result=%errorlevel%"
popd
if not "%result%"=="0" echo Command failed with exit code %result%.
if not defined CI if not defined VORTEX_BUILD_NO_PAUSE if "%~1"=="" pause
exit /b %result%
