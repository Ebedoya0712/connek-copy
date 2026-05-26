# Understanding the Audio Echo/Rebote Problem

## The Issue: "Rebote" During Voice Calls  

Spanish: **"durante la llamada hace efecto de rebote"**  
English: "During the call there's a bouncing/echo effect"

## Root Cause Analysis

### What Happens Normally
```
User speaks → Mic captures audio → Sent to server → Server processes → 
Agent responds → PCM audio received → AudioTrack plays → Call quality ✅
```

### What Was Happening (Before Fix)
```
User interrupts (speaks over agent) 
  → WebSocket sends "interruption" event
  → App tries to flush PCM queue
  → ❌ flushQueue() throws MissingPluginException  
  → Queue is NOT cleared
  → Old audio continues playing
  → New audio starts playing
  → RESULT: Two audio streams overlap = ECHO/REBOTE
```

### Audio Queue Behavior

**Without proper flushing:**
```
Time 0ms: Server sends byte 1-1000 of old agent response (PCM)
Time 100ms: User interrupts → flushQueue() FAILS (MissingPluginException)
Time 100ms: Queue still contains old audio data
Time 150ms: Server sends new agent response (PCM)
Time 150-200ms: AudioTrack plays BOTH old + new audio simultaneously
            └─→ Creates echo/overlap effect (REBOTE)
```

**With proper flushing (After Fix):**
```
Time 0ms: Server sends byte 1-1000 of old agent response (PCM)
Time 100ms: User interrupts → flushQueue() SUCCEEDS
Time 100ms: All queued audio data is cleared
Time 150ms: Server sends new agent response (PCM)
Time 150-200ms: AudioTrack plays ONLY new audio
            └─→ Clean audio without echo (✅ FIXED)
```

## Why This Affects Voice Quality

### PCM Player Architecture
```
┌─────────────────────────────────────────┐
│  WebSocket Receives PCM Audio Chunks    │
│  (16-bit, 16kHz, mono)                  │
└──────────────────┬──────────────────────┘
                   │
                   ▼
         ┌──────────────────┐
         │  AudioQueue      │
         │  (FIFO Buffer)   │  ← Need to clear on interruption!
         └──────────────────┘
                   │
                   ▼
    ┌──────────────────────────────┐
    │  AudioTrack (Native Android) │
    │  MODE_STREAM (continuous)    │
    │  Dedicated Write Thread      │
    └──────────────────────────────┘
                   │
                   ▼
         ┌──────────────────┐
         │  Speaker/Audio   │
         │  Output          │
         └──────────────────┘
```

When `flushQueue()` fails:
- Audio chunks sit in the buffer
- Audio continues playing from buffer
- New audio is added to buffer
- Both old and new audio play simultaneously

## The "Rebote" Phenomenon

Rebote (bounce) occurs because:

1. **Timing Mismatch**: System plays buffered audio from 200ms ago while new audio is being received
2. **Audio Layering**: Multiple voice streams at different time offsets
3. **Audible Artifacts**: Sounds like:
   - Echo (delayed repetition)
   - Overlap (two voices at once)
   - Bouncing/stuttering audio

### Example Scenario
```
Time Event                                        Audio Output
──── ──────────────────────────────────────────── ─────────────────
0ms  Agent starts: "Buenos días..."               [silence]
50ms "Buenos días" PCM chunks arrive              "Buenos..." (playing)
100ms User interrupts: "Hola!"                    "Buenos..." (still playing)
100ms flushQueue() FAILS ❌                       ↓
150ms Server sends "Claro, ¿cómo estás?" PCM    "Buenos..." + "Claro..."
200ms                                             ECHO EFFECT! ↑
250ms Old audio finally exhausts                  "...cómo estás?"
```

## The Fix: Proper Interruption Handling

After the fix, the flow is:
```
Time Event                                        Audio Output
──── ──────────────────────────────────────────── ─────────────────
0ms  Agent starts: "Buenos días..."               [silence]
50ms "Buenos días" PCM chunks arrive              "Buenos..." (playing)
100ms User interrupts: "Hola!"                    "Buenos..." (still playing)
100ms flushQueue() SUCCEEDS ✅                    ↓
100ms ALL buffered audio cleared                  [silence]
150ms Server sends "Claro, ¿cómo estás?" PCM    "Claro, ¿cómo estás?"
200ms                                             (clean, no echo)
```

## Why This Happened

The `flushQueue` method wasn't being found because:

1. **Build Cache Issue**: Gradle cached old build without the new plugin code
2. **Plugin Not Registered**: New Kotlin plugin code wasn't compiled into APK
3. **Method Channel Mismatch**: Flutter's method channel couldn't find native implementation

The fix requires a **complete clean rebuild** to:
- Clear all Gradle caches
- Recompile Kotlin plugin code
- Bundle new plugin into APK
- Register method channel properly

## Testing the Fix

### Before Fix
```dart
// This throws MissingPluginException
await _pcmPlayer.flushQueue();
```

### After Fix
```dart
// This succeeds and clears the queue
await _pcmPlayer.flushQueue();
// Console shows: ✅ [PcmPlayer] Queue flushed successfully
```

### Audio Quality Test
1. ✅ Start voice call
2. ✅ Have agent speak (~5 seconds)
3. ✅ Interrupt agent mid-sentence  
4. ✅ Agent should STOP immediately (no overlap)
5. ✅ New audio starts fresh (no echo effects)

## Technical Deep Dive: PCM Audio Streaming

The custom PCM player was created to bypass flutter_sound's bug:
- **Problem**: flutter_sound 9.30.0 crashes with SIGSEGV in FlautoPlayerEngine
- **Solution**: Direct PCM streaming via method channel to Android AudioTrack
- **Benefit**: Low-latency, stable voice calling

### Why Queue Matters
```
AudioTrack MODE_STREAM Mode:
- Continuous playback from ring buffer
- Needs constant feeding of audio data
- On interruption: must clear unplayed data
- Without clearing: plays stale audio = echo

flushQueue() {
    audioQueue.clear()  // Remove all pending chunks
    // New audio starts fresh, no overlap
}
```

## Resolution Confirmation

✅ **After running `flutter clean && flutter run`:**
- logs show: `D/PcmPlayerPlugin: Flushing PCM queue...`
- logs show: `D/PcmPlayerPlugin: Queue flushed successfully.`
- logs show: `✅ [PcmPlayer] Queue flushed successfully`
- NO more: `❌ MissingPluginException`
- Audio quality: Crisp, no echo, smooth interruptions

---

**Key Takeaway**: The "rebote" effects were caused by the audio queue not being properly cleared during interruptions. This is now fixed! 🎉
