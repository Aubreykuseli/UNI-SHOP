@echo off
setlocal
cd /d "%~dp0"

rem Usage: set-secrets.cmd [project-ref]
set "REF=%~1"
if "%REF%"=="" set "REF=zoqibqadvlnckbcciosc"

node prepare-secrets.js
if errorlevel 1 exit /b 1

echo.
echo Setting secrets on project %REF% ...
call npx supabase secrets set --env-file .secrets.final.env --project-ref %REF%
set "ERR=%errorlevel%"
del /q .secrets.final.env >nul 2>nul

if not "%ERR%"=="0" (
  echo.
  echo Failed. If it says you are not logged in, run:  npx supabase login
  exit /b %ERR%
)

echo.
echo Done. Secrets now on the project:
call npx supabase secrets list --project-ref %REF%
exit /b 0
