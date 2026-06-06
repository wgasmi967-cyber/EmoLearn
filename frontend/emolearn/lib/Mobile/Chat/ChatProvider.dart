import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:emolearn/services/backend_config.dart';
import 'package:emolearn/services/session_question_service.dart';

enum PendingFileType { pdf, image }

class ChatActionData {
  final String label;
  final String actionType;
  final String targetKind;
  final String? targetId;
  final List<String> targetIds;
  final Map<String, dynamic>? payload;

  const ChatActionData({
    required this.label,
    required this.actionType,
    required this.targetKind,
    this.targetId,
    this.targetIds = const [],
    this.payload,
  });

  factory ChatActionData.fromJson(Map<String, dynamic> json) {
    return ChatActionData(
      label: (json['label'] ?? '').toString(),
      actionType: (json['action_type'] ?? '').toString(),
      targetKind: (json['target_kind'] ?? '').toString(),
      targetId: json['target_id'] as String?,
      targetIds: (json['target_ids'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    'action_type': actionType,
    'target_kind': targetKind,
    'target_id': targetId,
    'target_ids': targetIds,
    'payload': payload,
  };
}

class ChatStudyResultData {
  final String type;
  final String scope;
  final List<String> documentIds;
  final String title;
  final Map<String, dynamic> payload;

  const ChatStudyResultData({
    required this.type,
    required this.scope,
    required this.documentIds,
    required this.title,
    required this.payload,
  });

  factory ChatStudyResultData.fromJson(Map<String, dynamic> json) {
    return ChatStudyResultData(
      type: (json['type'] ?? '').toString(),
      scope: (json['scope'] ?? '').toString(),
      documentIds: (json['document_ids'] as List? ?? const [])
          .map((item) => item.toString())
          .toList(),
      title: (json['title'] ?? '').toString(),
      payload: json['payload'] is Map
          ? Map<String, dynamic>.from(json['payload'] as Map)
          : <String, dynamic>{},
    );
  }

  Map<String, dynamic> toJson() => {
    'type': type,
    'scope': scope,
    'document_ids': documentIds,
    'title': title,
    'payload': payload,
  };
}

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
  final String messageType;
  final List<ChatActionData> actions;
  final ChatStudyResultData? studyResult;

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
    this.messageType = 'text',
    this.actions = const [],
    this.studyResult,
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
      'messageType': messageType,
      'actions': actions.map((item) => item.toJson()).toList(),
      'studyResult': studyResult?.toJson(),
    };
  }

