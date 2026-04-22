import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum PendingFileType { pdf, image }

class ChatMessage {
  final String text;
  final bool isMe;
  final DateTime time;
  final List<String> filePaths;
  final List<String> fileNames;
  final List<String> fileTypes;
  final bool isFile;
  final String? documentId;
  final String? courseName;
  final String? instructorName;
  final List<String> details;
  final bool showQuizButton;

  const ChatMessage({
    required this.text,
    required this.isMe,
    required this.time,
    this.filePaths = const [],
    this.fileNames = const [],
    this.fileTypes = const [],
    this.isFile = false,
    this.documentId,
    this.courseName,
    this.instructorName,
    this.details = const [],
    this.showQuizButton = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'text': text,
      'isMe': isMe,
      'time': time.toIso8601String(),
      'filePaths': filePaths,
      'fileNames': fileNames,
      'fileTypes': fileTypes,
      'isFile': isFile,
      'documentId': documentId,
      'courseName': courseName,
      'instructorName': instructorName,
      'details': details,
      'showQuizButton': showQuizButton,
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      text: json['text'] as String? ?? '',
      isMe: json['isMe'] as bool? ?? false,
      time: DateTime.parse(json['time'] as String),
      filePaths: List<String>.from(json['filePaths'] ?? const []),
      fileNames: List<String>.from(json['fileNames'] ?? const []),
      fileTypes: List<String>.from(json['fileTypes'] ?? const []),
      isFile: json['isFile'] as bool? ?? false,
      documentId: json['documentId'] as String?,
      courseName: json['courseName'] as String?,
      instructorName: json['instructorName'] as String?,
      details: List<String>.from(json['details'] ?? const []),
      showQuizButton: json['showQuizButton'] as bool? ?? false,
    );
  }
}

class DocumentAnalysisResult {
  final String documentId;
  final String filename;
  final int numChunks;
  final String courseName;
  final String instructorName;
  final List<String> details;
  final String assistantMessage;

  const DocumentAnalysisResult({
    required this.documentId,
    required this.filename,
    required this.numChunks,
    required this.courseName,
    required this.instructorName,
    required this.details,
    required this.assistantMessage,
  });

  factory DocumentAnalysisResult.fromJson(Map<String, dynamic> json) {
    return DocumentAnalysisResult(
      documentId: json['document_id'] as String? ?? '',
      filename: json['filename'] as String? ?? '',
      numChunks: json['num_chunks'] as int? ?? 0,
      courseName: json['course_name'] as String? ?? 'Untitled course',
      instructorName:
          json['instructor_name'] as String? ?? 'Unknown instructor',
      details: List<String>.from(json['details'] ?? const []),
      assistantMessage:
          json['assistant_message'] as String? ??
          'I verified your document. You can generate a quiz now.',
    );
  }
}

class ChatProvider extends ChangeNotifier {
  final String userId;
  final List<ChatMessage> _messages = [];
  final List<PlatformFile> _pendingFiles = [];
  final List<String> _persistentFilePaths = [];
  final List<PendingFileType> _pendingFileTypes = [];
  bool _isSending = false;
  bool _isGeneratingQuiz = false;

  ChatProvider({required this.userId}) {
    loadMessages();
  }

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<PlatformFile> get pendingFiles => List.unmodifiable(_pendingFiles);
  List<String> get tempFilePaths => List.unmodifiable(_persistentFilePaths);
  List<PendingFileType> get pendingFileTypes =>
      List.unmodifiable(_pendingFileTypes);
  bool get isSending => _isSending;
  bool get isGeneratingQuiz => _isGeneratingQuiz;
  String get _storageKey => 'chat_messages_$userId';

