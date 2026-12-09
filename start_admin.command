#!/usr/bin/env bash
# AutoRent: Streamlit admin panel from labs 3-8 (http://localhost:8501).
# Needs the API running: start ./start_backend.command first, in another window.
set -euo pipefail
cd "$(dirname "$0")"
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

if [ ! -x .venv/bin/python ]; then
  echo "Алдымен ./start_backend.command іске қосыңыз (ол .venv ортасын жасайды)."
  read -r -p "Enter басыңыз..." _ || true
  exit 1
fi
source .venv/bin/activate
python -c "import streamlit, requests, qrcode, cv2" 2>/dev/null || {
  echo "== Installing Streamlit, QR libraries"
  python -m pip install -q streamlit requests qrcode opencv-python-headless
}

if ! curl -s -o /dev/null http://127.0.0.1:8000/categories; then
  echo "!! API (http://127.0.0.1:8000) жауап бермейді. ./start_backend.command іске қосылғанын тексеріңіз."
fi

echo "Admin panel: http://localhost:8501   (логин/пароль: data/DEMO_LOGINS.txt)"
echo "Stop: Ctrl+C"
( sleep 4; open http://localhost:8501 ) &
# headless: skip Streamlit's first-run e-mail prompt; the browser is opened above.
STREAMLIT_SERVER_HEADLESS=true STREAMLIT_BROWSER_GATHER_USAGE_STATS=false \
  python -m streamlit run app/frontend/ui.py --server.port 8501 --client.toolbarMode viewer