  factory ChatMessage.fromJson(Map<String, dynamic> json) {
    return ChatMessage(
      text: json['text'] as String? ?? '',
      isMe: json['isMe'] as bool? ?? false,
      time: DateTime.tryParse(json['time']?.toString() ?? '') ?? DateTime.now(),
      filePaths: List<String>.from(json['filePaths'] ?? const []),
      fileNames: List<String>.from(json['fileNames'] ?? const []),
      fileTypes: List<String>.from(json['fileTypes'] ?? const []),
      isFile: json['isFile'] as bool? ?? false,
      documentId: json['documentId'] as String?,
      courseName: json['courseName'] as String?,
      instructorName: json['instructorName'] as String?,
      details: List<String>.from(json['details'] ?? const []),
      showQuizButton: json['showQuizButton'] as bool? ?? false,
      messageType: (json['messageType'] ?? 'text').toString(),
      actions: (json['actions'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => ChatActionData.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      studyResult: json['studyResult'] is Map
          ? ChatStudyResultData.fromJson(
              Map<String, dynamic>.from(json['studyResult'] as Map),
            )
          : null,
    );
  }

  factory ChatMessage.fromBackendJson(Map<String, dynamic> json) {
    final studyResult = json['study_result'] is Map
        ? ChatStudyResultData.fromJson(
            Map<String, dynamic>.from(json['study_result'] as Map),
          )
        : null;
    return ChatMessage(
      text: (json['content'] ?? json['response'] ?? '').toString(),
      isMe: (json['role'] ?? 'assistant') == 'user',
      time:
          DateTime.tryParse((json['timestamp'] ?? '').toString()) ??
          DateTime.now(),
      messageType: (json['message_type'] ?? 'text').toString(),
      actions: (json['actions'] as List? ?? const [])
          .whereType<Map>()
          .map(
            (item) => ChatActionData.fromJson(Map<String, dynamic>.from(item)),
          )
          .toList(),
      studyResult: studyResult,
      documentId: studyResult?.documentIds.isNotEmpty == true
          ? studyResult!.documentIds.first
          : json['documentId'] as String?,
      courseName: studyResult?.title,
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
          'Your PDF is ready. I can turn it into an assignment, a flashcard deck, or a quick study snapshot.',
    );
  }
}

class ChatProvider extends ChangeNotifier {
  static const Duration _startSessionTimeout = Duration(seconds: 15);
  static const Duration _probeTimeout = Duration(seconds: 2);

  final String userId;
  String? _conversationId;
  String? _resolvedBackendBaseUrl;
  final List<ChatMessage> _messages = [];
  // Session / version control support
  final List<Map<String, dynamic>> _sessions = [];
  final List<PlatformFile> _pendingFiles = [];
  final List<String> _persistentFilePaths = [];
  final List<PendingFileType> _pendingFileTypes = [];
  bool _isSending = false;
  bool _isGeneratingQuiz = false;

  ChatProvider({required this.userId}) {
    _loadConversationId().then((_) => loadMessages());
    _loadSessionsIndex();
  }

  List<ChatMessage> get messages => List.unmodifiable(_messages);
  List<PlatformFile> get pendingFiles => List.unmodifiable(_pendingFiles);
  List<String> get tempFilePaths => List.unmodifiable(_persistentFilePaths);
  List<PendingFileType> get pendingFileTypes =>
      List.unmodifiable(_pendingFileTypes);
  bool get isSending => _isSending;
  bool get isGeneratingQuiz => _isGeneratingQuiz;
  String get _activeStorageKey => 'chat_messages_$userId';
  String get _legacyStorageKey => 'chat_messages_$userId';
  String get _sessionsIndexKey => 'chat_sessions_$userId';
  String get _conversationIdKey => 'chat_conversation_id_$userId';

  List<Map<String, dynamic>> get sessions => List.unmodifiable(_sessions);

  String _threadStorageKey(String conversationId) =>
      'chat_messages_${userId}_$conversationId';

  String get _backendBaseUrl {
    return _resolvedBackendBaseUrl ?? BackendConfig.baseUrl;
  }

  List<String> get _backendCandidates {
    final configured = BackendConfig.baseUrl;
    final candidates = <String>[
      configured,
      'http://192.168.1.116:8000',
      'http://10.0.2.2:8000',
      'http://localhost:8000',
      'http://127.0.0.1:8000',
    ];

    final unique = <String>[];
    for (final candidate in candidates) {
      if (!unique.contains(candidate)) {
        unique.add(candidate);
      }
    }
    return unique;
  }

  Future<void> _resolveBackendBaseUrl() async {
    if (_resolvedBackendBaseUrl != null) return;

    for (final candidate in _backendCandidates) {
      try {
        final response = await http
            .get(Uri.parse(candidate))
            .timeout(_probeTimeout);
        if (response.statusCode >= 200 && response.statusCode < 500) {
          _resolvedBackendBaseUrl = candidate;
          if (kDebugMode) {
            debugPrint('Chat backend resolved to $candidate');
          }
          return;
        }
      } catch (_) {
        continue;
      }
    }

    _resolvedBackendBaseUrl = BackendConfig.baseUrl;
  }

  Future<void> _loadConversationId() async {
    final prefs = await SharedPreferences.getInstance();
    _conversationId = prefs.getString(_conversationIdKey);
  }

  Future<void> _saveConversationId() async {
    final prefs = await SharedPreferences.getInstance();
    if (_conversationId != null) {
      await prefs.setString(_conversationIdKey, _conversationId!);
    } else {
      await prefs.remove(_conversationIdKey);
    }
  }

  Map<String, dynamic> _normalizeSession(Map<String, dynamic> raw) {
    final conversationId = (raw['conversation_id'] ?? raw['id'] ?? '')
        .toString()
        .trim();
    final title = (raw['title'] ?? raw['name'] ?? 'New chat').toString();
    final startedAt = (raw['started_at'] ?? raw['createdAt'] ?? '').toString();
    final lastUpdate = (raw['last_update'] ?? raw['updatedAt'] ?? startedAt)
        .toString();
    final lastMessagePreview =
        (raw['last_message_preview'] ?? raw['preview'] ?? '').toString();
    final ended = raw['ended'] as bool? ?? false;

    return {
      'conversation_id': conversationId,
      'title': title.isEmpty ? 'New chat' : title,
      'started_at': startedAt,
      'last_update': lastUpdate,
      'last_message_preview': lastMessagePreview,
      'ended': ended,
    };
  }

  void _upsertSession(Map<String, dynamic> raw) {
    final normalized = _normalizeSession(raw);
    final conversationId = normalized['conversation_id'] as String;
    if (conversationId.isEmpty) {
      return;
    }

    final existingIndex = _sessions.indexWhere(
      (item) => item['conversation_id'] == conversationId,
    );
    if (existingIndex >= 0) {
      _sessions[existingIndex] = normalized;
    } else {
      _sessions.add(normalized);
    }

    _sessions.sort((a, b) {
      final right = (b['last_update'] ?? '').toString();
      final left = (a['last_update'] ?? '').toString();
      return right.compareTo(left);
    });
  }

  Future<void> _saveMessageCache({
    String? conversationId,
    List<ChatMessage>? messages,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final payload = jsonEncode(
      (messages ?? _messages).map((message) => message.toJson()).toList(),
    );

    await prefs.setString(_activeStorageKey, payload);

    final targetId = conversationId ?? _conversationId;
    if (targetId != null && targetId.trim().isNotEmpty) {
      await prefs.setString(_threadStorageKey(targetId), payload);
    }
  }

  Future<bool> _loadCachedMessagesForConversation(String conversationId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw =
        prefs.getString(_threadStorageKey(conversationId)) ??
        prefs.getString(_activeStorageKey) ??
        prefs.getString(_legacyStorageKey);
    if (raw == null) {
      return false;
    }

    final decoded = jsonDecode(raw) as List<dynamic>;
    _messages
      ..clear()
      ..addAll(
        decoded.map(
          (item) => ChatMessage.fromJson(item as Map<String, dynamic>),
        ),
      );
    return true;
  }

  Future<void> _ensureConversationStarted() async {
    if (_conversationId != null) return;

    try {
      await _resolveBackendBaseUrl();
      final response = await http.post(
        Uri.parse('$_backendBaseUrl/chat/start'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'user_id': userId}),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        _conversationId = data['conversation_id']?.toString();
        await _saveConversationId();
        if (data['meta'] is Map) {
          _upsertSession(Map<String, dynamic>.from(data['meta'] as Map));
          await _saveSessionsIndex();
        }
      } else {
        throw Exception('Failed to start conversation: ${response.statusCode}');
      }
    } catch (e) {
      debugPrint('Error starting conversation: $e');
      rethrow;
    }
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
        'Please attach a PDF course document so I can read it and help with an assignment, flashcards, or a summary.',
      );
      return;
    }

    _isSending = true;
    notifyListeners();

    try {
      await _ensureConversationStarted();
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
          messageType: 'study_choice',
          actions: _defaultStudyActions(analysis.documentId),
        ),
      );
      notifyListeners();
      await _saveToPrefs();
      await fetchConversations();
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

