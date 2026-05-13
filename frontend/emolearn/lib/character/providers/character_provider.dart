import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/character_model.dart';
import '../repositories/character_repository.dart';

class CharacterProvider extends ChangeNotifier {
  static const _cacheKey = 'character_model_cache_v1';
  final CharacterRepository _repository = CharacterRepository();

  CharacterModel _model = CharacterModel.defaultClassicPro();
  CharacterModel get model => _model;

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        _model = CharacterModel.fromJson(jsonDecode(cached) as Map<String, dynamic>);
        notifyListeners();
      } catch (_) {}
    }

    try {
      final loaded = await _repository.loadActiveCharacter();
      _model = loaded;
      await prefs.setString(_cacheKey, jsonEncode(loaded.toJson()));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> updateModel(CharacterModel newModel) async {
    _model = newModel.copyWith(lastModified: DateTime.now());
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_cacheKey, jsonEncode(_model.toJson()));
    await _repository.saveCharacter(_model);
  }

  void setEmo(String emoId) {
    final preset = _repository.findBuiltInEmo(emoId);
    if (preset != null) {
      _model = preset.model.copyWith(emoId: preset.id, lastModified: DateTime.now());
      notifyListeners();
      _repository.saveCharacter(_model);
    }
  }
}
