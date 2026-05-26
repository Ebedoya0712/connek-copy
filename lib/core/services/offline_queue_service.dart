import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class QueuedRequest {
  final String method;
  final String endpoint;
  final Map<String, dynamic>? body;
  final Map<String, String>? extraHeaders;
  final DateTime timestamp;

  QueuedRequest({
    required this.method,
    required this.endpoint,
    this.body,
    this.extraHeaders,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
    'method': method,
    'endpoint': endpoint,
    'body': body,
    if (extraHeaders != null) 'extraHeaders': extraHeaders,
    'timestamp': timestamp.toIso8601String(),
  };

  factory QueuedRequest.fromJson(Map<String, dynamic> json) => QueuedRequest(
    method: json['method'],
    endpoint: json['endpoint'],
    body: json['body'],
    extraHeaders: (json['extraHeaders'] as Map?)?.map(
      (k, v) => MapEntry(k.toString(), v.toString()),
    ),
    timestamp: DateTime.parse(json['timestamp']),
  );
}

final offlineQueueServiceProvider = Provider<OfflineQueueService>((ref) {
  return OfflineQueueService();
});

class OfflineQueueService {
  static const String _storageKey = 'offline_request_queue';

  Future<void> queueRequest(
    String method,
    String endpoint,
    Map<String, dynamic>? body, {
    Map<String, String>? extraHeaders,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final queueJson = prefs.getStringList(_storageKey) ?? [];

    final request = QueuedRequest(
      method: method,
      endpoint: endpoint,
      body: body,
      extraHeaders: extraHeaders,
      timestamp: DateTime.now(),
    );

    queueJson.add(json.encode(request.toJson()));
    await prefs.setStringList(_storageKey, queueJson);
    debugPrint('📦 Request queued for offline sync: $method $endpoint');
  }

  Future<List<QueuedRequest>> getQueue() async {
    final prefs = await SharedPreferences.getInstance();
    final queueJson = prefs.getStringList(_storageKey) ?? [];
    return queueJson
        .map((e) => QueuedRequest.fromJson(json.decode(e)))
        .toList();
  }

  Future<void> clearQueue() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_storageKey);
  }

  Future<void> removeFromQueue(QueuedRequest request) async {
    final prefs = await SharedPreferences.getInstance();
    final queueJson = prefs.getStringList(_storageKey) ?? [];

    final requestJson = json.encode(request.toJson());
    queueJson.removeWhere((e) => e == requestJson);

    await prefs.setStringList(_storageKey, queueJson);
  }
}
