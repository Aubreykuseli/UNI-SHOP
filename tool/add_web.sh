#!/usr/bin/env bash
# Adds the web platform and the one script tag the web image compressor needs.
# Run from the project folder:  bash tool/add_web.sh
set -e
flutter create . --org com.mtechsystems --project-name uni_shop --platforms=android,ios,web
INDEX=web/index.html
TAG='<script src="https://cdn.jsdelivr.net/npm/compressorjs@1.2.1/dist/compressor.min.js"></script>'
if ! grep -q compressorjs "$INDEX"; then
  sed -i.bak "s#</head>#  $TAG\n</head>#" "$INDEX" && rm -f "$INDEX.bak"
fi
sed -i.bak 's#<title>.*</title>#<title>UNI-SHOP</title>#' "$INDEX" && rm -f "$INDEX.bak"
flutter pub get
echo "Done. Run: flutter run -d chrome"
