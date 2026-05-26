package com.mycompany.connek

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.MethodChannel.MethodCallHandler
import io.flutter.plugin.common.MethodChannel.Result
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit

/**
 * Custom PCM streaming player that bypasses flutter_sound's FlautoPlayerEngine.
 *
 * flutter_sound 9.30.0 has a native SIGSEGV bug in FlautoPlayerEngine$FeedThread:
 * AudioTrack::releaseBuffer() is called with a null Buffer*, crashing the process.
 * This plugin writes raw PCM16 directly to Android's AudioTrack in MODE_STREAM via
 * a simple queue+writer thread — no JNI obtainBuffer/releaseBuffer involved.
 */
class PcmPlayerPlugin : FlutterPlugin, MethodCallHandler {

    private lateinit var channel: MethodChannel
    private var flutterBinding: FlutterPlugin.FlutterPluginBinding? = null
    private var audioTrack: AudioTrack? = null
    private var writeExecutor: ExecutorService? = null
    private val audioQueue = LinkedBlockingQueue<ByteArray>()

    @Volatile
    private var running = false

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        flutterBinding = binding
        channel = MethodChannel(binding.binaryMessenger, "connek/pcm_player")
        channel.setMethodCallHandler(this)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel.setMethodCallHandler(null)
        stopInternal()
        flutterBinding = null
    }

    override fun onMethodCall(call: MethodCall, result: Result) {
        try {
            android.util.Log.d("PcmPlayerPlugin", "Method called: ${call.method}")
            when (call.method) {
                "openStream" -> {
                    val sampleRate = call.argument<Int>("sampleRate") ?: 16000
                    openStream(sampleRate, result)
                }
                "feedPcm" -> {
                    val data = call.arguments as? ByteArray
                    if (data != null && data.isNotEmpty()) {
                        audioQueue.offer(data)
                        result.success(null)
                    } else {
                        android.util.Log.w("PcmPlayerPlugin", "feedPcm: data is null or empty")
                        result.success(null)
                    }
                }
                "isBluetoothConnected" -> {
                    val am = flutterBinding?.applicationContext?.getSystemService(android.content.Context.AUDIO_SERVICE) as? AudioManager
                    val connected = am?.isBluetoothA2dpOn == true || am?.isBluetoothScoOn == true
                    result.success(connected)
                }
                "flushQueue" -> {
                    android.util.Log.d("PcmPlayerPlugin", "Flushing PCM queue. Queue size before: ${audioQueue.size}")
                    audioQueue.clear()
                    android.util.Log.d("PcmPlayerPlugin", "Queue flushed successfully.")
                    result.success(null)
                }
                "closeStream" -> {
                    stopInternal()
                    result.success(null)
                }
                else -> {
                    android.util.Log.w("PcmPlayerPlugin", "Unimplemented method: ${call.method}")
                    result.notImplemented()
                }
            }
        } catch (e: Exception) {
            android.util.Log.e("PcmPlayerPlugin", "Error handling method ${call.method}: ${e.message}", e)
            result.error("METHOD_ERROR", "Exception in ${call.method}: ${e.message}", null)
        }
    }

    private fun openStream(sampleRate: Int, result: Result) {
        stopInternal()

        val channelConfig = AudioFormat.CHANNEL_OUT_MONO
        val encoding = AudioFormat.ENCODING_PCM_16BIT
        val minBufSize = AudioTrack.getMinBufferSize(sampleRate, channelConfig, encoding)
        val bufSize = maxOf(minBufSize * 8, 16384)

        val track: AudioTrack = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP) {
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(sampleRate)
                        .setEncoding(encoding)
                        .setChannelMask(channelConfig)
                        .build()
                )
                .setBufferSizeInBytes(bufSize)
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        } else {
            @Suppress("DEPRECATION")
            AudioTrack(
                AudioManager.STREAM_VOICE_CALL,
                sampleRate,
                channelConfig,
                encoding,
                bufSize,
                AudioTrack.MODE_STREAM
            )
        }

        if (track.state != AudioTrack.STATE_INITIALIZED) {
            track.release()
            result.error("INIT_FAILED", "AudioTrack failed to initialize", null)
            return
        }

        // Set audio mode to communication for better routing
        flutterBinding?.applicationContext?.let { context ->
            val am = context.getSystemService(android.content.Context.AUDIO_SERVICE) as? AudioManager
            am?.mode = AudioManager.MODE_IN_COMMUNICATION
            setupBluetoothRouting(am)
        }

        audioTrack = track
        running = true
        audioQueue.clear()

        // Dedicated writer thread: drains the queue and writes to AudioTrack.
        writeExecutor = Executors.newSingleThreadExecutor { r ->
            Thread(r, "PcmPlayer-WriteThread").also { it.priority = Thread.MAX_PRIORITY }
        }
        writeExecutor!!.submit {
            try {
                track.play()
                var totalBytes = 0L
                while (running) {
                    val chunk = audioQueue.poll(100L, TimeUnit.MILLISECONDS) ?: continue
                    if (running) {
                        val written = track.write(chunk, 0, chunk.size)
                        if (written > 0) {
                            totalBytes += written
                            // Log every ~50KB to avoid spam
                            if (totalBytes % 51200 < chunk.size.toLong()) {
                                android.util.Log.d("PcmPlayerPlugin", "Written $totalBytes bytes to AudioTrack")
                            }
                        }
                    }
                }
            } catch (_: InterruptedException) {
                // normal shutdown
            } catch (e: Exception) {
                android.util.Log.w("PcmPlayerPlugin", "Write thread error: $e")
            }
        }

        result.success(null)
    }

    private fun setupBluetoothRouting(am: AudioManager?) {
        if (am == null) return
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) { // API 31+
                val devices = am.availableCommunicationDevices
                val bluetoothDevice = devices.firstOrNull { 
                    it.type == android.media.AudioDeviceInfo.TYPE_BLUETOOTH_SCO || 
                    it.type == android.media.AudioDeviceInfo.TYPE_BLUETOOTH_A2DP 
                }
                if (bluetoothDevice != null) {
                    am.setCommunicationDevice(bluetoothDevice)
                    android.util.Log.d("PcmPlayerPlugin", "Bluetooth device set for communication: ${bluetoothDevice.productName}")
                }
            } else {
                @Suppress("DEPRECATION")
                if (am.isBluetoothScoAvailableOffCall) {
                    am.startBluetoothSco()
                    am.isBluetoothScoOn = true
                    android.util.Log.d("PcmPlayerPlugin", "Bluetooth SCO started (Legacy)")
                }
            }
        } catch (e: Exception) {
            android.util.Log.w("PcmPlayerPlugin", "Error setting up Bluetooth routing: $e")
        }
    }

    private fun stopInternal() {
        running = false
        audioQueue.clear()
        writeExecutor?.shutdownNow()
        writeExecutor = null
        try {
            audioTrack?.pause()
            audioTrack?.flush()
            audioTrack?.stop()
            audioTrack?.release()
        } catch (_: Exception) {
            // ignore — track may already be released
        }
        audioTrack = null

        // Reset audio mode and Bluetooth
        flutterBinding?.applicationContext?.let { context ->
            val am = context.getSystemService(android.content.Context.AUDIO_SERVICE) as? AudioManager
            am?.let { manager ->
                manager.mode = AudioManager.MODE_NORMAL
                try {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        manager.clearCommunicationDevice()
                    } else {
                        @Suppress("DEPRECATION")
                        if (manager.isBluetoothScoOn) {
                            manager.stopBluetoothSco()
                            manager.isBluetoothScoOn = false
                        }
                    }
                } catch (_: Exception) {}
            }
        }
    }
}
