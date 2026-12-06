@echo off
rem ============================================================
rem  usagecost - one-click demo for Windows
rem  Switches console to UTF-8 first, otherwise Chinese output
rem  is decoded as GBK and lines get glued together.
rem ============================================================
chcp 65001 >nul 2>nul
cd /d "%~dp0"

where moon >nul 2>nul
if errorlevel 1 (
  echo [ERROR] "moon" not found on PATH.
  echo Install the MoonBit toolchain first: https://www.moonbitlang.com/download/
  echo Then reopen this window and run again.
  pause
  exit /b 1
)

set USAGE=2026-12-01,alpha,gpt-4o-mini,1000,500;2026-12-01,beta,deepseek-flash,2000,1000
set PRICE=gpt-4o-mini,150,600;deepseek-flash,28,42

echo ==========================================================
echo  Scenario 1 - one project, one model (no budget)
echo ==========================================================
moon run cmd/main -- "2026-12-01,alpha,gpt-4o-mini,1000,500" "gpt-4o-mini,150,600"
echo.

echo ==========================================================
echo  Scenario 2 - budget 1000, warn at 80 percent -^> normal
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 1000 --warn 80
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 3 - same budget, warn at 50 percent -^> WARNING
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 1000 --warn 50
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 4 - budget 500, warn at 80 percent -^> OVER BUDGET
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 500 --warn 80
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 5 - CSV output
echo ==========================================================
moon run cmd/main -- "2026-12-01,alpha,gpt-4o-mini,1000,500;2026-12-02,alpha,deepseek-flash,2000,1000" "%PRICE%" --csv
echo.

echo ==========================================================
echo  Scenario 6 - tolerant input (full-width commas, spaces)
echo ==========================================================
moon run cmd/main -- "2026-12-01, alpha , gpt-4o-mini , 1000 , 500 ;" "gpt-4o-mini,150,600" 1000
echo.

echo ==========================================================
echo  Test suite
echo ==========================================================
moon test
if not "%DEMO_NO_PAUSE%"=="1" pause