  String get _backendBaseUrl {
    const configuredUrl = String.fromEnvironment('BACKEND_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      // 10.0.2.2 is the special alias for your host machine in the Android emulator.
      // If you are using a REAL DEVICE, you MUST use your machine's actual IP address.
      // Based on your logs, it seems your computer IP is 10.208.194.208.
      return 'http://10.208.194.208:8000';
      //return 'http://10.0.2.2:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  Future<void> addPendingFile(
    PlatformFile file, {
    PendingFileType fileType = PendingFileType.pdf,
  }) async {
    _pendingFiles.add(file);
    _pendingFileTypes.add(fileType);
    final persistentPath = await _saveToPersistent(file, fileType);
    _persistentFilePaths.add(persistentPath);
    notifyListeners();
  }

  void removePendingFile(int index) {
    _pendingFiles.removeAt(index);
    _persistentFilePaths.removeAt(index);
    _pendingFileTypes.removeAt(index);
    notifyListeners();
  }

  void clearPendingFiles() {
    _pendingFiles.clear();
    _persistentFilePaths.clear();
    _pendingFileTypes.clear();
    notifyListeners();
  }

  Future<void> confirmAndSend(String text) async {
    final trimmedText = text.trim();
    final hasFiles = _pendingFiles.isNotEmpty;
    final hasText = trimmedText.isNotEmpty;

    if (!hasFiles && !hasText) {
      return;
    }

    final sentFiles = List<PlatformFile>.from(_pendingFiles);
    final sentFilePaths = List<String>.from(_persistentFilePaths);
    final sentFileTypes = List<PendingFileType>.from(_pendingFileTypes);

    _messages.add(
      ChatMessage(
        text: trimmedText,
        isMe: true,
        time: DateTime.now(),
        filePaths: sentFilePaths,
        fileNames: sentFiles.map((file) => file.name).toList(),
        fileTypes: sentFileTypes.map((fileType) => fileType.name).toList(),
        isFile: hasFiles,
      ),
    );

    _pendingFiles.clear();
    _persistentFilePaths.clear();
    _pendingFileTypes.clear();
    notifyListeners();
    await _saveToPrefs();

    final pdfIndex = sentFileTypes.indexOf(PendingFileType.pdf);
    final hasValidPdfPath =
        pdfIndex >= 0 &&
        pdfIndex < sentFilePaths.length &&
        sentFilePaths[pdfIndex].trim().isNotEmpty;

    if (!hasValidPdfPath) {
      _addAssistantMessage(
        'Please attach a PDF course document so I can verify it, extract the course details, and prepare a quiz for you.',
      );
      return;
    }

    _isSending = true;
    notifyListeners();

    try {
      final analysis = await _analyzeDocument(
        filePath: sentFilePaths[pdfIndex].trim(),
        userMessage: trimmedText,
      );

      await _saveCourseToFirestore(analysis);

      _messages.add(
        ChatMessage(
          text: analysis.assistantMessage,
          isMe: false,
          time: DateTime.now(),
          documentId: analysis.documentId,
          courseName: analysis.courseName,
          instructorName: analysis.instructorName,
          details: analysis.details,
          showQuizButton: true,
        ),
      );
      notifyListeners();
      await _saveToPrefs();
    } catch (error) {
      _addAssistantMessage(
        'I could not process the document right now: $error',
      );
    } finally {
      _isSending = false;
      notifyListeners();
    }
  }

  Future<void> sendMessage(String text) async {
    final trimmedText = text.trim();
    if (trimmedText.isEmpty) {
      return;
    }

    _messages.add(
      ChatMessage(text: trimmedText, isMe: true, time: DateTime.now()),
    );
    notifyListeners();
    await _saveToPrefs();

    _addAssistantMessage(
      'Send a PDF course document with your message, and I will verify it with the backend, store its details in Firebase, and prepare a quiz button for you.',
    );
  }

  Future<Map<String, dynamic>> generateQuizForDocument(
    String documentId, {
    String difficulty = 'medium',
    int numQuestions = 5,
  }) async {
    _isGeneratingQuiz = true;
    notifyListeners();

    try {
      final response = await http.post(
        Uri.parse('$_backendBaseUrl/quiz/generate'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'document_id': documentId,
          'difficulty': difficulty,
          'num_questions': numQuestions,
        }),
      );

      if (response.statusCode != 200 && response.statusCode != 201) {
        throw Exception(_extractErrorMessage(response));
      }

      return jsonDecode(response.body) as Map<String, dynamic>;
    } finally {
      _isGeneratingQuiz = false;
      notifyListeners();
    }
  }

  Future<void> clearMessages() async {
    _messages.clear();
    notifyListeners();
    await _saveToPrefs();
  }

