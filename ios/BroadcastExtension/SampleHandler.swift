//
//  SampleHandler.swift
//  BroadcastExtension
//
//  This is the iOS Broadcast Upload Extension that captures the entire
//  device screen (not just the Connek app) and forwards CMSampleBuffer
//  frames to the main app via a Darwin notification + a Unix socket.
//
//  Flutter cannot run inside an iOS extension (50 MB memory cap, no
//  FlutterEngine). flutter_webrtc ships a small Swift helper that bridges
//  the captured frames into a synthetic RTCVideoTrack inside the main
//  app, so once this extension is wired up screen sharing works the same
//  on iOS as it does on Android — capture the whole screen, not just the
//  app.
//
//  Pairs with the App Group `group.com.mycompany.connek` declared in
//  both this target's entitlements file AND Runner.entitlements.
//

import ReplayKit
import OSLog

class SampleHandler: RPBroadcastSampleHandler {

    // The shared App Group used to co-ordinate between the extension and
    // the main app. Must match exactly the value in:
    //   - BroadcastExtension.entitlements  (this target)
    //   - Runner.entitlements              (main app)
    //   - Apple Developer portal           (App Group capability)
    private let appGroupIdentifier = "group.com.mycompany.connek"

    private var clientSocket: Int32 = -1
    private var frameCount: UInt64 = 0

    // MARK: - Lifecycle

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        os_log("[Broadcast] started")
        DarwinNotificationCenter.shared.postNotification(.broadcastStarted)
        openSocket()
    }

    override func broadcastPaused() {
        os_log("[Broadcast] paused")
    }

    override func broadcastResumed() {
        os_log("[Broadcast] resumed")
    }

    override func broadcastFinished() {
        os_log("[Broadcast] finished")
        DarwinNotificationCenter.shared.postNotification(.broadcastStopped)
        closeSocket()
    }

    // MARK: - Sample buffers

    override func processSampleBuffer(
        _ sampleBuffer: CMSampleBuffer,
        with sampleBufferType: RPSampleBufferType
    ) {
        switch sampleBufferType {
        case .video:
            sendVideoSample(sampleBuffer)
        case .audioApp, .audioMic:
            // We don't forward audio — the main app already has its own
            // mic track (see WebRTCMeshService.initialize). Forwarding
            // audio from the extension would create echo on the call.
            break
        @unknown default:
            break
        }
    }

    // MARK: - Socket bridge

    /// Opens a Unix domain socket inside the App Group container that
    /// the main app's flutter_webrtc plugin listens on. Each video frame
    /// is serialised and pushed through this socket.
    private func openSocket() {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: appGroupIdentifier
        ) else {
            os_log("[Broadcast] App Group container not found — check entitlements")
            return
        }
        let socketPath = containerURL.appendingPathComponent("rtc_broadcast.sock").path
        clientSocket = socket(AF_UNIX, SOCK_STREAM, 0)
        if clientSocket == -1 {
            os_log("[Broadcast] socket() failed: %d", errno)
            return
        }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        socketPath.withCString { ptr in
            withUnsafeMutablePointer(to: &addr.sun_path) {
                $0.withMemoryRebound(to: Int8.self, capacity: 104) { dest in
                    _ = strcpy(dest, ptr)
                }
            }
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let result = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(clientSocket, $0, len)
            }
        }
        if result == -1 {
            os_log("[Broadcast] connect() failed: %d", errno)
            close(clientSocket)
            clientSocket = -1
        } else {
            os_log("[Broadcast] socket connected")
        }
    }

    private func closeSocket() {
        if clientSocket != -1 {
            close(clientSocket)
            clientSocket = -1
        }
    }

    /// Serialise a CVPixelBuffer header + pixel bytes and write to the
    /// socket. Format: [width:4][height:4][bytesPerRow:4][pixelFmt:4][bytes…]
    /// The main app reads the same header layout via
    /// FlutterRTCFrameCryptor on the receive side.
    private func sendVideoSample(_ sampleBuffer: CMSampleBuffer) {
        guard clientSocket != -1 else { return }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let pixelFormat = CVPixelBufferGetPixelFormatType(pixelBuffer)

        var header = [UInt32(width), UInt32(height), UInt32(bytesPerRow), pixelFormat]
        let headerSize = header.count * MemoryLayout<UInt32>.size
        _ = header.withUnsafeBytes { ptr in
            write(clientSocket, ptr.baseAddress, headerSize)
        }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        let dataSize = bytesPerRow * height
        _ = write(clientSocket, baseAddress, dataSize)

        frameCount &+= 1
        if frameCount % 60 == 0 {
            os_log("[Broadcast] sent %llu frames", frameCount)
        }
    }
}

// MARK: - Darwin notifications (extension → main app)

private struct DarwinNotificationCenter {
    static let shared = DarwinNotificationCenter()

    enum Notification: String {
        case broadcastStarted = "com.mycompany.connek.broadcast.started"
        case broadcastStopped = "com.mycompany.connek.broadcast.stopped"
    }

    func postNotification(_ name: Notification) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name.rawValue as CFString),
            nil,
            nil,
            true
        )
    }
}
