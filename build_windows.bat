@echo off
REM build_windows.bat — Build Lorris on Windows using Qt 6.11.0 + MinGW 13.1.0 (64-bit)
REM Usage:
REM   build_windows.bat              incremental build
REM   build_windows.bat --clean      clean everything and rebuild from scratch
REM   build_windows.bat -j 8         use 8 parallel jobs (default: 4)
REM
REM Requires Qt 6.11.0 and MinGW 13.1.0 (64-bit) installed under C:\Qt

setlocal EnableDelayedExpansion

REM ── Toolchain paths ──────────────────────────────────────────────────────────
set QT_DIR=C:\Qt\6.11.0\mingw_64
set MINGW_DIR=C:\Qt\Tools\mingw1310_64
set QMAKE=%QT_DIR%\bin\qmake.exe
set MAKE=%MINGW_DIR%\bin\mingw32-make.exe

REM ── Add Qt and MinGW to PATH ──────────────────────────────────────────────────
set PATH=%QT_DIR%\bin;%MINGW_DIR%\bin;%PATH%

REM ── Defaults ─────────────────────────────────────────────────────────────────
set JOBS=4
set CLEAN=0
set SCRIPT_DIR=%~dp0
REM Remove trailing backslash
if "%SCRIPT_DIR:~-1%"=="\" set SCRIPT_DIR=%SCRIPT_DIR:~0,-1%

REM ── Parse arguments ─────────────────────────────────────────────��─────────────
:parse_args
if "%~1"=="" goto :done_args
if /I "%~1"=="--clean" (
    set CLEAN=1
    shift
    goto :parse_args
)
if /I "%~1"=="-j" (
    set JOBS=%~2
    shift
    shift
    goto :parse_args
)
echo Unknown argument: %~1
exit /b 1
:done_args

REM ── Verify tools exist ────────────────────────────────────────────────────────
if not exist "%QMAKE%" (
    echo ERROR: qmake not found at %QMAKE%
    echo Please install Qt 6.11.0 with MinGW 13.1.0 64-bit.
    exit /b 1
)
if not exist "%MAKE%" (
    echo ERROR: mingw32-make not found at %MAKE%
    echo Please install MinGW 13.1.0 64-bit via the Qt installer.
    exit /b 1
)

echo.
echo =^> Using qmake: %QMAKE%
"%QMAKE%" --version
echo =^> Using make:  %MAKE%
echo =^> Parallel jobs: %JOBS%
echo.

REM ── Clean ─────────────────────────────────────────────────────────────────────
if "%CLEAN%"=="1" (
    echo =^> Cleaning build artifacts...
    if exist "%SCRIPT_DIR%\dep\qwt\lib"           rmdir /s /q "%SCRIPT_DIR%\dep\qwt\lib"
    if exist "%SCRIPT_DIR%\dep\qscintilla2\lib"   rmdir /s /q "%SCRIPT_DIR%\dep\qscintilla2\lib"
    if exist "%SCRIPT_DIR%\bin"                   rmdir /s /q "%SCRIPT_DIR%\bin"
    if exist "%SCRIPT_DIR%\moc"                   rmdir /s /q "%SCRIPT_DIR%\moc"
    if exist "%SCRIPT_DIR%\obj"                   rmdir /s /q "%SCRIPT_DIR%\obj"
    if exist "%SCRIPT_DIR%\qrc"                   rmdir /s /q "%SCRIPT_DIR%\qrc"
    if exist "%SCRIPT_DIR%\ui"                    rmdir /s /q "%SCRIPT_DIR%\ui"
    REM Remove generated Makefiles and intermediate build dirs inside dep
    if exist "%SCRIPT_DIR%\dep\qwt\Makefile"                  del /f "%SCRIPT_DIR%\dep\qwt\Makefile"
    if exist "%SCRIPT_DIR%\dep\qwt\src\Makefile"              del /f "%SCRIPT_DIR%\dep\qwt\src\Makefile"
    if exist "%SCRIPT_DIR%\dep\qwt\src\Makefile.Release"      del /f "%SCRIPT_DIR%\dep\qwt\src\Makefile.Release"
    if exist "%SCRIPT_DIR%\dep\qwt\src\Makefile.Debug"        del /f "%SCRIPT_DIR%\dep\qwt\src\Makefile.Debug"
    if exist "%SCRIPT_DIR%\dep\qwt\src\moc"                   rmdir /s /q "%SCRIPT_DIR%\dep\qwt\src\moc"
    if exist "%SCRIPT_DIR%\dep\qwt\src\release"               rmdir /s /q "%SCRIPT_DIR%\dep\qwt\src\release"
    if exist "%SCRIPT_DIR%\dep\qwt\src\debug"                 rmdir /s /q "%SCRIPT_DIR%\dep\qwt\src\debug"
    if exist "%SCRIPT_DIR%\dep\qwt\textengines\Makefile"      del /f "%SCRIPT_DIR%\dep\qwt\textengines\Makefile"
    if exist "%SCRIPT_DIR%\dep\qscintilla2\Makefile"          del /f "%SCRIPT_DIR%\dep\qscintilla2\Makefile"
    if exist "%SCRIPT_DIR%\dep\qscintilla2\Makefile.Release"  del /f "%SCRIPT_DIR%\dep\qscintilla2\Makefile.Release"
    if exist "%SCRIPT_DIR%\dep\qscintilla2\Makefile.Debug"    del /f "%SCRIPT_DIR%\dep\qscintilla2\Makefile.Debug"
    if exist "%SCRIPT_DIR%\dep\qscintilla2\release"           rmdir /s /q "%SCRIPT_DIR%\dep\qscintilla2\release"
    if exist "%SCRIPT_DIR%\dep\qscintilla2\debug"             rmdir /s /q "%SCRIPT_DIR%\dep\qscintilla2\debug"
    if exist "%SCRIPT_DIR%\src\Makefile"                      del /f "%SCRIPT_DIR%\src\Makefile"
    if exist "%SCRIPT_DIR%\src\Makefile.Release"              del /f "%SCRIPT_DIR%\src\Makefile.Release"
    if exist "%SCRIPT_DIR%\src\Makefile.Debug"                del /f "%SCRIPT_DIR%\src\Makefile.Debug"
    if exist "%SCRIPT_DIR%\src\release"                       rmdir /s /q "%SCRIPT_DIR%\src\release"
    if exist "%SCRIPT_DIR%\src\debug"                         rmdir /s /q "%SCRIPT_DIR%\src\debug"
    echo    Clean done.
    echo.
)

