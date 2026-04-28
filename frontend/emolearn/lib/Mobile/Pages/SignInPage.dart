import 'package:google_sign_in/google_sign_in.dart';

final GoogleSignIn _googleSignIn = GoogleSignIn(
  scopes: [
    'email',
    // This scope is what unlocks Classroom access
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/drive.readonly',
  ],
);

// When user taps "Connect Google Classroom"
Future<String?> getClassroomToken() async {
  final account = await _googleSignIn.signIn();
  final auth = await account?.authentication;

  return auth?.accessToken; // -> THIS is the per-user token
}
