#!/usr/bin/env bash
# Generates the platform folders (android/ios/web) that `flutter create` owns,
# then allows plain HTTP to the local lab server on Android (10.0.2.2:8000).
# Works with macOS (BSD) and Linux tools: manifest edits use perl.
set -euo pipefail
cd "$(dirname "$0")"
flutter create . --project-name autorent_mobile --org kz.autorent --platforms=android,ios,web
rm -f test/widget_test.dart   # default counter test from the template
MANIFEST=android/app/src/main/AndroidManifest.xml
grep -q usesCleartextTraffic "$MANIFEST" ||
  perl -0pi -e 's/<application/<application android:usesCleartextTraffic="true"/' "$MANIFEST"
grep -q 'android.permission.INTERNET' "$MANIFEST" ||
  perl -0pi -e 's/(\s*)<application/$1<uses-permission android:name="android.permission.INTERNET"\/>$1<application/' "$MANIFEST"
flutter pub get
echo "OK. Run: flutter run   (Android emulator)  or  flutter run -d chrome"
