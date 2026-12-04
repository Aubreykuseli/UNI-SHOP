@echo off
setlocal
cd /d "%~dp0"

if exist secrets.env (
  echo scripts\secrets.env already exists, so nothing was changed.
  echo Delete it first if you really want new random values.
  exit /b 1
)

where node >nul 2>nul
if errorlevel 1 (
  echo Node.js is not installed or not on PATH. Install it from https://nodejs.org and try again.
  exit /b 1
)

call :rnd NOTIFY_WEBHOOK_SECRET
call :rnd REVIEW_SECRET
call :rnd PAYCHANGU_WEBHOOK_SECRET

> secrets.env echo # UNI-SHOP edge function secrets. Never commit or share this file.
>> secrets.env echo.
>> secrets.env echo # Random values, generated for you
>> secrets.env echo NOTIFY_WEBHOOK_SECRET=%NOTIFY_WEBHOOK_SECRET%
>> secrets.env echo REVIEW_SECRET=%REVIEW_SECRET%
>> secrets.env echo PAYCHANGU_WEBHOOK_SECRET=%PAYCHANGU_WEBHOOK_SECRET%
>> secrets.env echo.
>> secrets.env echo # Fill these in from your accounts (Gmail is only for billing reminder emails, optional)
>> secrets.env echo PAYCHANGU_SECRET_KEY=
>> secrets.env echo GMAIL_USER=
>> secrets.env echo GMAIL_APP_PASSWORD=
>> secrets.env echo GEOAPIFY_API_KEY=
>> secrets.env echo.
>> secrets.env echo # Optional
>> secrets.env echo EMAIL_FROM_NAME=UNI-SHOP
>> secrets.env echo SENTRY_DSN=
>> secrets.env echo RELEASE=
>> secrets.env echo.
>> secrets.env echo # FIREBASE_SERVICE_ACCOUNT: save the Firebase service account key as
>> secrets.env echo # scripts\firebase-service-account.json and set-secrets.cmd adds it for you.

echo.
echo Created scripts\secrets.env with these random values:
echo.
echo   NOTIFY_WEBHOOK_SECRET    = %NOTIFY_WEBHOOK_SECRET%   (database webhook header x-webhook-secret)
echo   REVIEW_SECRET            = %REVIEW_SECRET%   (header x-review-secret for verification-review)
echo   PAYCHANGU_WEBHOOK_SECRET = %PAYCHANGU_WEBHOOK_SECRET%   (also set this in the PayChangu dashboard)
echo.
echo Next: open scripts\secrets.env, fill the blank values, then run scripts\set-secrets.cmd
exit /b 0

:rnd
for /f "usebackq" %%i in (`node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"`) do set "%~1=%%i"
exit /b 0