    _isSending = true;
    notifyListeners();

    try {
      await _ensureConversationStarted();

      final response = await http.post(
        Uri.parse('$_backendBaseUrl/chat/message'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'conversation_id': _conversationId,
          'user_id': userId,
          'message': trimmedText,
        }),
      );

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;

        _messages.add(
          ChatMessage.fromBackendJson({
            ...data,
            'role': 'assistant',
            'timestamp': DateTime.now().toIso8601String(),
          }),
        );
        notifyListeners();
        await _saveToPrefs();
        await fetchConversations();
      } else {
        throw Exception('Failed to send message: ${response.statusCode}');
      }
    } catch (error) {
      _addAssistantMessage('Error: $error');
    } finally {
      _isSending = false;
      notifyListeners();
    }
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
        Uri.parse('$_backendBaseUrl/session/start'),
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

  Future<Map<String, dynamic>> startQuizForDocument(String documentId) async {
    _isGeneratingQuiz = true;
    notifyListeners();

    try {
      // Find the message with this documentId to get course details for Recent_Course
      final msgIndex = _messages.indexWhere((m) => m.documentId == documentId);

      if (msgIndex != -1) {
        final msg = _messages[msgIndex];
        await _saveRecentCourse(
          uid: userId,
          documentId: documentId,
          courseName: msg.courseName ?? 'Untitled course',
          instructorName: msg.instructorName ?? 'Unknown instructor',
          description: msg.text,
          details: msg.details,
        );
      }

      final sessionId =
          'chat_session_${userId}_${DateTime.now().millisecondsSinceEpoch}';
      final quizId =
          'chat_quiz_${documentId}_${DateTime.now().millisecondsSinceEpoch}';

      final startResponse = await http
          .post(
            Uri.parse('$_backendBaseUrl/session/start'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'user_id': userId,
              'session_id': sessionId,
              'course_id': documentId,
              'quiz_id': quizId,
            }),
          )
          .timeout(_startSessionTimeout);

      if (startResponse.statusCode != 200 && startResponse.statusCode != 201) {
        throw Exception(_extractErrorMessage(startResponse));
      }

      final sessionData = <String, dynamic>{
        'user_id': userId,
        'session_id': sessionId,
        'course_id': documentId,
        'quiz_id': quizId,
      };

      try {
        final startData = jsonDecode(startResponse.body);
        if (startData is Map<String, dynamic>) {
          sessionData.addAll(startData);
        }
      } catch (_) {
        // Keep fallback session data.
      }

      final questionData = await SessionQuestionService()
          .fetchNextQuestionWithRetry(
            userId: userId,
            sessionId: sessionId,
            documentId: documentId,
            quizId: quizId,
          );

      return {'sessionData': sessionData, 'questionData': questionData};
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

  // ── Sessions / simple VCS ─────────────────────────────────
  Future<void> _loadSessionsIndex() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_sessionsIndexKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _sessions
          ..clear()
          ..addAll(
            decoded.whereType<Map>().map(
              (e) => _normalizeSession(Map<String, dynamic>.from(e)),
            ),
          );
      }
    } catch (e) {
      debugPrint('Failed to load sessions index: $e');
    }
    notifyListeners();
  }

  Future<void> _saveSessionsIndex() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionsIndexKey, jsonEncode(_sessions));
  }

  Future<void> saveCurrentAsNewSession({String? name}) async {
    if (_conversationId == null) {
      return;
    }

    await _saveMessageCache();
    final existingIndex = _sessions.indexWhere(
      (item) => item['conversation_id'] == _conversationId,
    );
    final existingTitle = existingIndex >= 0
        ? (_sessions[existingIndex]['title'] ?? 'New chat').toString()
        : 'New chat';
    _upsertSession({
      'conversation_id': _conversationId,
      'title': name ?? existingTitle,
      'last_update': DateTime.now().toIso8601String(),
      'last_message_preview': _messages.isNotEmpty ? _messages.last.text : '',
    });
    await _saveSessionsIndex();
    notifyListeners();
  }

  Future<void> loadSession(String id) async {
    final conversationId = id.trim();
    if (conversationId.isEmpty || conversationId == _conversationId) {
      return;
    }

    await _saveMessageCache();
    await _endConversation(_conversationId);
    await _resumeConversation(conversationId);
  }

  Future<void> loadLastSession() async {
    if (_sessions.isEmpty) return;
    final last = _sessions.first;
    await loadSession((last['conversation_id'] ?? '').toString());
  }

  Future<void> startNewSession({String? name}) async {
    await saveCurrentAsNewSession(name: name);
    await _endConversation(_conversationId);

    _conversationId = null;
    await _saveConversationId();
    _messages.clear();
    notifyListeners();
    await _saveMessageCache(messages: <ChatMessage>[]);
    await _ensureConversationStarted();
    await fetchConversations();
  }

  Future<void> _endConversation(String? conversationId) async {
    final targetId = conversationId?.trim();
    if (targetId == null || targetId.isEmpty) {
      return;
    }

    try {
      await http.post(
        Uri.parse('$_backendBaseUrl/chat/end'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'conversation_id': targetId, 'user_id': userId}),
      );
    } catch (e) {
      debugPrint('Failed to end backend conversation: $e');
    }
  }

  Future<void> fetchConversations({bool restoreCurrent = false}) async {
    try {
      await _resolveBackendBaseUrl();
      final response = await http.get(
        Uri.parse('$_backendBaseUrl/chat/conversations?user_id=$userId'),
      );

      if (response.statusCode != 200) {
        throw Exception('Failed to list conversations: ${response.statusCode}');
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final items = (data['conversations'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => _normalizeSession(Map<String, dynamic>.from(item)))
          .toList();

      _sessions
        ..clear()
        ..addAll(items);
      await _saveSessionsIndex();

      if (restoreCurrent) {
        final preferredId = _conversationId;
        final availableIds = _sessions
            .map((item) => (item['conversation_id'] ?? '').toString())
            .where((item) => item.isNotEmpty)
            .toSet();

        final targetId =
            preferredId != null && availableIds.contains(preferredId)
            ? preferredId
            : _sessions.isNotEmpty
            ? (_sessions.first['conversation_id'] ?? '').toString()
            : '';

        if (targetId.isNotEmpty) {
          await _resumeConversation(targetId);
        }
      }

      notifyListeners();
    } catch (e) {
      debugPrint('Failed to fetch conversations: $e');
    }
  }

  Future<void> _resumeConversation(String conversationId) async {
    if (conversationId.trim().isEmpty) {
      return;
    }

    try {
      await _resolveBackendBaseUrl();

      final cachedLoaded = await _loadCachedMessagesForConversation(
        conversationId,
      );
      if (cachedLoaded) {
        notifyListeners();
      }

      final response = await http.post(
        Uri.parse('$_backendBaseUrl/chat/resume'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'conversation_id': conversationId,
          'user_id': userId,
        }),
      );

      if (response.statusCode != 200) {
        throw Exception(
          'Failed to resume conversation: ${response.statusCode}',
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      _conversationId = conversationId;
      await _saveConversationId();

      if (data['meta'] is Map) {
        _upsertSession(Map<String, dynamic>.from(data['meta'] as Map));
        await _saveSessionsIndex();
      }

      final history = (data['messages'] as List? ?? const []);
      _messages
        ..clear()
        ..addAll(
          history.whereType<Map>().map(
            (item) =>
                ChatMessage.fromBackendJson(Map<String, dynamic>.from(item)),
          ),
        );

      await _saveMessageCache();
      notifyListeners();
    } catch (e) {
      debugPrint('Failed to resume conversation: $e');
      _addAssistantMessage('I could not reopen that chat session right now.');
    }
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
    request.fields['user_id'] = userId;
    if (_conversationId != null) {
      request.fields['conversation_id'] = _conversationId!;
    }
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
          'course_id': analysis.documentId,
          'source_doc_id': analysis.documentId,
          'course_title': analysis.courseName,
          'course_instructor': analysis.instructorName,
          'course_description': analysis.assistantMessage,
          'course_details': analysis.details,
          'fileName': analysis.filename,
          'numChunks': analysis.numChunks,
          'progress': 0.0,
          'liked': false,
          'isFavorite': false,
          'source': 'rag_upload',
          'savedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
  }

  Future<void> _saveRecentCourse({
    required String uid,
    required String documentId,
    required String courseName,
    required String instructorName,
    required String description,
    required List<String> details,
  }) async {
    await FirebaseFirestore.instance.collection('users').doc(uid).set({
      'Recent_Course': {
        'course_id': documentId,
        'source_doc_id': documentId,
        'course_title': courseName,
        'course_instructor': instructorName,
        'course_description': description,
        'course_details': details,
        'saved_at': FieldValue.serverTimestamp(),
      },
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
    await _saveMessageCache();
  }

  Future<void> loadMessages() async {
    final prefs = await SharedPreferences.getInstance();
    if (_conversationId != null) {
      final loaded = await _loadCachedMessagesForConversation(_conversationId!);
      if (!loaded) {
        _messages.clear();
      }
    } else {
      final raw =
          prefs.getString(_activeStorageKey) ??
          prefs.getString(_legacyStorageKey);
      if (raw != null) {
        final decoded = jsonDecode(raw) as List<dynamic>;
        _messages
          ..clear()
          ..addAll(
            decoded.map(
              (item) => ChatMessage.fromJson(item as Map<String, dynamic>),
            ),
          );
      }
    }

    await fetchConversations(restoreCurrent: true);
    notifyListeners();
  }

  Future<void> fetchHistory({String? conversationId}) async {
    final targetId = (conversationId ?? _conversationId)?.trim();
    if (targetId == null || targetId.isEmpty) return;

    try {
      final response = await http.get(
        Uri.parse(
          '$_backendBaseUrl/chat/history?conversation_id=$targetId&user_id=$userId',
        ),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final history = data['messages'] as List<dynamic>;
        if (data['meta'] is Map) {
          _upsertSession(Map<String, dynamic>.from(data['meta'] as Map));
          await _saveSessionsIndex();
        }

        if (history.isNotEmpty) {
          _messages.clear();
          for (var m in history) {
            _messages.add(
              ChatMessage.fromBackendJson(Map<String, dynamic>.from(m as Map)),
            );
          }
          await _saveToPrefs();
        }
      }
    } catch (e) {
      debugPrint('Failed to fetch history: $e');
    }
  }

  Future<void> syncWithFirestore() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) return;

    try {
      // Get the latest courses from Firestore
      final snapshot = await FirebaseFirestore.instance
          .collection('users')
          .doc(currentUser.uid)
          .collection('courses')
          .orderBy('savedAt', descending: true)
          .limit(5)
          .get();

      if (snapshot.docs.isEmpty) return;

      bool changed = false;
      for (var doc in snapshot.docs.reversed) {
        final data = doc.data();
        final docId = doc.id;

        // Check if we already have a quiz button message for this documentId
        final alreadyShown = _messages.any(
          (m) => !m.isMe && m.documentId == docId,
        );

        if (!alreadyShown) {
          _messages.add(
            ChatMessage(
              text:
                  data['course_description'] ??
                  data['description'] ??
                  'Your PDF is ready. I can turn it into an assignment, a flashcard deck, or a quick study snapshot.',
              isMe: false,
              time: (data['savedAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
              documentId: docId,
              courseName: data['course_title'] ?? data['name'] ?? data['title'],
              instructorName: data['course_instructor'] ?? data['instructor'],
              details: List<String>.from(
                data['course_details'] ?? data['details'] ?? [],
              ),
              messageType: 'study_choice',
              actions: _defaultStudyActions(docId),
            ),
          );
          changed = true;
        }
      }

      if (changed) {
        await _saveToPrefs();
      }
    } catch (e) {
      debugPrint('Error syncing with Firestore: $e');
    }
  }

  List<ChatActionData> _defaultStudyActions(String documentId) {
    return const ['quiz', 'flashcards', 'summary'].map((mode) {
      final label = mode == 'quiz'
          ? 'Build Assignment'
          : mode == 'flashcards'
          ? 'Flip Flashcards'
          : 'Quick Summary';
      return ChatActionData(
        label: label,
        actionType: 'study_mode',
        targetKind: 'documents',
        targetIds: [documentId],
        payload: {'mode': mode},
      );
    }).toList();
  }
}
