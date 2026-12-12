@echo off
setlocal
cd /d "%~dp0..\.." || exit /b 1
if not "%~1"=="" goto args
choice /c WA /m "Build with hxcpp cache: [W] Windows, [A] Android"
if errorlevel 3 exit /b 1
if errorlevel 2 goto android
if not errorlevel 1 exit /b 1
haxe -cp art/tools --run CachedBuild windows
goto done
:android
haxe -cp art/tools --run CachedBuild android
:done
set "result=%errorlevel%"
pause
exit /b %result%
:args
haxe -cp art/tools --run CachedBuild %*
exit /b %errorlevel%
