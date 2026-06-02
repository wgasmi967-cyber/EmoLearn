import 'package:emolearn/firebase_options.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'Mobile/Pages/SplashScreen.dart';
import 'globals.dart';
import 'Mobile/Component/AppThemeProvider.dart';
import 'Mobile/Component/AppLanguageProvider.dart';
import 'providers/gamification_provider.dart';
import 'providers/home_bootstrap_provider.dart';
import 'services/fcm_token_service.dart';
import 'services/inapp_notification_handler.dart';
import 'services/connectivity_probe_service.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/app_navigation_service.dart';

// Handle notifications when app is in background or terminated
import 'providers/onboarding_provider.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await _ensureFirebaseInitialized();
  // OS handles the notification display automatically for background/terminated state
}

Future<void> _ensureFirebaseInitialized() async {
  if (Firebase.apps.isNotEmpty) {
    return;
  }

  try {
    if (kIsWeb ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.linux) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    } else {
      await Firebase.initializeApp();
    }
  } on FirebaseException catch (error) {
    if (error.code == 'duplicate-app') {
      return;
    }
    rethrow;
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await _ensureFirebaseInitialized();
  unawaited(ConnectivityProbeService.runDebugProbe());

  // Setup background message handler
  FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);

  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  StreamSubscription<User?>? _authSubscription;

  @override
  void initState() {
    super.initState();
    unawaited(InAppNotificationHandler.instance.initialize());
    _authSubscription = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted || user == null) return;
      FCMTokenService().initializeNotifications(context: context);
    });
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppThemeProvider()),
        ChangeNotifierProvider(create: (_) => AppLanguageProvider()),
        ChangeNotifierProvider(create: (_) => GamificationProvider()),
        ChangeNotifierProvider(create: (_) => HomeBootstrapProvider()),
        ChangeNotifierProvider(create: (_) => OnboardingProvider()),
      ],
      child: Consumer2<AppThemeProvider, AppLanguageProvider>(
        builder: (context, themeProvider, languageProvider, _) {
          return MaterialApp(
            navigatorKey: appNavigatorKey,
            navigatorObservers: [InAppNotificationHandler.instance],
            scaffoldMessengerKey: scaffoldMessengerKey,
            title: 'EmoLearn',
            debugShowCheckedModeBanner: false,
            theme: themeProvider.themeData,
            locale: languageProvider.locale,
            localizationsDelegates: [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLanguageProvider.supportedLanguages
                .map((l) => Locale(l.code))
                .toList(),
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}

/// Wrapper to initialize FCM and setup in-app notification listener
class NotificationInitializerWrapper extends StatelessWidget {
  final InAppNotificationHandler inAppHandler;
  final Widget child;

  const NotificationInitializerWrapper({
    super.key,
    required this.inAppHandler,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return _NotificationInitializer(inAppHandler: inAppHandler, child: child);
  }
}

class _NotificationInitializer extends StatefulWidget {
  final InAppNotificationHandler inAppHandler;
  final Widget child;

  const _NotificationInitializer({
    required this.inAppHandler,
    required this.child,
  });

  @override
  State<_NotificationInitializer> createState() =>
      _NotificationInitializerState();
}

class _NotificationInitializerState extends State<_NotificationInitializer> {
  @override
  void initState() {
    super.initState();
    _initializeNotifications();
  }

  Future<void> _initializeNotifications() async {
    // Initialize FCM token service
    await FCMTokenService().initializeNotifications(context: context);

    // Centralized FCM listeners are initialized by InAppNotificationHandler.instance.
    await widget.inAppHandler.initialize();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class PlaceholderWidget extends StatelessWidget {
  const PlaceholderWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(child: null);
  }
}