  Future<String> _saveToPersistent(
    PlatformFile file,
    PendingFileType fileType,
  ) async {
    final docsDir = await getApplicationDocumentsDirectory();
    final subDir = fileType == PendingFileType.image
        ? 'chat_images'
        : 'chat_pdfs';
    final targetDir = Directory('${docsDir.path}/$subDir');

    if (!await targetDir.exists()) {
      await targetDir.create(recursive: true);
    }

    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final targetPath = '${targetDir.path}/${timestamp}_${file.name}';
    final sourcePath = file.path;

    if (sourcePath != null && sourcePath.isNotEmpty) {
      await File(sourcePath).copy(targetPath);
      return targetPath;
    }

    final bytes = file.bytes;
    if (bytes != null && bytes.isNotEmpty) {
      await File(targetPath).writeAsBytes(bytes, flush: true);
      return targetPath;
    }

    throw Exception('Selected file could not be read.');
  }

  Future<DocumentAnalysisResult> _analyzeDocument({
    required String filePath,
    required String userMessage,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_backendBaseUrl/documents/upload'),
    );

    request.fields['user_message'] = userMessage;
    request.files.add(
      await http.MultipartFile.fromPath(
        'file',
        filePath,
        filename: filePath.split(Platform.pathSeparator).last,
      ),
    );

    final streamedResponse = await request.send();
    final response = await http.Response.fromStream(streamedResponse);

    if (response.statusCode != 200 && response.statusCode != 201) {
      throw Exception(_extractErrorMessage(response));
    }

    return DocumentAnalysisResult.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
  }

  Future<void> _saveCourseToFirestore(DocumentAnalysisResult analysis) async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      return;
    }

    await FirebaseFirestore.instance
        .collection('users')
        .doc(currentUser.uid)
        .collection('courses')
        .doc(analysis.documentId)
        .set({
          'id': analysis.documentId,
          'backendDocumentId': analysis.documentId,
          'name': analysis.courseName,
          'title': analysis.courseName,
          'instructor': analysis.instructorName,
          'description': analysis.assistantMessage,
          'details': analysis.details,
          'fileName': analysis.filename,
          'numChunks': analysis.numChunks,
          'progress': 0.0,
          'liked': false,
          'isFavorite': false,
          'source': 'rag_upload',
          'savedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final detail = body['detail'] ?? body['error'];
      if (detail != null) {
        return detail.toString();
      }
    } catch (_) {}

    return 'Request failed with status ${response.statusCode}.';
  }

  void _addAssistantMessage(String text) {
    String messageText = text;
    final lowerText = text.toLowerCase();
    if (lowerText.contains('socketexception') ||
        lowerText.contains('connection timed out') ||
        lowerText.contains('os error: connection timed out') ||
        lowerText.contains('errno=110')) {
      messageText =
          "I could not connect to the backend server. \n\n"
          "If you are using a REAL DEVICE:\n"
          "1. Ensure your phone and PC are on the same Wi-Fi.\n"
          "2. Update your computer IP in ChatProvider.dart (line 148). "
          "Based on your logs, it seems your IP is 10.208.194.208.\n"
          "3. IMPORTANT: Windows Firewall often blocks port 8000. Try disabling it temporarily or adding an inbound rule for port 8000.\n\n"
          "If you are using an EMULATOR:\n"
          "1. Ensure the backend is running (uvicorn app.main:app --host 0.0.0.0 --port 8000).\n"
          "2. The app is currently trying to reach http://10.0.2.2:8000.";
    }
    _messages.add(
      ChatMessage(text: messageText, isMe: false, time: DateTime.now()),
    );
    notifyListeners();
    _saveToPrefs();
  }

  Future<void> _saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      _messages.map((message) => message.toJson()).toList(),
    );
    await prefs.setString(_storageKey, encoded);
  }

  Future<void> loadMessages() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_storageKey);
    if (raw == null) {
      return;
    }

    final decoded = jsonDecode(raw) as List<dynamic>;
    _messages
      ..clear()
      ..addAll(
        decoded.map(
          (item) => ChatMessage.fromJson(item as Map<String, dynamic>),
        ),
      );
    notifyListeners();
  }
}
