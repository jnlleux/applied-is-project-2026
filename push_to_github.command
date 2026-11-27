#!/usr/bin/env bash
# Publishes labs 9-11 (mobile app, customer API, tests, LAB_9 report) to GitHub
# as branch labs-9-11 based on labs-3-7. Uses your own git credentials.
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
REPO="https://github.com/jnlleux/applied-is-project-2026.git"
BRANCH="labs-9-11"
TMP="$(mktemp -d)"

echo "== Cloning labs-3-7"
git clone --quiet --branch labs-3-7 "$REPO" "$TMP/repo"
cd "$TMP/repo"
git checkout --quiet -b "$BRANCH"

echo "== Copying project files"
rsync -a \
  --exclude .git --exclude .venv --exclude data --exclude database.db --exclude '*.zip' \
  --exclude __pycache__ --exclude .pytest_cache --exclude .idea --exclude .DS_Store \
  --exclude mobile/build --exclude mobile/.dart_tool --exclude 'mobile/.flutter-plugins*' \
  --exclude mobile/android/local.properties --exclude mobile/android/.gradle \
  --exclude mobile/ios/Flutter/Generated.xcconfig --exclude mobile/ios/Flutter/flutter_export_environment.sh \
  "$SRC/" ./

git add -A
echo "== Changes:"
git status --short | head -60
echo "   (total: $(git status --short | wc -l | tr -d ' ') files)"

if [ -z "$(git config user.email || true)" ]; then
  git config user.name "jnlleux"
  git config user.email "jnlleux@users.noreply.github.com"
fi

git commit --quiet -F - <<'MSG'
Labs 9-11: AutoRent Mobile (Flutter) and customer self-service API

- mobile/: Flutter app with staff (admin/viewer, 13 screens) and customer
  (4 screens + sign-up) interfaces, search/filter/sort, CRUD, booking,
  notifications, validation, offline cache; 15 unit/widget tests
- app/routers/customer.py: client role, /auth/register, /me/rentals,
  /cars/{id}/busy; price taken from category on the server
- /clients and /rentals restricted to staff; atomic accounts file;
  CORS for local Flutter web
- tests/test_lab9_customer.py: 11 new tests (34 total)
- docs/labs/LAB_9.md: report, User Flow, architecture, 19-screen prototype
- macOS scripts: install_tools, start_backend, start_mobile

Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>
Claude-Session: https://claude.ai/code/session_01AvAVLiXbptuYeZJYZBGTSc
MSG

echo "== Pushing $BRANCH (GitHub may ask you to sign in)"
git push -u origin "$BRANCH"

URL="https://github.com/jnlleux/applied-is-project-2026/compare/labs-3-7...$BRANCH?expand=1"
echo
echo "Дайын! Pull Request ашу: $URL"
open "$URL" 2>/dev/null || true
rm -rf "$TMP"
