import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';

class CameraPermissionManager {
  CameraPermissionManager._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  static String _askedKey(String userId) => 'camera_permission_asked_$userId';

  static Future<void> ensureAskedForUser(String userId) async {
    final trimmed = userId.trim();
    if (trimmed.isEmpty) return;

    final key = _askedKey(trimmed);
    final asked = await _storage.read(key: key);
    if (asked == 'true') {
      return;
    }

    try {
      await Permission.camera.request();
    } catch (_) {
      // Never block login on permission request errors.
    } finally {
      await _storage.write(key: key, value: 'true');
    }
  }
}
