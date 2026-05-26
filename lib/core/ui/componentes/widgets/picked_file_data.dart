import 'dart:typed_data';

/// Represents a file picked by the user, held in memory until upload.
class PickedFileData {
  final String name;
  final String extension;
  final Uint8List bytes;

  /// Populated after the file has been uploaded to storage.
  String? uploadedUrl;

  PickedFileData({
    required this.name,
    required this.extension,
    required this.bytes,
    this.uploadedUrl,
  });

  /// File size in bytes.
  int get sizeBytes => bytes.length;

  /// File size in megabytes.
  double get sizeMB => sizeBytes / (1024 * 1024);

  /// Whether this file has been uploaded.
  bool get isUploaded => uploadedUrl != null;

  /// Whether the extension represents an image.
  bool get isImage {
    const exts = {'jpg', 'jpeg', 'png', 'webp', 'gif', 'heic', 'bmp'};
    return exts.contains(extension.toLowerCase());
  }

  /// Whether the extension represents a video.
  bool get isVideo {
    const exts = {'mp4', 'mov', 'avi', 'mkv', 'webm'};
    return exts.contains(extension.toLowerCase());
  }

  /// Whether the extension represents a PDF.
  bool get isPdf => extension.toLowerCase() == 'pdf';

  /// MIME type guess from extension.
  String get mimeType {
    final ext = extension.toLowerCase();
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'heic' => 'image/heic',
      'bmp' => 'image/bmp',
      'mp4' => 'video/mp4',
      'mov' => 'video/quicktime',
      'avi' => 'video/x-msvideo',
      'mkv' => 'video/x-matroska',
      'webm' => 'video/webm',
      'pdf' => 'application/pdf',
      'doc' => 'application/msword',
      'docx' => 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      _ => 'application/octet-stream',
    };
  }
}
