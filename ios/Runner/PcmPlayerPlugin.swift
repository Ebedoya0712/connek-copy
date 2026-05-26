import Flutter
import UIKit
import AVFoundation

/// Native iOS PCM player for the `connek/pcm_player` MethodChannel.
///
/// Uses AVAudioEngine + AVAudioPlayerNode to stream raw PCM16 audio received
/// from Dart, mirroring the Android AudioTrack implementation.
/// Configured with .playAndRecord so it coexists with flutter_sound's recorder.
class PcmPlayerPlugin: NSObject, FlutterPlugin {

    // MARK: - Registration

    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "connek/pcm_player",
            binaryMessenger: registrar.messenger()
        )
        let instance = PcmPlayerPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
    }

    // MARK: - State

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var audioFormat: AVAudioFormat?
    private var isOpen = false
    private var savedSampleRate: Int = 16000

    // MARK: - FlutterPlugin

    func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "openStream":
            let args = call.arguments as? [String: Any]
            let sampleRate = args?["sampleRate"] as? Int ?? 16000
            openStream(sampleRate: sampleRate, result: result)

        case "feedPcm":
            feedPcm(call.arguments, result: result)

        case "flushQueue":
            // Stop + restart player node to discard buffered audio immediately.
            playerNode?.stop()
            playerNode?.play()
            result(nil)

        case "closeStream":
            closeStreamInternal()
            result(nil)

        case "isBluetoothConnected":
            let outputs = AVAudioSession.sharedInstance().currentRoute.outputs
            let bt = outputs.contains {
                $0.portType == .bluetoothA2DP ||
                $0.portType == .bluetoothHFP ||
                $0.portType == .bluetoothLE
            }
            result(bt)

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - openStream

    private func openStream(sampleRate: Int, result: @escaping FlutterResult) {
        closeStreamInternal()
        savedSampleRate = sampleRate

        // ── AVAudioSession setup (iOS / iPadOS) ──────────────────────────
        // On macOS (running iOS app on Apple Silicon) the session APIs exist
        // but may fail — we treat failures as non-fatal so AVAudioEngine can
        // still start and route audio through the system output.
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(
                .playAndRecord,
                mode: .voiceChat,
                options: [.defaultToSpeaker, .allowBluetooth, .allowBluetoothA2DP]
            )
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            NSLog("✅ [PcmPlayerPlugin] AVAudioSession configured (.playAndRecord)")
        } catch {
            // Happens on macOS / simulator — AVAudioEngine still works without it.
            NSLog("⚠️ [PcmPlayerPlugin] AVAudioSession setup skipped: \(error.localizedDescription)")
        }

        // ── AVAudioEngine + PlayerNode ────────────────────────────────────
        do {
            guard let fmt = AVAudioFormat(
                commonFormat: .pcmFormatInt16,
                sampleRate: Double(sampleRate),
                channels: 1,
                interleaved: true
            ) else {
                result(FlutterError(code: "FORMAT_FAILED", message: "Could not create AVAudioFormat", details: nil))
                return
            }
            audioFormat = fmt

            let eng = AVAudioEngine()
            let node = AVAudioPlayerNode()
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: fmt)

            // Restart engine automatically if the audio session is reconfigured
            // (e.g. flutter_sound opening its recorder changes the session).
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(handleEngineConfigChange(_:)),
                name: .AVAudioEngineConfigurationChange,
                object: eng
            )

            try eng.start()
            node.play()

            engine = eng
            playerNode = node
            isOpen = true

            NSLog("✅ [PcmPlayerPlugin] AVAudioEngine started at \(sampleRate) Hz")
            result(nil)
        } catch {
            NSLog("❌ [PcmPlayerPlugin] AVAudioEngine failed to start: \(error)")
            result(FlutterError(code: "OPEN_FAILED", message: error.localizedDescription, details: nil))
        }
    }

    @objc private func handleEngineConfigChange(_ notification: Notification) {
        guard isOpen, let eng = engine else { return }
        do {
            try eng.start()
            playerNode?.play()
            NSLog("🔄 [PcmPlayerPlugin] Engine restarted after config change")
        } catch {
            NSLog("❌ [PcmPlayerPlugin] Failed to restart engine after config change: \(error)")
        }
    }

    // MARK: - feedPcm

    private func feedPcm(_ arguments: Any?, result: @escaping FlutterResult) {
        guard isOpen, let node = playerNode, let fmt = audioFormat else {
            result(nil)
            return
        }

        let rawData: Data
        if let typed = arguments as? FlutterStandardTypedData {
            rawData = typed.data
        } else {
            result(nil)
            return
        }

        let frameCount = rawData.count / 2   // PCM16 → 2 bytes per frame
        guard frameCount > 0 else {
            result(nil)
            return
        }

        guard let buffer = AVAudioPCMBuffer(
            pcmFormat: fmt,
            frameCapacity: AVAudioFrameCount(frameCount)
        ) else {
            result(nil)
            return
        }
        buffer.frameLength = AVAudioFrameCount(frameCount)

        rawData.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) in
            guard
                let src = ptr.bindMemory(to: Int16.self).baseAddress,
                let dst = buffer.int16ChannelData?[0]
            else { return }
            dst.update(from: src, count: frameCount)
        }

        node.scheduleBuffer(buffer, completionHandler: nil)
        result(nil)
    }

    // MARK: - closeStreamInternal

    private func closeStreamInternal() {
        if let eng = engine {
            NotificationCenter.default.removeObserver(self, name: .AVAudioEngineConfigurationChange, object: eng)
        }
        playerNode?.stop()
        engine?.stop()
        playerNode = nil
        engine = nil
        audioFormat = nil
        isOpen = false
        NSLog("🔇 [PcmPlayerPlugin] Stream closed")
    }
}
