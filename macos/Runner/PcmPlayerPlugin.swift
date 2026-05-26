import FlutterMacOS
import AVFoundation

/// Native macOS PCM player for the `connek/pcm_player` MethodChannel.
///
/// Mirrors the iOS implementation but without AVAudioSession (not available on macOS).
/// Uses AVAudioEngine + AVAudioPlayerNode to stream raw PCM16 audio from Dart.
class PcmPlayerPlugin: NSObject, FlutterPlugin {

    // MARK: - Registration

    static func register(with registrar: FlutterPluginRegistrar) {
        let channel = FlutterMethodChannel(
            name: "connek/pcm_player",
            binaryMessenger: registrar.messenger
        )
        let instance = PcmPlayerPlugin()
        registrar.addMethodCallDelegate(instance, channel: channel)
    }

    // MARK: - State

    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?
    private var audioFormat: AVAudioFormat?
    private var isOpen = false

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
            playerNode?.stop()
            playerNode?.play()
            result(nil)

        case "closeStream":
            closeStreamInternal()
            result(nil)

        case "isBluetoothConnected":
            // macOS audio routing is handled by the system — just return false
            result(false)

        default:
            result(FlutterMethodNotImplemented)
        }
    }

    // MARK: - openStream

    private func openStream(sampleRate: Int, result: @escaping FlutterResult) {
        closeStreamInternal()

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

            NSLog("✅ [PcmPlayerPlugin/macOS] AVAudioEngine started at \(sampleRate) Hz")
            result(nil)
        } catch {
            NSLog("❌ [PcmPlayerPlugin/macOS] Failed to start: \(error)")
            result(FlutterError(code: "OPEN_FAILED", message: error.localizedDescription, details: nil))
        }
    }

    @objc private func handleEngineConfigChange(_ notification: Notification) {
        guard isOpen, let eng = engine else { return }
        do {
            try eng.start()
            playerNode?.play()
            NSLog("🔄 [PcmPlayerPlugin/macOS] Engine restarted after config change")
        } catch {
            NSLog("❌ [PcmPlayerPlugin/macOS] Failed to restart engine: \(error)")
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

        let frameCount = rawData.count / 2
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
        NSLog("🔇 [PcmPlayerPlugin/macOS] Stream closed")
    }
}
