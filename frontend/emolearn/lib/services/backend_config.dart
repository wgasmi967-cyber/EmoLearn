import 'dart:io';

import 'package:flutter/foundation.dart';

class BackendConfig {
  const BackendConfig._();

  static String get baseUrl {
    const configuredUrl = String.fromEnvironment('BACKEND_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      //return 'http://10.208.194.116:8000';
      //return 'http://192.168.1.118:8000';
      return 'http://10.156.124.116:8000';
    }
    return 'http://192.168.1.116:8000';
  }
}
