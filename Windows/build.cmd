@echo off
setlocal
cd /d "%~dp0"
if not defined VSCMD_ARG_TGT_ARCH (
  for /f "usebackq tokens=*" %%i in (`"%ProgramFiles(x86)%\Microsoft Visual Studio\Installer\vswhere.exe" -latest -products * -property installationPath`) do set "VS=%%i"
  call :compiler
  if errorlevel 1 exit /b 1
)
if not exist ..\.build\windows mkdir ..\.build\windows
set "OUT=..\.build\windows"
set "CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if not exist "%CSC%" set "CSC=%WINDIR%\Microsoft.NET\Framework\v4.0.30319\csc.exe"
set "CSFLAGS=/nologo /optimize+ /platform:anycpu /codepage:65001 /r:System.IO.Compression.dll /r:System.Windows.Forms.dll /r:System.Drawing.dll"
"%CSC%" %CSFLAGS% /target:winexe /out:"%OUT%\Check.exe" Update.cs || exit /b 1
"%CSC%" %CSFLAGS% /target:exe /main:UpdateChecks /out:"%OUT%\UpdateChecks.exe" Update.cs UpdateChecks.cs || exit /b 1
pwsh -NoProfile -File Engine.ps1 || exit /b 1
set "FLAGS=/nologo /std:c++17 /MT /W4 /O2 /EHsc /utf-8 /DUNICODE /D_UNICODE /D_CRT_SECURE_NO_WARNINGS /guard:cf"
rc /nologo /fo "%OUT%\App.res" App.rc || exit /b 1
cl %FLAGS% Main.cpp /Fo"%OUT%\Main.obj" /Fe"%OUT%\Caldas.exe" /link /MANIFEST:NO /SUBSYSTEM:WINDOWS /DYNAMICBASE /NXCOMPAT /GUARD:CF "%OUT%\App.res" user32.lib gdi32.lib shell32.lib ole32.lib advapi32.lib d3d11.lib gdiplus.lib winmm.lib dwmapi.lib shcore.lib wtsapi32.lib uuid.lib || exit /b 1
"%OUT%\UpdateChecks.exe" "%OUT%\Caldas.exe" UpdateFixture.txt || exit /b 1
cd "%OUT%"
if exist check.log del check.log
start /wait "" Caldas.exe --self-test
set "RESULT=%errorlevel%"
if exist check.log type check.log
exit /b %RESULT%

:compiler
if not defined VS exit /b 1
if /i "%PROCESSOR_ARCHITECTURE%"=="ARM64" (
    call "%VS%\Common7\Tools\VsDevCmd.bat" -arch=arm64 -host_arch=arm64
) else (
    call "%VS%\Common7\Tools\VsDevCmd.bat" -arch=x64 -host_arch=x64
)
exit /b %errorlevel%
