import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    // Register native PCM player (ElevenLabs audio output in Luci calls)
    if let registrar = flutterViewController.registrar(forPlugin: "PcmPlayerPlugin") {
      PcmPlayerPlugin.register(with: registrar)
    }

    super.awakeFromNib()
  }
}
