#!/bin/bash
# Script to regenerate dSYM for WebRTC.framework inside an xcarchive.
# Usage: sh fix_archive.sh /path/to/YourApp.xcarchive

set -euo pipefail

ARCHIVE_PATH="${1:-}"

if [ -z "$ARCHIVE_PATH" ]; then
  echo "Usage: $0 /path/to/YourApp.xcarchive"
  exit 1
fi

APP_PATH="$ARCHIVE_PATH/Products/Applications/Runner.app"
FRAMEWORKS_PATH="$APP_PATH/Frameworks"
DSYMS_PATH="$ARCHIVE_PATH/dSYMs"
WEBRTC_FRAMEWORK="$FRAMEWORKS_PATH/WebRTC.framework"

if [ ! -d "$WEBRTC_FRAMEWORK" ]; then
  echo "Error: WebRTC.framework not found at $WEBRTC_FRAMEWORK"
  echo "Checked path: $WEBRTC_FRAMEWORK"
  exit 1
fi

echo "Found WebRTC framework at: $WEBRTC_FRAMEWORK"
echo "Generating dSYM..."

# Ensure dSYMs directory exists
mkdir -p "$DSYMS_PATH"

WEBRTC_BINARY="$WEBRTC_FRAMEWORK/WebRTC"
WEBRTC_DSYM="$DSYMS_PATH/WebRTC.framework.dSYM"

if [ ! -f "$WEBRTC_BINARY" ]; then
  echo "Error: WebRTC binary not found at $WEBRTC_BINARY"
  exit 1
fi

# Generate dSYM directly from embedded framework binary.
dsymutil "$WEBRTC_BINARY" -o "$WEBRTC_DSYM"

echo "Validating UUIDs..."
BIN_UUIDS=$(dwarfdump --uuid "$WEBRTC_BINARY" | awk '{print $2}' | sort)
DSYM_UUIDS=$(dwarfdump --uuid "$WEBRTC_DSYM" | awk '{print $2}' | sort)

if [ -z "$BIN_UUIDS" ] || [ -z "$DSYM_UUIDS" ]; then
  echo "Error: Unable to read UUIDs from WebRTC binary or generated dSYM"
  exit 1
fi

if [ "$BIN_UUIDS" != "$DSYM_UUIDS" ]; then
  echo "Error: UUID mismatch between WebRTC binary and generated dSYM"
  echo "Binary UUIDs:"
  echo "$BIN_UUIDS"
  echo "dSYM UUIDs:"
  echo "$DSYM_UUIDS"
  exit 1
fi

echo "Success! WebRTC.framework.dSYM created and UUID-validated in: $DSYMS_PATH"
echo "You can now upload the archive via Xcode Organizer or Transporter."
