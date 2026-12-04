#!/bin/bash
# Vercel build step: Vercel has no Flutter, so install it here, then build the website into build/web.
set -euo pipefail
FLUTTER_VERSION="${FLUTTER_VERSION:-stable}"
if [ ! -d "$HOME/flutter" ]; then
  git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git "$HOME/flutter"
fi
export PATH="$HOME/flutter/bin:$PATH"
export FLUTTER_SUPPRESS_ANALYTICS=true
flutter config --no-analytics >/dev/null 2>&1 || true
flutter precache --web
flutter --version
flutter pub get
flutter build web --release --base-href /
ls build/web | head -20
test -f build/web/flutter_bootstrap.js && test -f build/web/main.dart.js
