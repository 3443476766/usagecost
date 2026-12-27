@echo off
rem SPDX-License-Identifier: Apache-2.0
rem ============================================================
rem  usagecost - one-click demo for Windows
rem
rem  This file intentionally stays ASCII-only:
rem  cmd.exe parses the batch file with the system code page, so
rem  raw UTF-8 Chinese inside a .bat breaks the syntax. Project
rem  names here are ASCII; the Chinese equivalents are in the
rem  README and in run_demo.sh. The report body itself is still
rem  Chinese because it is printed by moon after chcp 65001.
rem
rem  Sample price: doubao-seed-2.1-lite, 0.80 / 2.70 CNY per M
rem  tokens -> 800 / 2700 micro-CNY per 1k tokens.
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

set USAGE=2026-12-05,contract,doubao-seed-2.1-lite,1200,800;2026-12-05,feedback,doubao-seed-2.1-lite,1500,600
set PRICE=doubao-seed-2.1-lite,800,2700

echo ==========================================================
echo  Scenario 1 - one project, one model (no budget)
echo ==========================================================
moon run cmd/main -- "2026-12-05,contract,doubao-seed-2.1-lite,1200,800" "%PRICE%"
echo.

echo ==========================================================
echo  Scenario 2 - budget 10000, warn at 80 percent -^> normal
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 10000 --warn 80
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 3 - same budget, warn at 50 percent -^> WARNING
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 10000 --warn 50
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 4 - budget 5000, warn at 80 percent -^> OVER BUDGET
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 5000 --warn 80
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 5 - CSV output
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" --csv
echo.

echo ==========================================================
echo  Scenario 6 - tolerant input (extra spaces, trailing semicolon)
echo ==========================================================
rem  Full-width punctuation cannot live in this ASCII batch file.
rem  It is covered by run_demo.sh and by the test suite instead.
moon run cmd/main -- "2026-12-05, contract , doubao-seed-2.1-lite , 1200 , 800 ;" "doubao-seed-2.1-lite,800,2700" 10000
echo.

echo ==========================================================
echo  Scenario 7 - pre-call budget check (--check): allow, then block
echo ==========================================================
moon run cmd/main -- --check "2026-12-05,contract,doubao-seed-2.1-lite,1200,800;2026-12-06,contract,doubao-seed-2.1-lite,2000,800" "%PRICE%" 10000
echo [exit code] %ERRORLEVEL%
echo.
moon run cmd/main -- --check "2026-12-05,contract,doubao-seed-2.1-lite,1200,800;2026-12-06,contract,doubao-seed-2.1-lite,2000,2000" "%PRICE%" 10000
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Scenario 8 - machine-readable output (--json)
echo ==========================================================
moon run cmd/main -- "%USAGE%" "%PRICE%" 10000 --warn 50 --json
echo [exit code] %ERRORLEVEL%
echo.

echo ==========================================================
echo  Test suite
echo ==========================================================
moon test
if not "%DEMO_NO_PAUSE%"=="1" pause
