#!/usr/bin/env bash
#
# distribute.sh — build & push Android APK to Firebase App Distribution.
#
# Usage:
#   ./distribute.sh                              # default: testers group, generic notes
#   ./distribute.sh "fix: chat scroll glitch"    # custom release notes
#
# Requirements:
#   - firebase CLI logged in (firebase login)
#   - android/key.properties present
#   - Tester group "devs" created in Firebase console (App Distribution → Testers)

set -euo pipefail

cd "$(dirname "$0")"

APP_ID="1:967762250036:android:19b0221a645d5110b53d61"   # com.connek.app
GROUPS="devs"
NOTES="${1:-Internal dev build}"

echo "▶ Building release APK..."
flutter build apk --release

APK_PATH="build/app/outputs/flutter-apk/app-release.apk"
if [[ ! -f "$APK_PATH" ]]; then
  echo "✖ APK not found at $APK_PATH"
  exit 1
fi

echo "▶ Uploading to Firebase App Distribution (group: $GROUPS)..."
firebase appdistribution:distribute "$APK_PATH" \
  --app "$APP_ID" \
  --groups "$GROUPS" \
  --release-notes "$NOTES"

echo "✓ Done. Testers in '$GROUPS' will receive an email shortly."
