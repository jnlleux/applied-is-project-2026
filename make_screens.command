#!/usr/bin/env bash
# AutoRent: tour of the mobile app on the emulator; saves screenshots to docs/report/screens/mobile/.
# Needs the server running (./start_backend.command in another window).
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


if ! curl -fs http://127.0.0.1:8000/docs >/dev/null; then
  echo "Сервер іске қосылмаған. Басқа терезеде ./start_backend.command іске қосыңыз да, осы файлды қайта ашыңыз."
  read -r -p "Enter басыңыз..." _
  exit 1
fi
LOGINS=../data/DEMO_LOGINS.txt
pass_of() { awk -v u="$1" '$1==u {print $3}' "$LOGINS"; }

echo "== flutter analyze"
mkdir -p ../docs/report
flutter analyze 2>&1 | tee ../docs/report/flutter_analyze.txt || true
echo "== flutter test"
flutter test --reporter expanded 2>&1 | tee ../docs/report/flutter_test.txt || true
echo "== Скриншоттар: эмуляторда қосымша өзі ашылып, экрандарды аралайды (3-4 минут)"
DEVICE="$("$ADB" devices | awk '/^emulator-.*device$/ {print $1; exit}')"
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/screens_test.dart -d "$DEVICE" \
  --dart-define=ADMIN_PASS="$(pass_of admin)" --dart-define=CLIENT_USER=dana --dart-define=CLIENT_PASS="$(pass_of dana)" \
  2>&1 | tee ../docs/report/screens_log.txt || true
COUNT=$(ls ../docs/report/screens/mobile 2>/dev/null | wc -l)
echo "== Дайын: $COUNT скриншот -> docs/report/screens/mobile/"
open ../docs/report/screens/mobile 2>/dev/null || true
