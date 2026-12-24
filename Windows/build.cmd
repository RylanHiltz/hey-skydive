@echo off
setlocal
cd /d "%~dp0"
set "FX=%SystemRoot%\Microsoft.NET\Framework64\v4.0.30319"
if not exist "%FX%\csc.exe" set "FX=%SystemRoot%\Microsoft.NET\Framework\v4.0.30319"
if not exist "%FX%\csc.exe" (
    echo Missing .NET Framework compiler.
    exit /b 1
)
set "REF=%ProgramFiles(x86)%\Reference Assemblies\Microsoft\Framework\.NETFramework\v4.8"
if not exist "bin" mkdir bin
set "LIBS="
set "FLAGS=/nologo /noconfig /codepage:65001 /optimize+ /platform:anycpu /r:System.dll /r:System.Core.dll"
"%FX%\csc.exe" %FLAGS% /target:exe /out:bin\Checks.exe Core.cs Startup.cs Tests\Checks.cs || exit /b 1
bin\Checks.exe || exit /b 1
for %%A in (System.Speech UIAutomationClient UIAutomationTypes WindowsBase) do call :resolve %%A || exit /b 1
"%FX%\csc.exe" %FLAGS% /r:System.Drawing.dll /r:System.Windows.Forms.dll /r:System.Xml.dll %LIBS% /target:winexe /win32manifest:App.manifest /out:bin\HeySkydive.exe Core.cs Startup.cs Speech.cs Skydive.cs Tray.cs Version.cs || exit /b 1
echo Built %CD%\bin\HeySkydive.exe
exit /b 0

:resolve
for %%F in ("%REF%\%1.dll" "%FX%\WPF\%1.dll" "%FX%\%1.dll") do if exist "%%~F" (
    set LIBS=%LIBS% /r:"%%~F"
    exit /b 0
)
for /d %%D in ("%SystemRoot%\Microsoft.NET\assembly\GAC_MSIL\%1\v4.0_*") do if exist "%%~D\%1.dll" (
    set LIBS=%LIBS% /r:"%%~D\%1.dll"
    exit /b 0
)
echo Missing .NET Framework library %1.dll
exit /b 1
