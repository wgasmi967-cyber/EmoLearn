import 'dart:io';

import 'package:flutter/foundation.dart';

class BackendConfig {
  const BackendConfig._();

  static bool _androidDefaultWarningShown = false;

  static String get baseUrl {
    const configuredUrl = String.fromEnvironment('BACKEND_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      if (kDebugMode && !_androidDefaultWarningShown) {
        _androidDefaultWarningShown = true;
        debugPrint(
          'BACKEND_CONFIG: using http://10.0.2.2:8000. This works on Android emulator only. '
          'For a physical phone run: flutter run --dart-define=BACKEND_URL=http://<PC_LAN_IP>:8000',
        );
      }
      return 'http://10.0.2.2:8000';
    }
    return 'http://localhost:8000';
  }
}
