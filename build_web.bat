@echo off
REM Release web build with CanvasKit bundled in build\web\canvaskit (no Google CDN needed).
flutter build web --release --no-web-resources-cdn
