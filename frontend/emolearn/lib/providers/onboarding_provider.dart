import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/onboarding_model.dart';

class OnboardingProvider extends ChangeNotifier {
  static const Duration _firebaseTimeout = Duration(seconds: 15);
  static const Duration _cacheTimeout = Duration(milliseconds: 800);

  OnboardingData _data = OnboardingData();
  bool _isLoading = false;
  String? _error;
  int _currentStep = 1;
  String? _loadedUserId;

  OnboardingData get data => _data;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get currentStep => _currentStep;

  String _completeKey(String uid) => 'onboarding_complete_$uid';
  String _dataKey(String uid) => 'onboarding_data_$uid';

  bool isInitializedFor(String uid) => _loadedUserId == uid && !_isLoading;

  // Initialize from local storage and Firebase
  Future<void> initialize() async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    _isLoading = true;
    _error = null;
    _currentStep = 1;
    _data = OnboardingData();
    _loadedUserId = uid;
    notifyListeners();

    try {
      // 1. Try to load from local cache first
      final prefs = await SharedPreferences.getInstance();
      final localComplete = uid == null
          ? false
          : prefs.getBool(_completeKey(uid)) ?? false;
      final cached = uid == null ? null : prefs.getString(_dataKey(uid));

      if (cached != null) {
        _data = OnboardingData.fromJson(jsonDecode(cached));
      }

      if (localComplete) {
        _data = _data.copyWith(onboardingCompleted: true);
      }

      // 2. If user is logged in, prioritize Firebase data
      if (uid != null) {
        DocumentSnapshot<Map<String, dynamic>>? doc;
        try {
          doc = await FirebaseFirestore.instance
              .collection('users')
              .doc(uid)
              .get()
              .timeout(_firebaseTimeout);
        } on TimeoutException catch (e) {
          debugPrint('ONBOARDING: Firebase load timed out: $e');
          try {
            doc = await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get(const GetOptions(source: Source.cache))
                .timeout(_cacheTimeout);
          } catch (cacheError) {
            debugPrint('ONBOARDING: cache fallback failed: $cacheError');
          }
        } catch (e) {
          debugPrint('ONBOARDING: Firebase load failed: $e');
          try {
            doc = await FirebaseFirestore.instance
                .collection('users')
                .doc(uid)
                .get(const GetOptions(source: Source.cache))
                .timeout(_cacheTimeout);
          } catch (cacheError) {
            debugPrint('ONBOARDING: cache fallback failed: $cacheError');
          }
        }

        if (doc != null && doc.exists && doc.data() != null) {
          final firestoreData = doc.data()!;
          final completionValue = firestoreData['onboarding_completed'];
          if (completionValue == true) {
            _data = OnboardingData.fromJson(
              firestoreData,
            ).copyWith(onboardingCompleted: true);
            await _saveLocalForUser(uid);
            await prefs.setBool(_completeKey(uid), true);
          } else {
            _data = OnboardingData.fromJson(
              firestoreData,
            ).copyWith(onboardingCompleted: false);
            await prefs.setBool(_completeKey(uid), false);
          }
        } else {
          // If Firestore is unavailable, keep a completed local cache as a fallback.
          _data = _data.copyWith(onboardingCompleted: localComplete);
        }
      }

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  // Update individual fields
  void setName(String name) {
    _data = _data.copyWith(name: name);
    notifyListeners();
  }

  void setLearningEmotion(String emotion) {
    _data = _data.copyWith(learningEmotion: emotion);
    notifyListeners();
  }

  void toggleCategory(String category) {
    List<String> updated = List.from(_data.preferredCategories);
    if (updated.contains(category)) {
      updated.remove(category);
    } else {
      if (updated.length < 4) {
        updated.add(category);
      }
    }
    _data = _data.copyWith(preferredCategories: updated);
    notifyListeners();
  }

  void setLearningStyle(String style) {
    _data = _data.copyWith(learningStyle: style);
    notifyListeners();
  }

  void toggleKeyword(String keyword) {
    List<String> updated = List.from(_data.focusKeywords);
    if (updated.contains(keyword)) {
      updated.remove(keyword);
    } else {
      if (updated.length < 5) {
        updated.add(keyword);
      }
    }
    _data = _data.copyWith(focusKeywords: updated);
    notifyListeners();
  }

  void setDailyGoal(int minutes) {
    _data = _data.copyWith(dailyGoalMinutes: minutes);
    notifyListeners();
  }

  void setNotificationsEnabled(bool enabled) {
    _data = _data.copyWith(notificationsEnabled: enabled);
    notifyListeners();
  }

  void nextStep() {
    if (_currentStep < 6) {
      _currentStep++;
      notifyListeners();
    }
  }

  void previousStep() {
    if (_currentStep > 1) {
      _currentStep--;
      notifyListeners();
    }
  }

  void setStep(int step) {
    _currentStep = step;
    notifyListeners();
  }

  // Save to local storage
  Future<void> saveLocal() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;
      await _saveLocalForUser(user.uid);
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  Future<void> _saveLocalForUser(String uid) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dataKey(uid), jsonEncode(_data.toJson()));
  }

  Future<void> completeLocally() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw 'User not authenticated';
    }

    final completedData = _data.copyWith(
      onboardingCompleted: true,
      completedAt: DateTime.now(),
    );

    _data = completedData;
    await _saveLocalForUser(user.uid);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_completeKey(user.uid), true);
    notifyListeners();
  }

  // Save to Firebase
  Future<void> saveToFirebase() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw 'User not authenticated';
      }

      final completedData = _data.copyWith(
        onboardingCompleted: true,
        completedAt: _data.completedAt ?? DateTime.now(),
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(completedData.toJson(), SetOptions(merge: true))
          .timeout(_firebaseTimeout);

      _data = completedData;
      await _saveLocalForUser(user.uid);
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_completeKey(user.uid), true);

      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
      rethrow;
    }
  }

  // Check if onboarding is completed
  bool get isOnboardingCompleted => _data.onboardingCompleted;

  // Reset onboarding (for testing)
  void reset() {
    final user = FirebaseAuth.instance.currentUser;
    _data = OnboardingData();
    _currentStep = 1;
    _error = null;
    _loadedUserId = user?.uid;
    SharedPreferences.getInstance().then((prefs) {
      if (user != null) {
        prefs.remove(_completeKey(user.uid));
        prefs.remove(_dataKey(user.uid));
      }
    });
    notifyListeners();
  }
}
