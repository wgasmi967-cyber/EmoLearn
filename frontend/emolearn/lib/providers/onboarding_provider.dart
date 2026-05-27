import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import '../models/onboarding_model.dart';

class OnboardingProvider extends ChangeNotifier {
  OnboardingData _data = OnboardingData();
  bool _isLoading = false;
  String? _error;
  int _currentStep = 1;

  OnboardingData get data => _data;
  bool get isLoading => _isLoading;
  String? get error => _error;
  int get currentStep => _currentStep;

  // Initialize from local storage and Firebase
  Future<void> initialize() async {
    final user = FirebaseAuth.instance.currentUser;
    _isLoading = true;
    notifyListeners();

    try {
      // 1. Try to load from local cache first
      final prefs = await SharedPreferences.getInstance();
      final onboardingComplete = prefs.getBool('onboarding_complete') ?? false;
      final cached = prefs.getString('onboarding_data');

      if (cached != null) {
        _data = OnboardingData.fromJson(jsonDecode(cached));
      }

      if (onboardingComplete) {
        _data = _data.copyWith(onboardingCompleted: true);
      }

      // 2. If user is logged in, prioritize Firebase data
      if (user != null) {
        final doc = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .get();

        if (doc.exists && doc.data() != null) {
          final firestoreData = doc.data()!;
          // If Firestore says completed, but local doesn't, sync them
          if (firestoreData['onboarding_completed'] == true) {
            _data = OnboardingData.fromJson(firestoreData);
            await saveLocal(); // Sync local cache
          } else {
            // Document exists but onboarding is NOT completed
            _data = OnboardingData.fromJson(firestoreData);
          }
        } else {
          // Document does not exist or has no data, ensure we know it's not completed
          _data = _data.copyWith(onboardingCompleted: false);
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
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_data', jsonEncode(_data.toJson()));
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
  }

  // Save to Firebase
  Future<void> saveToFirebase() async {
    _isLoading = true;
    notifyListeners();

    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        throw 'User not authenticated';
      }

      _data = _data.copyWith(
        onboardingCompleted: true,
        completedAt: DateTime.now(),
      );

      await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .set(_data.toJson(), SetOptions(merge: true));

      // Also save to local storage
      await saveLocal();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('onboarding_complete', true);

      _isLoading = false;
      notifyListeners();
    } catch (e) {
      _error = e.toString();
      _isLoading = false;
      notifyListeners();
    }
  }

  // Check if onboarding is completed
  bool get isOnboardingCompleted => _data.onboardingCompleted;

  // Reset onboarding (for testing)
  void reset() {
    _data = OnboardingData();
    _currentStep = 1;
    _error = null;
    SharedPreferences.getInstance().then(
      (prefs) => prefs.remove('onboarding_complete'),
    );
    notifyListeners();
  }
}
