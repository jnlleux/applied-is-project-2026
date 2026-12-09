#!/usr/bin/env bash
# AutoRent: start the FastAPI server for the mobile app (labs 9-11).
# macOS: double-click this file in Finder, or run ./start_backend.command
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# The project needs Python 3.11+ (macOS Command Line Tools ship 3.9).
is_new() { "$1" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 11) else 1)' 2>/dev/null; }
PY=""
for c in python3.13 python3.12 python3.11 python3; do
  if command -v "$c" >/dev/null 2>&1 && is_new "$c"; then PY="$c"; break; fi
done
if [ -z "$PY" ]; then
  echo "Python 3.11+ табылмады. Алдымен ./install_tools.command іске қосыңыз (немесе: brew install python@3.12)."
  read -r -p "Enter басыңыз..." _ || true
  exit 1
fi
echo "== Using $("$PY" --version)"

if [ -d .venv ] && ! is_new .venv/bin/python; then
  echo "== Old .venv (Python < 3.11) found, recreating"
  rm -rf .venv
fi
if [ ! -d .venv ]; then
  echo "== Creating Python virtual environment (.venv)"
  "$PY" -m venv .venv
fi
source .venv/bin/activate
echo "== Installing server packages"
python -m pip install -q --upgrade pip
python -m pip install -q fastapi uvicorn sqlmodel

if [ ! -f database.db ]; then
  echo "== Creating demo database"
  python seed.py
fi

# Richer demo data (cars, clients, bookings with QR) for the defence; skipped if present.
python -m scripts.demo_data

# Local demo accounts: created once, password saved only in data/DEMO_LOGINS.txt (git-ignored).
if [ ! -f data/users.json ]; then
  echo "== Creating demo staff accounts"
  python - <<'EOF'
import secrets, string
from pathlib import Path
from app.security import hash_password, write_accounts
password = 'Demo' + ''.join(secrets.choice(string.ascii_letters + string.digits) for _ in range(8)) + '2026'
write_accounts({u: {'role': r, 'password_hash': hash_password(password)} for u, r in [('admin', 'admin'), ('reader', 'viewer')]})
p = Path('data/DEMO_LOGINS.txt')
p.write_text(f'admin / {password}   (admin)\nreader / {password}   (viewer)\nClients register in the app.\n')
p.chmod(0o600)
EOF
fi
echo
echo "Demo logins: data/DEMO_LOGINS.txt"
echo "Server: http://127.0.0.1:8000/docs   (Android emulator: http://10.0.2.2:8000)"
echo "Keep this window open. Stop: Ctrl+C"
python -m uvicorn app.main:app --host 0.0.0.0 --port 8000
