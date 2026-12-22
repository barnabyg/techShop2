@ECHO OFF
SETLOCAL
REM TechShop2 launcher: double-click to start the game.
REM Forwards any extra arguments to Godot, e.g. run.bat -- --spawn-customer

REM %~dp0 ends in a backslash, which would escape the closing quote of
REM "%~dp0" and merge --path with the scene argument; strip it.
SET "ROOT=%~dp0"
SET "ROOT=%ROOT:~0,-1%"

REM 1. GODOT_BIN (the convention used by docs/verification.md and tools/verify.py).
IF DEFINED GODOT_BIN (
    IF EXIST "%GODOT_BIN%" (
        SET "GODOT_EXE=%GODOT_BIN%"
        GOTO launch
    )
    ECHO WARNING: GODOT_BIN is set to "%GODOT_BIN%" but that file does not exist. Searching elsewhere...
)

REM 2. godot on PATH.
FOR /F "delims=" %%I IN ('where godot 2^>nul') DO (
    IF NOT DEFINED GODOT_EXE SET "GODOT_EXE=%%I"
)
IF DEFINED GODOT_EXE GOTO launch

REM 3. Common install / download locations. Prefer the console build so
REM    errors stay visible; fall back to the plain build.
FOR %%D IN ("%~dp0" "%USERPROFILE%\Godot" "%LOCALAPPDATA%\Programs\Godot" "%ProgramFiles%\Godot" "%USERPROFILE%\Downloads") DO (
    IF NOT DEFINED GODOT_EXE (
        FOR /F "delims=" %%I IN ('where /R "%%~D" Godot_v*_win64_console.exe 2^>nul') DO (
            IF NOT DEFINED GODOT_EXE SET "GODOT_EXE=%%I"
        )
    )
    IF NOT DEFINED GODOT_EXE (
        FOR /F "delims=" %%I IN ('where /R "%%~D" Godot_v*_win64.exe 2^>nul') DO (
            IF NOT DEFINED GODOT_EXE SET "GODOT_EXE=%%I"
        )
    )
)

IF NOT DEFINED GODOT_EXE (
    ECHO ERROR: Godot was not found.
    ECHO.
    ECHO Download the pinned Godot 4.8-stable Windows build, extract it,
    ECHO and either set GODOT_BIN to the extracted console exe or put
    ECHO Godot on your PATH. See tools/pins.json for the exact file and
    ECHO SHA-256, and docs/verification.md for setup details.
    ECHO.
    ECHO   Example: setx GODOT_BIN "C:\path\to\Godot_v4.8-stable_win64_console.exe"
    PAUSE
    EXIT /B 1
)

:launch
ECHO Starting TechShop2 with: "%GODOT_EXE%"
REM Import first so the .godot/ global-class cache is created/refreshed.
REM Without this, a fresh checkout (or a cache predating a new
REM class_name) fails to parse scripts that use global class names,
REM e.g. Shop referencing ArrivalSchedule.
"%GODOT_EXE%" --headless --import --path "%ROOT%"
IF ERRORLEVEL 1 (
    ECHO.
    ECHO Godot import failed.
    PAUSE
    EXIT /B %ERRORLEVEL%
)
"%GODOT_EXE%" --path "%ROOT%" res://scenes/shop.tscn %*
IF ERRORLEVEL 1 (
    ECHO.
    ECHO Godot exited with an error.
    PAUSE
    EXIT /B %ERRORLEVEL%
)
ENDLOCAL
