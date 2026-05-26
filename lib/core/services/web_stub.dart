// web_stub.dart
// This is a stub for dart:html to allow compilation on mobile/io platforms.

class Window {
  LocalStorage get localStorage => LocalStorage();
}

class LocalStorage {
  operator [](String key) => null;
  operator []=(String key, String value) {}
}

final window = Window();
