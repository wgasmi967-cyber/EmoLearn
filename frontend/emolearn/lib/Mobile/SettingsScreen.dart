import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'Component/AppThemeProvider.dart';
import 'Settings/Profile.dart';
import 'dart:convert';
import 'Settings/Dashboard.dart';
import 'Settings/Screens/learning_pulse_home.dart';
import '../services/fcm_token_service.dart';
import 'Component/AppLanguageProvider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const String _supportEmail = 'support@emolearn.app';

  Future<void> _launchMail(
    BuildContext context, {
    required String subject,
    required String body,
  }) async {
    final uri = Uri.parse(
      'mailto:$_supportEmail?subject=${Uri.encodeComponent(subject)}&body=${Uri.encodeComponent(body)}',
    );

    if (!await launchUrl(uri)) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open mail app.')),
        );
      }
    }
  }

  void _showHelpSheet(
    BuildContext context,
    AppLanguageProvider languageProvider,
  ) {
    final theme = Provider.of<AppThemeProvider>(
      context,
      listen: false,
    ).currentTheme;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) {
        return Container(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 48,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [
                        theme.primaryColor.withValues(alpha: 0.14),
                        theme.primaryColor.withValues(alpha: 0.05),
                      ],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: theme.primaryColor.withValues(alpha: 0.14),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: theme.primaryColor,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.support_agent_rounded,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  languageProvider.translate('help'),
                                  style: const TextStyle(
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Need help, found a bug, or want to suggest a feature? We are here.',
                                  style: TextStyle(
                                    color: Colors.black.withValues(alpha: 0.65),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _HelpActionTile(
                  icon: Icons.email_outlined,
                  title: 'Email support',
                  subtitle: 'Open your mail app with a ready-to-send message.',
                  accentColor: theme.primaryColor,
                  onTap: () => _launchMail(
                    context,
                    subject: 'EmoLearn support request',
                    body: 'Hi EmoLearn team,\n\nI need help with:\n\n- ',
                  ),
                ),
                const SizedBox(height: 12),
                _HelpActionTile(
                  icon: Icons.bug_report_outlined,
                  title: 'Report a bug',
                  subtitle:
                      'Send a short report with what happened and what you expected.',
                  accentColor: Colors.deepOrange,
                  onTap: () => _launchMail(
                    context,
                    subject: 'EmoLearn bug report',
                    body:
                        'Hi EmoLearn team,\n\nBug report:\n- What I was doing:\n- What happened:\n- Expected behavior:\n- Device / platform:\n\nThanks!',
                  ),
                ),
                const SizedBox(height: 12),
                _HelpActionTile(
                  icon: Icons.lightbulb_outline,
                  title: 'Request a feature',
                  subtitle: 'Share an idea that could make the app better.',
                  accentColor: Colors.teal,
                  onTap: () => _launchMail(
                    context,
                    subject: 'EmoLearn feature idea',
                    body: 'Hi EmoLearn team,\n\nI have a feature idea:\n\n- ',
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'Quick help',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: theme.primaryColor,
                  ),
                ),
                const SizedBox(height: 10),
                _HelpTipTile(
                  icon: Icons.search,
                  text:
                      'Use the search page for fast course lookup across all courses.',
                ),
                _HelpTipTile(
                  icon: Icons.chat_bubble_outline,
                  text:
                      'If chat feels stuck, start a new session from the chat menu.',
                ),
                _HelpTipTile(
                  icon: Icons.language,
                  text:
                      'You can switch language and theme from Settings anytime.',
                ),
                const SizedBox(height: 14),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAvatarPreview(BuildContext context, double profileSize) {
    // ... (Keep existing implementation)
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser?.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data!.exists) {
          final data = snapshot.data!.data() as Map<String, dynamic>;
          final avatarType = data['avatarType'];
          final avatarValue = data['avatarValue'];

          if (avatarType == 'custom' && avatarValue != null) {
            final imageProvider = avatarValue.startsWith('data:image')
                ? MemoryImage(base64Decode(avatarValue.split(',')[1]))
                : NetworkImage(avatarValue) as ImageProvider;
            return CircleAvatar(
              radius: profileSize / 2,
              backgroundImage: imageProvider,
              backgroundColor: Colors.grey.withOpacity(0.5),
              onBackgroundImageError: (_, _) {},
            );
          } else if (avatarType == 'preset' && avatarValue != null) {
            final extension = avatarValue == 'boy4' ? 'jpg' : 'avif';
            final assetPath = 'assets/images/$avatarValue.$extension';
            return CircleAvatar(
              radius: profileSize / 2,
              backgroundImage: AssetImage(assetPath),
              backgroundColor: Colors.grey.withOpacity(0.5),
            );
          }
        }

        return Container(
          width: profileSize,
          height: profileSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.grey.withOpacity(0.5),
          ),
          child: Icon(
            Icons.person,
            size: profileSize * 0.5,
            color: Colors.white,
          ),
        );
      },
    );
  }

  void _showThemePicker(
    BuildContext context,
    AppLanguageProvider languageProvider,
  ) {
    final themeProvider = Provider.of<AppThemeProvider>(context, listen: false);

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final currentName = themeProvider.currentThemeName;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    languageProvider.translate('choose_theme'),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ...AppThemeProvider.themes.entries.map((entry) {
                    final theme = entry.value;
                    final isSelected = entry.key == currentName;
                    return ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      leading: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.primary,
                          border: Border.all(
                            color: isSelected
                                ? theme.primary
                                : Colors.grey.shade300,
                            width: isSelected ? 3 : 1,
                          ),
                          boxShadow: isSelected
                              ? [
                                  BoxShadow(
                                    color: theme.primary.withOpacity(0.4),
                                    blurRadius: 8,
                                    spreadRadius: 1,
                                  ),
                                ]
                              : null,
                        ),
                      ),
                      title: Text(
                        theme.label,
                        style: TextStyle(
                          fontWeight: isSelected
                              ? FontWeight.bold
                              : FontWeight.normal,
                          color: isSelected ? theme.primary : Colors.black87,
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(Icons.check_circle, color: theme.primary)
                          : null,
                      onTap: () {
                        themeProvider.changeTheme(entry.key);
                        setModalState(() {});
                        Navigator.pop(ctx);
                      },
                    );
                  }),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _showLanguagePicker(
    BuildContext context,
    AppLanguageProvider languageProvider,
  ) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                languageProvider.translate('choose_language'),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ...AppLanguageProvider.supportedLanguages.map((lang) {
                final isSelected =
                    languageProvider.currentLanguageCode == lang.code;
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  leading: Text(
                    lang.code.toUpperCase(),
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? Theme.of(context).primaryColor
                          : Colors.grey,
                    ),
                  ),
                  title: Text(
                    lang.nativeName,
                    style: TextStyle(
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    ),
                  ),
                  trailing: isSelected
                      ? Icon(
                          Icons.check_circle,
                          color: Theme.of(context).primaryColor,
                        )
                      : null,
                  onTap: () {
                    languageProvider.changeLanguage(lang.code);
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final profileSize = screenWidth * 0.3;
    final appColors = Provider.of<AppThemeProvider>(context).currentTheme;
    final languageProvider = Provider.of<AppLanguageProvider>(context);

    return Scaffold(
      appBar: AppBar(title: Text(languageProvider.translate('settings'))),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.only(top: 40, bottom: 20),
            child: Column(
              children: [
                SizedBox(
                  width: profileSize,
                  height: profileSize,
                  child: _buildAvatarPreview(context, profileSize),
                ),
                const SizedBox(height: 16),
                StreamBuilder<DocumentSnapshot>(
                  stream: FirebaseFirestore.instance
                      .collection('users')
                      .doc(FirebaseAuth.instance.currentUser?.uid)
                      .snapshots(),
                  builder: (context, snapshot) {
                    final data = snapshot.data?.data() as Map<String, dynamic>?;
                    final name =
                        data?['fullName'] ?? data?['name'] ?? 'Learner';
                    return Text(
                      name,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                ListTile(
                  leading: Icon(
                    Icons.account_circle,
                    size: 28,
                    color: appColors.primary,
                  ),
                  title: Text(
                    languageProvider.translate('profile'),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (context) => const Profile()),
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(
                    Icons.dashboard,
                    size: 28,
                    color: appColors.primary,
                  ),
                  title: Text(
                    languageProvider.translate('dashboard'),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const Dashboard(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(
                    Icons.shopping_bag_rounded,
                    size: 28,
                    color: appColors.primary,
                  ),
                  title: const Text(
                    'Rewards Store',
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: const Text(
                    'Buy messages, avatars, and hint credits',
                    style: TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const EncouragementStoreScreen(),
                      ),
                    );
                  },
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(
                    Icons.language,
                    size: 28,
                    color: appColors.primary,
                  ),
                  title: Text(
                    languageProvider.translate('language'),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    languageProvider.currentLanguage.nativeName,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => _showLanguagePicker(context, languageProvider),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(
                    Icons.palette,
                    size: 28,
                    color: appColors.primary,
                  ),
                  title: Text(
                    languageProvider.translate('theme'),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    appColors.label,
                    style: const TextStyle(fontSize: 12),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => _showThemePicker(context, languageProvider),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: Icon(Icons.help, size: 28, color: appColors.primary),
                  title: Text(
                    languageProvider.translate('help'),
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  trailing: const Icon(Icons.chevron_right, size: 20),
                  onTap: () => _showHelpSheet(context, languageProvider),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 30),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: () async {
                  // Remove FCM token before logout
                  await FCMTokenService().removeTokenOnLogout();

                  await FirebaseAuth.instance.signOut();
                  final googleSignIn = GoogleSignIn(scopes: const ['email']);
                  try {
                    await googleSignIn.signOut();
                  } catch (_) {}
                  try {
                    await googleSignIn.disconnect();
                  } catch (_) {}
                  if (context.mounted) {
                    Navigator.of(context).pushReplacementNamed('/login');
                  }
                },
                icon: const Icon(Icons.logout, color: Colors.white),
                label: Text(
                  languageProvider.translate('sign_out'),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HelpActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color accentColor;
  final VoidCallback onTap;

  const _HelpActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: accentColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accentColor.withValues(alpha: 0.14)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: Colors.white, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 13,
                      color: Colors.black.withValues(alpha: 0.62),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.chevron_right, color: accentColor),
          ],
        ),
      ),
    );
  }
}

class _HelpTipTile extends StatelessWidget {
  final IconData icon;
  final String text;

  const _HelpTipTile({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    final theme = Provider.of<AppThemeProvider>(
      context,
      listen: false,
    ).currentTheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: theme.primaryColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: theme.primaryColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                color: Colors.black.withValues(alpha: 0.7),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