REM ── Build bundled Qwt ─────────────────────────────────────────────────────────
echo =^> Building bundled Qwt...
set QWT_LIB=%SCRIPT_DIR%\dep\qwt\lib\qwt.dll

if "%CLEAN%"=="0" if exist "%QWT_LIB%" (
    echo    qwt.dll already built -- skipping (use --clean to rebuild^)
    goto :build_qsci
)

cd /d "%SCRIPT_DIR%\dep\qwt"
"%QMAKE%" -o Makefile qwt.pro
if errorlevel 1 ( echo ERROR: qmake failed for Qwt & exit /b 1 )
"%MAKE%" -j%JOBS%
if errorlevel 1 ( echo ERROR: make failed for Qwt & exit /b 1 )
cd /d "%SCRIPT_DIR%"

if not exist "%QWT_LIB%" (
    echo ERROR: Qwt build failed -- %QWT_LIB% not found
    exit /b 1
)
echo    Qwt built: %QWT_LIB%
echo.

REM ── Build bundled QScintilla2 ─────────────────────────────────────────────────
:build_qsci
echo =^> Building bundled QScintilla2...
set QSCI_LIB=%SCRIPT_DIR%\dep\qscintilla2\lib\qscintilla2_lorris.dll

if "%CLEAN%"=="0" if exist "%QSCI_LIB%" (
    echo    qscintilla2_lorris.dll already built -- skipping (use --clean to rebuild^)
    goto :build_lorris
)

cd /d "%SCRIPT_DIR%\dep\qscintilla2"
"%QMAKE%" -o Makefile qscintilla2.pro CONFIG+=release
if errorlevel 1 ( echo ERROR: qmake failed for QScintilla2 & exit /b 1 )
"%MAKE%" -j%JOBS%
if errorlevel 1 ( echo ERROR: make failed for QScintilla2 & exit /b 1 )
cd /d "%SCRIPT_DIR%"

if not exist "%QSCI_LIB%" (
    echo ERROR: QScintilla2 build failed -- %QSCI_LIB% not found
    exit /b 1
)
echo    QScintilla2 built: %QSCI_LIB%
echo.

REM ── Build main Lorris application ─────────────────────────────────────────────
:build_lorris
echo =^> Building Lorris...
cd /d "%SCRIPT_DIR%\src"
"%QMAKE%" -o Makefile src.pro CONFIG+=release
if errorlevel 1 ( echo ERROR: qmake failed for Lorris & exit /b 1 )
"%MAKE%" -j%JOBS%
if errorlevel 1 ( echo ERROR: make failed for Lorris & exit /b 1 )
cd /d "%SCRIPT_DIR%"

set LORRIS_EXE=%SCRIPT_DIR%\bin\release\Lorris.exe
if not exist "%LORRIS_EXE%" (
    echo ERROR: Build failed -- %LORRIS_EXE% not found
    exit /b 1
)

echo.
echo =^> Build successful!
echo    Executable: %LORRIS_EXE%
echo.
echo    To run: start "" "%LORRIS_EXE%"
echo.

endlocal
