import 'package:emolearn/firebase_options.dart';
import 'dart:async';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'Mobile/Pages/SplashScreen.dart';
import 'Mobile/MobileLayout.dart';
import 'Web/WebLayout.dart';
import 'globals.dart';
import 'auth/AuthGate.dart';
import 'Mobile/Component/AppThemeProvider.dart';
import 'Mobile/Component/AppLanguageProvider.dart';
import 'providers/gamification_provider.dart';
import 'services/fcm_token_service.dart';
import 'services/inapp_notification_handler.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

// Handle notifications when app is in background or terminated
import 'providers/onboarding_provider.dart';
import 'Mobile/OnboardingGate.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // OS handles the notification display automatically for background/terminated state
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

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
  late InAppNotificationHandler _inAppHandler;
  StreamSubscription<User?>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _inAppHandler = InAppNotificationHandler();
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
        ChangeNotifierProvider(create: (_) => OnboardingProvider()),
      ],
      child: Consumer2<AppThemeProvider, AppLanguageProvider>(
        builder: (context, themeProvider, languageProvider, _) {
          return MaterialApp(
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
            home: const OnboardingGate(),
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

    // Setup foreground notification listener
    if (mounted) {
      widget.inAppHandler.setupForegroundNotificationListener(context: context);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class ResponsiveEntry extends StatelessWidget {
  const ResponsiveEntry({super.key});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth > 600) {
          return WebLayout();
        } else {
          return MobileLayout();
        }
      },
    );
  }
}

class PlaceholderWidget extends StatelessWidget {
  const PlaceholderWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(child: null);
  }
}
