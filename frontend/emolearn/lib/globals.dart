import 'package:flutter/material.dart';

final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();

// Stores a temporary error message that persists across widget rebuilds/navigation
// (e.g., during Google Sign In "No Account" check)
String? pendingAuthError;
