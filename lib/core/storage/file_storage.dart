import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Lectura y escritura de archivos en filesystem: imágenes
/// descargadas, adjuntos del chat, exports temporales, archivos en
/// cola para subir.
///
/// **Web:** todas las operaciones son no-op — el navegador no expone
/// filesystem. Las features que necesiten persistir blobs en web
/// deben usar IndexedDB / blob URLs.
class FileStorage {
  FileStorage._();

  /// Path del directorio app-private. Sobrevive a updates pero el
  /// usuario no lo ve. Para imágenes que el usuario debería ver,
  /// usá `appDocuments` (Documents en iOS, /storage/emulated/...
  /// public en Android via permisos).
  static Future<Directory?> get appCache async {
    if (kIsWeb) return null;
    return getTemporaryDirectory();
  }

  /// Path del directorio Documents — visible al usuario via Files.
  static Future<Directory?> get appDocuments async {
    if (kIsWeb) return null;
    return getApplicationDocumentsDirectory();
  }

  /// Lee un archivo como bytes. Devuelve null si no existe.
  static Future<List<int>?> readBytes(String path) async {
    if (kIsWeb) return null;
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsBytes();
  }

  /// Escribe bytes. Crea directorios padres si faltan.
  static Future<void> writeBytes(String path, List<int> bytes) async {
    if (kIsWeb) return;
    final file = File(path);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes);
  }

  /// Borra un archivo si existe. No-throw.
  static Future<void> delete(String path) async {
    if (kIsWeb) return;
    try {
      await File(path).delete();
    } catch (_) {
      // ignore
    }
  }

  /// Limpia el directorio cache completo (typical en logout o cuando
  /// el OS pide liberar espacio).
  static Future<void> clearCache() async {
    final cache = await appCache;
    if (cache == null) return;
    if (await cache.exists()) {
      await for (final entity in cache.list()) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {
          // ignore individual failures
        }
      }
    }
  }
}
