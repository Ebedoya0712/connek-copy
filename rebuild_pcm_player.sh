#!/bin/bash
# Quick rebuild script for PCM Player Fix
# Usage: bash rebuild_pcm_player.sh

set -e

PROJECT_DIR="/home/petter-franco/Documentos/CONNEK/connek-app"
cd "$PROJECT_DIR"

echo "🧹 [1/5] Cleaning Flutter build cache..."
flutter clean

echo "🧹 [2/5] Clearing Gradle cache..."
rm -rf android/.gradle
rm -rf android/build
rm -rf build/

echo "📦 [3/5] Getting fresh dependencies..."
flutter pub get

echo "🔨 [4/5] Rebuilding app (this may take a few minutes)..."
# Detect connected device
DEVICE=$(adb devices | grep device | grep -v devices | head -1 | awk '{print $1}')

if [ -z "$DEVICE" ]; then
    echo "❌ No Android device found. Please:"
    echo "   1. Connect an Android device or"
    echo "   2. Start an emulator first"
    exit 1
fi

echo "✅ Found device: $DEVICE"
echo "🚀 [5/5] Running app..."
flutter run -d "$DEVICE" --verbose

echo ""
echo "✅ Rebuild complete!"
echo ""
echo "📋 Verification Steps:"
echo "   1. Watch the console for debug logs from PcmPlayerPlugin"
echo "   2. Look for: 'Method called: flushQueue'"
echo "   3. Test voice call interruptions to verify no audio echo"
echo ""
echo "❌ If errors persist:"
echo "   1. Check: adb logcat | grep PcmPlayerPlugin"
echo "   2. Verify MainActivity.kt has: flutterEngine.plugins.add(PcmPlayerPlugin())"
echo "   3. Run: flutter doctor -v"
