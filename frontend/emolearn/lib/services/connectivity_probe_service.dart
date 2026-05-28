import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'backend_config.dart';

class ConnectivityProbeService {
  ConnectivityProbeService._();

  static const Duration _probeTimeout = Duration(seconds: 15);
  static const Duration _backendTimeout = Duration(seconds: 8);

  static Future<void> runDebugProbe() async {
    if (!kDebugMode) return;

    await Future.wait([
      _probeFirestoreCache(),
      _probeFirestoreServer(),
      _probeFirestoreStream(),
      _probeBackendHealth(),
    ]);
  }

  static Future<void> _probeFirestoreCache() async {
    await _measure('FIREBASE_PROBE cache', () async {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .limit(1)
          .get(const GetOptions(source: Source.cache))
          .timeout(_probeTimeout);
      return 'docs=${snapshot.docs.length}';
    });
  }

  static Future<void> _probeFirestoreServer() async {
    await _measure('FIREBASE_PROBE server', () async {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .limit(1)
          .get(const GetOptions(source: Source.server))
          .timeout(_probeTimeout);
      return 'docs=${snapshot.docs.length}';
    });
  }

  static Future<void> _probeFirestoreStream() async {
    await _measure('FIREBASE_PROBE stream', () async {
      final snapshot = await FirebaseFirestore.instance
          .collection('courses')
          .limit(1)
          .snapshots()
          .first
          .timeout(_probeTimeout);
      return 'docs=${snapshot.docs.length}';
    });
  }

  static Future<void> _probeBackendHealth() async {
    await _measure('BACKEND_PROBE /health', () async {
      final uri = Uri.parse('${BackendConfig.baseUrl}/health');
      final response = await http
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(_backendTimeout);
      var detail = response.body;
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          detail = decoded['status']?.toString() ?? response.body;
        }
      } catch (_) {}
      return 'status=${response.statusCode} detail=$detail url=$uri';
    });
  }

  static Future<void> _measure(
    String label,
    Future<String> Function() task,
  ) async {
    final watch = Stopwatch()..start();
    try {
      final result = await task();
      debugPrint('$label ok ${watch.elapsedMilliseconds}ms $result');
    } catch (e, st) {
      debugPrint('$label failed ${watch.elapsedMilliseconds}ms $e');
      debugPrint('$label stack $st');
    }
  }
}
