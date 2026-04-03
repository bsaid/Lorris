@echo off
REM deploy_windows.bat — Deploy Lorris on Windows as a distributable ZIP
REM Usage:
REM   deploy_windows.bat              deploy the already-built exe
REM   deploy_windows.bat --build      build first, then deploy
REM
REM Prerequisites:
REM   - Run build_windows.bat first (or pass --build to do it automatically)
REM   - Qt 6.11.0 with MinGW 13.1.0 (64-bit) installed under C:\Qt
REM
REM Output:
REM   bin\release\Lorris-windows.zip

setlocal EnableDelayedExpansion

REM ── Toolchain paths ──────────────────────────────────────────────────────────
set QT_DIR=C:\Qt\6.11.0\mingw_64
set MINGW_DIR=C:\Qt\Tools\mingw1310_64
set WINDEPLOYQT=%QT_DIR%\bin\windeployqt.exe

REM ── Add Qt and MinGW to PATH ──────────────────────────────────────────────────
set PATH=%QT_DIR%\bin;%MINGW_DIR%\bin;%PATH%

REM ── Defaults ─────────────────────────────────────────────────────────────────
set BUILD_FIRST=0
set SCRIPT_DIR=%~dp0
REM Remove trailing backslash
if "%SCRIPT_DIR:~-1%"=="\" set SCRIPT_DIR=%SCRIPT_DIR:~0,-1%

REM ── Parse arguments ───────────────────────────────────────────────────────────
:parse_args
if "%~1"=="" goto :done_args
if /I "%~1"=="--build" (
    set BUILD_FIRST=1
    shift
    goto :parse_args
)
echo Unknown argument: %~1
exit /b 1
:done_args

REM ── Optionally build first ────────────────────────────────────────────────────
if "%BUILD_FIRST%"=="1" (
    echo.
    echo =^> Building Lorris (via build_windows.bat^)...
    call "%SCRIPT_DIR%\build_windows.bat"
    if errorlevel 1 (
        echo ERROR: Build failed.
        exit /b 1
    )
)

REM ── Verify exe exists ─────────────────────────────────────────────────────────
set LORRIS_EXE=%SCRIPT_DIR%\bin\release\Lorris.exe
if not exist "%LORRIS_EXE%" (
    echo ERROR: Lorris.exe not found at %LORRIS_EXE%
    echo Run build_windows.bat first, or use deploy_windows.bat --build
    exit /b 1
)
echo.
echo =^> Exe found: %LORRIS_EXE%

REM ── Verify windeployqt exists ─────────────────────────────────────────────────
if not exist "%WINDEPLOYQT%" (
    echo ERROR: windeployqt not found at %WINDEPLOYQT%
    echo Please install Qt 6.11.0 with MinGW 13.1.0 64-bit.
    exit /b 1
)

REM ── Run windeployqt ───────────────────────────────────────────────────────────
echo.
echo =^> Running windeployqt (bundling Qt DLLs and plugins^)...
"%WINDEPLOYQT%" --release --no-translations "%LORRIS_EXE%"
if errorlevel 1 (
    echo ERROR: windeployqt failed.
    exit /b 1
)
echo    windeployqt complete.

REM ── Verify platform plugin was deployed ───────────────────────────────────────
echo.
echo =^> Verifying platform plugin...
set PLATFORM_PLUGIN=%SCRIPT_DIR%\bin\release\platforms\qwindows.dll
if not exist "%PLATFORM_PLUGIN%" (
    echo ERROR: Platform plugin missing: %PLATFORM_PLUGIN%
    echo windeployqt did not bundle qwindows.dll.
    echo Make sure windeployqt matches the Qt version used to build Lorris.
    exit /b 1
)
echo    Platform plugin present: %PLATFORM_PLUGIN%

REM ── Copy bundled dependency DLLs ─────────────────────────────────────────────
echo.
echo =^> Copying bundled dependency DLLs...

set QWT_DLL=%SCRIPT_DIR%\dep\qwt\lib\qwt.dll
set QSCI_DLL=%SCRIPT_DIR%\dep\qscintilla2\lib\qscintilla2_lorris.dll

if not exist "%QWT_DLL%" (
    echo ERROR: qwt.dll not found at %QWT_DLL%
    echo Run build_windows.bat first.
    exit /b 1
)
if not exist "%QSCI_DLL%" (
    echo ERROR: qscintilla2_lorris.dll not found at %QSCI_DLL%
    echo Run build_windows.bat first.
    exit /b 1
)

copy /y "%QWT_DLL%"  "%SCRIPT_DIR%\bin\release\" >nul
copy /y "%QSCI_DLL%" "%SCRIPT_DIR%\bin\release\" >nul
echo    Copied: qwt.dll
echo    Copied: qscintilla2_lorris.dll

REM ── Copy MinGW runtime DLLs ──────────────────────��────────────────────────────
echo.
echo =^> Copying MinGW runtime DLLs...

for %%F in (libgcc_s_seh-1.dll libstdc++-6.dll libwinpthread-1.dll) do (
    if exist "%MINGW_DIR%\bin\%%F" (
        copy /y "%MINGW_DIR%\bin\%%F" "%SCRIPT_DIR%\bin\release\" >nul
        echo    Copied: %%F
    ) else (
        echo    WARNING: %%F not found in %MINGW_DIR%\bin -- skipping
    )
)

REM ── Copy translation files ────────────────────────────────────────────────────
echo.
echo =^> Copying translation files...
if not exist "%SCRIPT_DIR%\bin\release\translations" (
    mkdir "%SCRIPT_DIR%\bin\release\translations"
)
if exist "%SCRIPT_DIR%\translations\Lorris.cs_CZ.qm" (
    copy /y "%SCRIPT_DIR%\translations\Lorris.cs_CZ.qm" "%SCRIPT_DIR%\bin\release\translations\" >nul
    echo    Copied: Lorris.cs_CZ.qm
)

REM ── Create ZIP archive ────────────────────────────────────────────────────────
echo.
echo =^> Creating ZIP archive...
set ZIP_PATH=%SCRIPT_DIR%\bin\release\Lorris-windows.zip

REM Remove existing ZIP if present
if exist "%ZIP_PATH%" del /f "%ZIP_PATH%"

powershell -NoProfile -Command ^
    "Compress-Archive -Path '%SCRIPT_DIR%\bin\release\*' -DestinationPath '%ZIP_PATH%' -Force"
if errorlevel 1 (
    echo ERROR: Failed to create ZIP archive.
    exit /b 1
)

REM ── Report ZIP size ───────────────────────────────────────────────────────────
for %%A in ("%ZIP_PATH%") do set ZIP_SIZE=%%~zA
set /a ZIP_MB=!ZIP_SIZE! / 1048576
echo    ZIP created: %ZIP_PATH% (!ZIP_MB! MB^)

REM ── Done ──────────────────────────────────────────────────────────────────────
echo.
echo =^> Deployment complete!
echo    EXE:  %LORRIS_EXE%
echo    ZIP:  %ZIP_PATH%
echo.
echo    To run:      start "" "%LORRIS_EXE%"
echo    To distribute: share %ZIP_PATH%
echo.

endlocal
