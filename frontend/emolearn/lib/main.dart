import 'package:emolearn/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'Mobile/MobileLayout.dart';
import 'Web/WebLayout.dart';
import 'globals.dart';
import 'auth/AuthGate.dart';
import 'Mobile/Component/AppThemeProvider.dart';

import 'Mobile/Component/AppLanguageProvider.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppThemeProvider()),
        ChangeNotifierProvider(create: (_) => AppLanguageProvider()),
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
            home: const AuthGate(),
          );
        },
      ),
    );
  }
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

class name extends StatelessWidget {
  const name({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(child: null);
  }
}
