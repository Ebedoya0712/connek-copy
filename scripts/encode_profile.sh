#!/bin/bash
# Encode an iOS provisioning profile for the GitHub secret
# IOS_PROVISIONING_PROFILE_BASE64.
#
# Verifies the profile contains the expected App Group BEFORE
# encoding so you don't paste a stale .mobileprovision into the
# secret and re-burn 30 s of CI time finding out.
#
# Usage:
#   ./scripts/encode_profile.sh ~/Descargas/Connek_App_Store.mobileprovision

set -euo pipefail

PROFILE="${1:-}"
if [ -z "$PROFILE" ]; then
  echo "Usage: $0 <path/to/Connek_App_Store.mobileprovision>"
  exit 1
fi
if [ ! -f "$PROFILE" ]; then
  echo "❌ File not found: $PROFILE"
  exit 1
fi

REQUIRED_GROUP="group.com.mycompany.connek"

# `openssl smime -verify` strips the CMS signature wrapper and
# spits out the inner plist. `-noverify` skips signature trust
# (we just want to read the file, not authenticate it).
PLIST=$(openssl smime -verify -inform der -noverify -in "$PROFILE" 2>/dev/null || true)
if [ -z "$PLIST" ]; then
  echo "❌ Could not parse profile — is the path correct?"
  exit 1
fi

if ! echo "$PLIST" | grep -q "$REQUIRED_GROUP"; then
  echo "❌ Profile does NOT contain '$REQUIRED_GROUP'."
  echo
  echo "   The Connek App Store profile in this file was generated"
  echo "   BEFORE App Groups was associated to the App ID, or the"
  echo "   association was never saved."
  echo
  echo "   Fix in https://developer.apple.com/account/resources/identifiers"
  echo "     1. Click the App ID 'Connek' (com.mycompany.connek)."
  echo "     2. Find the App Groups capability — check it on."
  echo "     3. Click Configure (right side) → check 'Connek App Group'."
  echo "     4. Continue → Save (top right)."
  echo "   Then in https://developer.apple.com/account/resources/profiles"
  echo "     5. Click 'Connek App Store' → Edit → Save → Download."
  echo "   Re-run this script with the new file."
  exit 1
fi

echo "✅ Profile contains '$REQUIRED_GROUP'"
echo
echo "─── base64 (paste this into IOS_PROVISIONING_PROFILE_BASE64) ───"
base64 -w0 "$PROFILE"
echo
echo "─── end ───"
