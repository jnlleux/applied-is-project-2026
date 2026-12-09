#!/usr/bin/env bash
# AutoRent Mobile: prepare the Flutter project, start an Android emulator, run the app.
# macOS: double-click this file in Finder, or run ./start_mobile.command
set -euo pipefail
cd "$(dirname "$0")/mobile"
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/development/flutter/bin:$HOME/flutter/bin:$PATH"

if ! command -v flutter >/dev/null 2>&1; then
  echo "Flutter табылмады. Алдымен ./install_tools.command іске қосыңыз"
  echo "(немесе: brew install --cask flutter), содан кейін осы файлды қайта іске қосыңыз."
  read -r -p "Enter басыңыз..." _
  exit 1
fi

[ -d android ] || ./setup.sh
flutter pub get

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
ADB="$SDK/platform-tools/adb"
if ! "$ADB" devices 2>/dev/null | grep -q 'emulator-.*device$'; then
  AVD="$("$SDK/emulator/emulator" -list-avds 2>/dev/null | head -n 1 || true)"
  if [ -z "$AVD" ]; then
    echo "Android эмулятор табылмады: Android Studio → Device Manager → Create Virtual Device."
    read -r -p "Enter басыңыз..." _
    exit 1
  fi
  echo "== Starting emulator $AVD"
  nohup "$SDK/emulator/emulator" -avd "$AVD" >/dev/null 2>&1 &
  "$ADB" wait-for-device
  until [ "$("$ADB" shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ]; do sleep 2; done
fi

echo "== flutter analyze"
flutter analyze || echo "!! analyze ескертулері бар — жоғарыдан қараңыз"
echo "== flutter test"
flutter test || echo "!! Кейбір тесттер өтпеді — нәтижесін жоғарыдан қараңыз"
echo "== flutter run (сервер: http://10.0.2.2:8000)"
flutter run -d emulator
