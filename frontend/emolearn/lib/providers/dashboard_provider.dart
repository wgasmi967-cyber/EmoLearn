import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/dashboard_models.dart';
import '../services/dashboard_api_service.dart';

class DashboardProvider extends ChangeNotifier {
  DashboardProvider({
    required this.userId,
    required DashboardApiService api,
    this.refreshInterval = const Duration(seconds: 30),
  }) : _api = api;

  final String userId;
  final DashboardApiService _api;
  final Duration refreshInterval;

  DashboardSnapshot? _snapshot;
  bool _isLoading = false;
  String? _error;
  DateTime? _lastUpdatedAt;
  Timer? _pollingTimer;

  DashboardSnapshot? get snapshot => _snapshot;
  bool get isLoading => _isLoading;
  String? get error => _error;
  DateTime? get lastUpdatedAt => _lastUpdatedAt;

  Future<void> initialize() async {
    await load();
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(refreshInterval, (_) {
      refresh();
    });
  }

  Future<void> load() async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      _snapshot = await _api.fetchDashboardSnapshot(userId);
      _lastUpdatedAt = DateTime.now();
    } catch (e) {
      _error = e.toString();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() async {
    try {
      final nextSnapshot = await _api.fetchDashboardSnapshot(userId);
      _snapshot = nextSnapshot;
      _lastUpdatedAt = DateTime.now();
      _error = null;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    super.dispose();
  }
}
