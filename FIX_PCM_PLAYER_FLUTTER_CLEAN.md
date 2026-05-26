# Fix: MissingPluginException for flushQueue Method

## Problem Summary
The app is throwing `MissingPluginException(No implementation found for method flushQueue on channel connek/pcm_player)` when trying to flush the PCM audio buffer during WebSocket interruption events.

**Error Log Evidence:**
```
I/flutter (25926): ⚠️ [LuciTestCallPage WS] Interruption — flushing PCM queue.
I/flutter (25926): ❌ [LuciTestCallPage WS] WS parse error: MissingPluginException(No implementation found for method flushQueue on channel connek/pcm_player)
```

## Root Causes

1. **Stale Build Cache**: The most likely cause. The Android plugin (PcmPlayerPlugin) was recently added/modified, but the Kotlin/Gradle cache hasn't been properly rebuilt.
2. **Plugin Not Compiled**: The native plugin code exists but hasn't been compiled into the APK.
3. **Build Artifact Mismatch**: The running app doesn't have the latest compiled plugin code.

## Solution Steps

### Step 1: Clean Everything
```bash
cd /home/petter-franco/Documentos/CONNEK/connek-app

# Clean Flutter build cache
flutter clean

# Clean Gradle cache (Android)
rm -rf android/.gradle
rm -rf android/build

# Clean Dart/Pub cache
flutter pub get
```

### Step 2: Rebuild the App
```bash
# For development on connected Android device
flutter run -d <device_id>

# OR for building APK
flutter build apk --release

# OR for running on emulator
flutter emulator --launch <emulator_id>  # if needed
flutter run
```

### Step 3: Verify the Fix
After rebuilding, you should see these debug messages in the logs:
```
D/PcmPlayerPlugin: Method called: openStream
D/PcmPlayerPlugin: Method called: feedPcm
D/PcmPlayerPlugin: Method called: flushQueue
D/PcmPlayerPlugin: Flushing PCM queue. Queue size before: N
D/PcmPlayerPlugin: Queue flushed successfully.
✅ [PcmPlayer] Queue flushed successfully
```

Instead of:
```
❌ [LuciTestCallPage WS] WS parse error: MissingPluginException...
```

## What Was Changed

### 1. **Enhanced Android Plugin** (`PcmPlayerPlugin.kt`)
- Added detailed debug logging for all method calls
- Added try-catch wrapper around method handler
- Added specific log messages for flushQueue operations
- Improved error reporting

### 2. **Enhanced Dart PCM Player** (`pcm_player.dart`)
- Added specific error handling for `MissingPluginException`
- Added helpful error messages about rebuilding
- Added debug logs for all method calls
- Better exception context

### 3. **Improved WebSocket Handler** (`luci_test_call_page.dart`)
- Wrapped flushQueue call in try-catch
- Provides specific rebuild instructions if flush fails
- Safer error handling during interruption events

## Audio Issues: Understanding "Rebote" (Echo/Bounce)

The error you experienced was preventing proper audio queue clearing during interruptions. This can cause:

1. **Audio Overlap**: New audio starts before old audio finishes
2. **Echo Effect**: Previously queued audio plays while new audio is being played
3. **Rebote (Bounce)**: Audio fragments repeating due to improper flushing

The fix ensures that when an interruption occurs:
- The PCM queue is properly cleared ✅
- New audio starts fresh ✅  
- No stale audio from previous messages plays ✅

## If Problem Persists

### Verify Plugin Registration
Check that `MainActivity.kt` includes:
```kotlin
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        flutterEngine.plugins.add(PcmPlayerPlugin())  // ← This line MUST be present
    }
}
```

### Check Android Compilation
```bash
# View Android Gradle output
cd android
./gradlew clean build --info
```

### Force Rebuild Without Cache
```bash
flutter clean
flutter pub get
rm -rf build/
flutter run --no-fast-start --verbose
```

### Check Device Logs
```bash
adb logcat | grep "PcmPlayerPlugin"
# Should show the plugin debug messages
```

## Platform-Specific Notes

### Android ✅
The PcmPlayerPlugin is fully implemented and should work after rebuild.

### iOS ⚠️
Currently, the `connek/pcm_player` channel is **not implemented** for iOS. The app uses flutter_sound on iOS. If you need to support iOS with the custom PCM player, you'll need to implement the iOS side using Swift.

## Additional Context

**What the PCM Player Does:**
- Manages raw PCM16 audio streaming to Android's AudioTrack
- Bypasses flutter_sound to avoid a native crash (SIGSEGV in FlautoPlayerEngine)
- Provides low-latency audio playback for conversational voice calls

**Why This Matters:**
Without proper queue flushing, interruptions during voice calls cause overlapping audio, creating the "rebote" (bounce/echo) effect you experienced.

## Next Steps

1. Run `flutter clean`
2. Run `flutter pub get`  
3. Rebuild and test
4. Watch the debug console for validation messages
5. Test interruptions in voice calls to verify echo is fixed

---

**Generated**: March 16, 2026  
**Related Issue**: PCM audio player MissingPluginException on interruption events
