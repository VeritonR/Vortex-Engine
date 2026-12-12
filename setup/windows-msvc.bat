@echo off
setlocal
set "installer=%TEMP%\VortexVS2022-%RANDOM%-%RANDOM%.exe"
if exist "%installer%" exit /b 1
curl.exe -fSL "https://aka.ms/vs/17/release/vs_Community.exe" -o "%installer%" || exit /b 1
start "" /wait "%installer%" --wait --passive --norestart --add Microsoft.VisualStudio.Workload.NativeDesktop --includeRecommended
set "result=%errorlevel%"
del "%installer%"
if "%result%"=="3010" echo Restart Windows to finish installing Visual Studio.
if not defined CI pause
exit /b %result%
