/// Native stub — never invoked on non-web platforms.
class WebAudioMeterImpl {
  Future<bool> start({required void Function(double level) onLevel}) async =>
      false;
  Future<void> stop() async {}
}
