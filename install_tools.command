#!/usr/bin/env bash
# AutoRent (labs 9-11): one-time installation of Python 3.12 and Flutter on macOS via Homebrew.
set -euo pipefail
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"
pause() { read -r -p "Enter басыңыз..." _ || true; }

if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew орнатылмаған. Оны https://brew.sh сайтындағы бір жолдық командамен орнатыңыз,"
  echo "сосын осы файлды қайта іске қосыңыз."
  pause; exit 1
fi

echo "== Python 3.12"
brew list python@3.12 >/dev/null 2>&1 || brew install python@3.12

echo "== Flutter"
command -v flutter >/dev/null 2>&1 || brew install --cask flutter
flutter --version

echo "== Android SDK лицензиялары (сұрақтарға y деп жауап беріңіз)"
flutter doctor --android-licenses || true

echo "== flutter doctor"
flutter doctor || true
echo
echo "Дайын. Енді: ./start_backend.command  және  ./start_mobile.command"
pause
