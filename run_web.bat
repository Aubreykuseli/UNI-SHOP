@echo off
REM Runs UNI-SHOP in Chrome with CanvasKit served from your own machine, so it still starts when www.gstatic.com is blocked.
flutter run -d chrome --web-port 5000 --no-web-resources-cdn
