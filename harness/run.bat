@echo off
setlocal
cd /d "%~dp0"

rem If the harness server is already running (e.g. started by Claude's preview),
rem just open the page in the default browser.
netstat -an | findstr /c:":8932" | findstr /c:"LISTENING" >nul
if %errorlevel%==0 (
  echo Harness server already running on port 8932 - opening the page.
  start "" "http://127.0.0.1:8932/harness/index.html"
  exit /b 0
)

rem Resolve a Python launcher (python or py).
where python >nul 2>nul
if %errorlevel%==0 (set PY=python) else (set PY=py)

rem Open the page after a short delay so the server is up first.
start "" /min cmd /c "timeout /t 1 /nobreak >nul && start http://127.0.0.1:8932/harness/index.html"

echo Starting MilkyWay harness server on http://127.0.0.1:8932
echo Close this window (or press Ctrl+C) to stop the server.
%PY% serve.py

rem If we get here, the server exited (crash or Ctrl+C) - keep the window open
rem so any error message stays readable.
pause
