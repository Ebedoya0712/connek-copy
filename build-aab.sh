#!/usr/bin/env bash
#
# build-aab.sh — build a signed AAB ready for Google Play Internal Testing.
#
# After running, upload the resulting .aab to:
#   Play Console → Connek → Testing → Internal testing → Create new release
#
# Requirements:
#   - android/key.properties present (release keystore credentials)

set -euo pipefail

cd "$(dirname "$0")"

echo "▶ Building signed release AAB..."
flutter build appbundle --release

AAB_PATH="build/app/outputs/bundle/release/app-release.aab"

if [[ ! -f "$AAB_PATH" ]]; then
  echo "✖ AAB not found at $AAB_PATH"
  exit 1
fi

echo "✓ AAB ready at: $AAB_PATH"
echo ""
echo "Next steps:"
echo "  1. Open https://play.google.com/console"
echo "  2. Go to: Connek → Testing → Internal testing"
echo "  3. Create new release → upload $AAB_PATH"
echo "  4. Add testers (max 100 emails) → Save → Review release → Roll out"
