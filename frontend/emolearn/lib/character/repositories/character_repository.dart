import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models/character_model.dart';
import '../models/emo_anim_config.dart';
import '../models/emo_preset.dart';
import '../utils/thumbnail_generator.dart';

class CharacterRepository {
  final FirebaseFirestore _db;
  final FirebaseAuth _auth;

  CharacterRepository({FirebaseFirestore? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseFirestore.instance,
        _auth = auth ?? FirebaseAuth.instance;

  User? get _user => _auth.currentUser;

  EmoPreset? findBuiltInEmo(String emoId) {
    for (final preset in builtInEmos) {
      if (preset.id == emoId) return preset;
    }
    return null;
  }

  Future<CharacterModel> loadActiveCharacter() async {
    final user = _user;
    if (user == null) return CharacterModel.defaultClassicPro();

    await initializeDefaultCharacter();
    final profileDoc = await _db.collection('users').doc(user.uid).collection('profile').doc('data').get();
    final activeEmoId = profileDoc.data()?['activeEmoId']?.toString() ?? 'classic_pro';
    final emoDoc = await _db.collection('users').doc(user.uid).collection('emos').doc(activeEmoId).get();
    final modelJson = emoDoc.data()?['modelJson'];
    if (modelJson is Map<String, dynamic>) {
      return CharacterModel.fromJson(modelJson);
    }

    return findBuiltInEmo(activeEmoId)?.model ?? CharacterModel.defaultClassicPro();
  }

  Future<void> saveCharacter(CharacterModel model) async {
    final user = _user;
    if (user == null) return;

    await _db.collection('users').doc(user.uid).collection('emos').doc(model.emoId).set({
      'name': model.characterName,
      'isBuiltIn': findBuiltInEmo(model.emoId) != null,
      'modelJson': model.toJson(),
      'lastUsedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await _db.collection('users').doc(user.uid).collection('profile').doc('data').set({
      'activeEmoId': model.emoId,
      'characterName': model.characterName,
    }, SetOptions(merge: true));
  }

  Future<void> switchEmo(String emoId) async {
    final user = _user;
    if (user == null) return;
    await _db.collection('users').doc(user.uid).collection('profile').doc('data').set({'activeEmoId': emoId}, SetOptions(merge: true));
  }

  Future<String> saveAsNewEmo(CharacterModel model, String name) async {
    final user = _user;
    if (user == null) return '';
    final emoId = 'custom_${DateTime.now().millisecondsSinceEpoch}';
    final custom = model.copyWith(emoId: emoId, characterName: name, isDefault: false, lastModified: DateTime.now());
    await _db.collection('users').doc(user.uid).collection('emos').doc(emoId).set({
      'name': name,
      'isBuiltIn': false,
      'modelJson': custom.toJson(),
      'createdAt': FieldValue.serverTimestamp(),
      'lastUsedAt': FieldValue.serverTimestamp(),
      'thumbnailBase64': await ThumbnailGenerator.generateThumbnail(custom),
    }, SetOptions(merge: true));
    return emoId;
  }

  Future<void> deleteEmo(String emoId) async {
    final user = _user;
    if (user == null) return;
    await _db.collection('users').doc(user.uid).collection('emos').doc(emoId).delete();
  }

  Stream<List<EmoPreset>> watchAllEmos() {
    final user = _user;
    if (user == null) return Stream.value(builtInEmos);
    return _db.collection('users').doc(user.uid).collection('emos').snapshots().map((snapshot) {
      final customs = snapshot.docs.map((doc) {
        final data = doc.data();
        final modelJson = data['modelJson'];
        final model = modelJson is Map<String, dynamic> ? CharacterModel.fromJson(modelJson) : CharacterModel.defaultClassicPro();
        return EmoPreset(
          id: doc.id,
          name: data['name']?.toString() ?? doc.id,
          description: data['description']?.toString() ?? '',
          model: model,
          animConfig: builtInEmoAnimConfigs[model.emoId] ?? const EmoAnimConfig(),
          isBuiltIn: data['isBuiltIn'] == true,
        );
      }).toList();
      return [...builtInEmos, ...customs.where((emo) => builtInEmos.every((builtIn) => builtIn.id != emo.id))];
    });
  }

  Future<String> generateThumbnail(CharacterModel model) async {
    return ThumbnailGenerator.generateThumbnail(model);
  }

  Future<void> initializeDefaultCharacter() async {
    final user = _user;
    if (user == null) return;
    final profile = _db.collection('users').doc(user.uid).collection('profile').doc('data');
    final existing = await profile.get();
    if (existing.exists) return;

    for (final emo in builtInEmos) {
      await _db.collection('users').doc(user.uid).collection('emos').doc(emo.id).set(emo.toFirestore(), SetOptions(merge: true));
    }
    await profile.set({'activeEmoId': 'classic_pro', 'characterName': 'Pingo'});
  }
}
