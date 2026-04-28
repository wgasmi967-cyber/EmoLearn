import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'package:open_file/open_file.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../Assignment/Card.dart';
import 'package:emolearn/services/emotion_service.dart';

// ─────────────────────────────────────────────────────
// CourseDetailScreen
// Shows all materials (PDF, DOC, etc.) for a given course.
// Opened when user taps "Open course" in ClassroomScreen.
//
// How files are opened:
//   - The user signs in with Google Classroom when opening a PDF.
//   - The file is downloaded locally and opened with the device viewer.
//   - Each material in Firestore should have: { title, fileUrl, mimeType }
//   - fileUrl can be a Google Drive link or a direct download URL.
//
// TODO:
//   - Import and wire up your actual PDF reader widget (see _openFile below).
//   - If files need to be downloaded first, add a download step before navigating.
//   - Sync materials from Google Classroom API into
//     users/{uid}/courses/{courseId}/materials in Firestore via ClassroomService.
// ─────────────────────────────────────────────────────

class CourseDetailScreen extends StatefulWidget {
  final String uid;
  final String courseId;
  final String courseName;

  const CourseDetailScreen({
    super.key,
    required this.uid,
    required this.courseId,
    required this.courseName,
  });

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  static const List<String> _classroomScopes = [
    'email',
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/classroom.announcements.readonly',
    'https://www.googleapis.com/auth/drive.readonly',
  ];

  late Future<List<Map<String, dynamic>>> _filesFuture;
  StreamSubscription<String>? _emotionSub;

  @override
  void initState() {
    super.initState();
    _filesFuture = _loadFiles();
  }

  Future<void> _reload() async {
    setState(() {
      _filesFuture = _loadFiles();
    });
    await _filesFuture;
  }

  Future<List<Map<String, dynamic>>> _loadFiles() async {
    List<Map<String, dynamic>> firestoreFiles = const [];
    Object? firestoreError;
    try {
      firestoreFiles = await _loadFirestoreFiles();
    } catch (e) {
      firestoreError = e;
    }

    final accessToken = await _loadAccessToken();

    if (accessToken == null || accessToken.isEmpty) {
      if (firestoreFiles.isEmpty && firestoreError != null) {
        throw Exception(
          'Failed to read cached materials and no Classroom token is available.',
        );
      }
      return firestoreFiles;
    }

    try {
      final classroomFiles = await _loadClassroomFiles(accessToken);
      if (classroomFiles.isNotEmpty) {
        return classroomFiles;
      }
    } catch (e) {
      if (firestoreFiles.isEmpty) {
        throw Exception('Could not load materials from Classroom API: $e');
      }
    }

    return firestoreFiles;
  }

  Future<List<Map<String, dynamic>>> _loadFirestoreFiles() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.uid)
        .collection('courses')
        .doc(widget.courseId)
        .collection('materials')
        .get();

    return snapshot.docs
        .map((doc) {
          final data = doc.data();
          return <String, dynamic>{
            'title': data['title'] ?? data['fileName'] ?? 'Untitled file',
            'fileUrl': data['fileUrl'] ?? '',
            'mimeType': data['mimeType'],
            'driveFileId': data['driveFileId'] ?? '',
            'source': 'firestore',
          };
        })
        .where((item) => (item['fileUrl'] as String).isNotEmpty)
        .toList();
  }

  Future<List<Map<String, dynamic>>> _loadClassroomFiles(
    String accessToken,
  ) async {
    final files = <Map<String, dynamic>>[];
    final endpoints = <Map<String, String>>[
      {
        'url':
            'https://classroom.googleapis.com/v1/courses/${widget.courseId}/announcements',
        'key': 'announcements',
      },
      {
        'url':
            'https://classroom.googleapis.com/v1/courses/${widget.courseId}/courseWorkMaterials',
        'key': 'courseWorkMaterial',
      },
      {
        'url':
            'https://classroom.googleapis.com/v1/courses/${widget.courseId}/courseWork',
        'key': 'courseWork',
      },
    ];

    for (final endpoint in endpoints) {
      String? pageToken;
      do {
        final uri = Uri.parse(endpoint['url']!).replace(
          queryParameters: {
            'pageSize': '100',
            if (pageToken != null && pageToken.isNotEmpty)
              'pageToken': pageToken,
          },
        );

        final response = await http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Accept': 'application/json',
          },
        );

        if (response.statusCode == 401) {
          throw Exception('Classroom token expired.');
        }
        if (response.statusCode == 403 || response.statusCode == 404) {
          // Some endpoints may be inaccessible depending on account/course permissions.
          break;
        }
        if (response.statusCode != 200) {
          throw Exception(
            'Failed to load classroom files: ${response.statusCode}',
          );
        }

        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final items = List<Map<String, dynamic>>.from(
          body[endpoint['key']] ?? body['items'] ?? [],
        );

        for (final item in items) {
          files.addAll(_extractAttachments(item));
        }

        pageToken = body['nextPageToken'] as String?;
      } while (pageToken != null && pageToken.isNotEmpty);
    }

    final unique = <String, Map<String, dynamic>>{};
    for (final file in files) {
      final key = (file['fileUrl'] as String).isNotEmpty
          ? file['fileUrl'] as String
          : '${file['title']}::${file['sourceTitle'] ?? ''}';
      unique[key] = file;
    }

    return unique.values.toList();
  }

  List<Map<String, dynamic>> _extractAttachments(Map<String, dynamic> item) {
    final title =
        (item['title'] ?? item['workTitle'] ?? item['name'] ?? 'Course file')
            .toString();
    final attachments = <Map<String, dynamic>>[];
    final materials = item['materials'];

    if (materials is List) {
      for (final rawMaterial in materials) {
        if (rawMaterial is! Map) continue;
        final material = Map<String, dynamic>.from(rawMaterial);
        final driveFile =
            _asMap(material['driveFile']) ?? _asMap(material['drivefile']);
        final nestedDriveFile = _asMap(driveFile?['driveFile']);
        final link = _asMap(material['link']);

        final candidate = nestedDriveFile ?? driveFile ?? link;
        final fileUrl =
            (candidate?['alternateLink'] ??
                    candidate?['url'] ??
                    link?['url'] ??
                    '')
                .toString();
        if (fileUrl.isEmpty) continue;

        final fileTitle = (candidate?['title'] ?? title).toString();
        final mimeType = (candidate?['mimeType'] ?? material['mimeType'] ?? '')
            .toString();
        final driveFileId = (candidate?['id'] ?? '').toString();

        final lowerTitle = fileTitle.toLowerCase();
        final lowerMime = mimeType.toLowerCase();
        final isPdf = lowerMime.contains('pdf') || lowerTitle.endsWith('.pdf');
        if (!isPdf) continue;

        attachments.add({
          'title': fileTitle,
          'fileUrl': fileUrl,
          'mimeType': mimeType,
          'driveFileId': driveFileId,
          'source': 'classroom',
          'sourceTitle': title,
        });
      }
    }

    return attachments;
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  @override
  State<CourseDetailScreen> createState() => _CourseDetailScreenState();
}

class _CourseDetailScreenState extends State<CourseDetailScreen> {
  static const List<String> _classroomScopes = [
    'email',
    'https://www.googleapis.com/auth/classroom.courses.readonly',
    'https://www.googleapis.com/auth/classroom.coursework.me.readonly',
    'https://www.googleapis.com/auth/classroom.courseworkmaterials.readonly',
    'https://www.googleapis.com/auth/classroom.announcements.readonly',
    'https://www.googleapis.com/auth/drive.readonly',
  ];

  late Future<List<Map<String, dynamic>>> _filesFuture;

  @override
  void initState() {
    super.initState();
    _filesFuture = _loadFiles();
  }

  Future<void> _reload() async {
    setState(() {
      _filesFuture = _loadFiles();
    });
    await _filesFuture;
  }

  Future<List<Map<String, dynamic>>> _loadFiles() async {
    List<Map<String, dynamic>> firestoreFiles = const [];
    Object? firestoreError;
    try {
      firestoreFiles = await _loadFirestoreFiles();
    } catch (e) {
      firestoreError = e;
    }

    final accessToken = await _loadAccessToken();

    if (accessToken == null || accessToken.isEmpty) {
      if (firestoreFiles.isEmpty && firestoreError != null) {
        throw Exception('Failed to read cached materials and no Classroom token is available.');
      }
      return firestoreFiles;
    }

    try {
      final classroomFiles = await _loadClassroomFiles(accessToken);
      if (classroomFiles.isNotEmpty) {
        return classroomFiles;
      }
    } catch (e) {
      if (firestoreFiles.isEmpty) {
        throw Exception('Could not load materials from Classroom API: $e');
      }
    }

    return firestoreFiles;
  }

  Future<List<Map<String, dynamic>>> _loadFirestoreFiles() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('users')
        .doc(widget.uid)
        .collection('courses')
        .doc(widget.courseId)
        .collection('materials')
        .get();

    return snapshot.docs.map((doc) {
      final data = doc.data();
      return <String, dynamic>{
        'title': data['title'] ?? data['fileName'] ?? 'Untitled file',
        'fileUrl': data['fileUrl'] ?? '',
        'mimeType': data['mimeType'],
        'driveFileId': data['driveFileId'] ?? '',
        'source': 'firestore',
      };
    }).where((item) => (item['fileUrl'] as String).isNotEmpty).toList();
  }

  Future<List<Map<String, dynamic>>> _loadClassroomFiles(String accessToken) async {
    final files = <Map<String, dynamic>>[];
    final endpoints = <Map<String, String>>[
      {
        'url': 'https://classroom.googleapis.com/v1/courses/${widget.courseId}/announcements',
        'key': 'announcements',
      },
      {
        'url': 'https://classroom.googleapis.com/v1/courses/${widget.courseId}/courseWorkMaterials',
        'key': 'courseWorkMaterial',
      },
      {
        'url': 'https://classroom.googleapis.com/v1/courses/${widget.courseId}/courseWork',
        'key': 'courseWork',
      },
    ];

    for (final endpoint in endpoints) {
      String? pageToken;
      do {
        final uri = Uri.parse(endpoint['url']!).replace(
          queryParameters: {
            'pageSize': '100',
            if (pageToken != null && pageToken.isNotEmpty) 'pageToken': pageToken,
          },
        );

        final response = await http.get(
          uri,
          headers: {
            'Authorization': 'Bearer $accessToken',
            'Accept': 'application/json',
          },
        );

        if (response.statusCode == 401) {
          throw Exception('Classroom token expired.');
        }
        if (response.statusCode == 403 || response.statusCode == 404) {
          // Some endpoints may be inaccessible depending on account/course permissions.
          break;
        }
        if (response.statusCode != 200) {
          throw Exception('Failed to load classroom files: ${response.statusCode}');
        }

        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final items = List<Map<String, dynamic>>.from(
          body[endpoint['key']] ?? body['items'] ?? [],
        );

        for (final item in items) {
          files.addAll(_extractAttachments(item));
        }

        pageToken = body['nextPageToken'] as String?;
      } while (pageToken != null && pageToken.isNotEmpty);
    }

    final unique = <String, Map<String, dynamic>>{};
    for (final file in files) {
      final key = (file['fileUrl'] as String).isNotEmpty
          ? file['fileUrl'] as String
          : '${file['title']}::${file['sourceTitle'] ?? ''}';
      unique[key] = file;
    }

    return unique.values.toList();
  }

  List<Map<String, dynamic>> _extractAttachments(Map<String, dynamic> item) {
    final title = (item['title'] ?? item['workTitle'] ?? item['name'] ?? 'Course file').toString();
    final attachments = <Map<String, dynamic>>[];
    final materials = item['materials'];

    if (materials is List) {
      for (final rawMaterial in materials) {
        if (rawMaterial is! Map) continue;
        final material = Map<String, dynamic>.from(rawMaterial);
        final driveFile = _asMap(material['driveFile']) ?? _asMap(material['drivefile']);
        final nestedDriveFile = _asMap(driveFile?['driveFile']);
        final link = _asMap(material['link']);

        final candidate = nestedDriveFile ?? driveFile ?? link;
        final fileUrl = (candidate?['alternateLink'] ?? candidate?['url'] ?? link?['url'] ?? '').toString();
        if (fileUrl.isEmpty) continue;

        final fileTitle = (candidate?['title'] ?? title).toString();
        final mimeType = (candidate?['mimeType'] ?? material['mimeType'] ?? '').toString();
        final driveFileId = (candidate?['id'] ?? '').toString();

        final lowerTitle = fileTitle.toLowerCase();
        final lowerMime = mimeType.toLowerCase();
        final isPdf = lowerMime.contains('pdf') || lowerTitle.endsWith('.pdf');
        if (!isPdf) continue;

        attachments.add({
          'title': fileTitle,
          'fileUrl': fileUrl,
          'mimeType': mimeType,
          'driveFileId': driveFileId,
          'source': 'classroom',
          'sourceTitle': title,
        });
      }
    }

    return attachments;
  }

  Map<String, dynamic>? _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E1A),
      appBar: AppBar(
        backgroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.black87),
        title: Text(
          widget.courseName,
          style: const TextStyle(
            color: Colors.black87,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _filesFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF4F8EF7)),
            );
          }

          if (snapshot.hasError) {
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SizedBox(height: 120),
                  const Icon(Icons.wifi_off, size: 48, color: Colors.redAccent),
                  const SizedBox(height: 12),
                  const Text(
                    'Could not load Classroom files.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${snapshot.error}',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            );
          }

          final files = snapshot.data ?? [];

          if (files.isEmpty) {
            return RefreshIndicator(
              onRefresh: _reload,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const SizedBox(height: 120),
                  Icon(
                    Icons.folder_open_outlined,
                    size: 48,
                    color: Colors.white.withOpacity(0.2),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'No PDF files found for this course yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Pull down to refresh after reconnecting Classroom or uploading the material.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.25),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _reload,
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: files.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) {
                final data = files[i];
                return _PDFCard(
                  data: data,
                  onReadPdf: () => _openFile(context, data),
                  onGenerateQuiz: () => _generateQuizFromPdf(context, data),
                );
              },
            ),
          );
        },
      ),
    );
  }

  String get _backendBaseUrl {
    const configuredUrl = String.fromEnvironment('BACKEND_URL');
    if (configuredUrl.isNotEmpty) {
      return configuredUrl;
    }
    if (kIsWeb) {
      return 'http://localhost:8000';
    }
    if (Platform.isAndroid) {
      return 'http://10.208.194.116:8000';
    }
    return 'http://127.0.0.1:8000';
  }

  Future<void> _generateQuizFromPdf(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final fileUrl = data['fileUrl'] as String? ?? '';
    final driveFileId = data['driveFileId'] as String? ?? '';
    final documentId = data['driveFileId'] as String? ?? '';
    final title = data['title'] as String? ?? 'PDF';

    if (fileUrl.isEmpty && documentId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not identify document for quiz generation.'),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Generating quiz...'),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final accessToken = await _loadAccessToken();
      if (accessToken == null || accessToken.isEmpty) {
        throw Exception('Could not get access token.');
      }

      final sourceInfo = await _downloadPdfLocally(
        accessToken: accessToken,
        fileUrl: fileUrl,
        title: title,
        driveFileId: driveFileId,
      );

      if (sourceInfo.localPath == null || sourceInfo.localPath!.isEmpty) {
        await _showPdfDebugDialog(context, title, sourceInfo.trace);
        throw Exception('Could not download the classroom PDF locally.');
      }

      final uploadResult = await _uploadDocumentForQuiz(
        filePath: sourceInfo.localPath!,
        userMessage: 'Classroom quiz generation for $title',
      );

      if (uploadResult.documentId.isEmpty) {
        throw Exception('Upload finished but no document id was returned.');
      }

      final sessionId =
          'class_session_${widget.uid}_${DateTime.now().millisecondsSinceEpoch}';
      final quizId =
          'class_quiz_${uploadResult.documentId}_${DateTime.now().millisecondsSinceEpoch}';

      final response = await http.post(
        Uri.parse('$_backendBaseUrl/session/start'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': widget.uid,
          'session_id': sessionId,
          'course_id': uploadResult.documentId,
          'quiz_id': quizId,
        }),
      );

      if (!context.mounted) return;

      if (response.statusCode == 200 || response.statusCode == 201) {
        try {
          final quiz = jsonDecode(response.body) as Map<String, dynamic>;
          if (!context.mounted) return;

          Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => CardWidget(quiz: quiz)),
          );
        } catch (e) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Error parsing quiz: $e')));
        }
      } else {
        String errorMsg = 'Failed to generate quiz';
        try {
          final body = jsonDecode(response.body) as Map<String, dynamic>;
          errorMsg = body['detail'] ?? body['error'] ?? errorMsg;
        } catch (_) {}
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(errorMsg)));
      }
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
    }
  }

  Future<_UploadAnalysisResult> _uploadDocumentForQuiz({
    required String filePath,
    required String userMessage,
  }) async {
    final request = http.MultipartRequest(
      'POST',
      Uri.parse('$_backendBaseUrl/documents/upload'),
    );

    request.fields['user_message'] = userMessage;
    request.fields['user_id'] = widget.uid;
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

    return _UploadAnalysisResult.fromJson(
      jsonDecode(response.body) as Map<String, dynamic>,
    );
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

  @override
  void dispose() {
    _emotionSub?.cancel();
    EmotionService.stopRecording();
    super.dispose();
  }

  Future<void> _openFile(
    BuildContext context,
    Map<String, dynamic> data,
  ) async {
    final fileUrl = data['fileUrl'] as String? ?? '';
    final title = data['title'] as String? ?? 'File';

    if (fileUrl.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('No file URL available.')));
      return;
    }

    final messenger = ScaffoldMessenger.of(context);
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Opening PDF...'),
        duration: Duration(seconds: 1),
      ),
    );

    try {
      final googleSignIn = GoogleSignIn(scopes: _classroomScopes);
      final account =
          await googleSignIn.signInSilently() ?? await googleSignIn.signIn();
      if (account == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Google sign-in was cancelled.')),
        );
        return;
      }

      final auth = await account.authentication;
      final accessToken = auth.accessToken;
      if (accessToken == null || accessToken.isEmpty) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not get access token.')),
        );
        return;
      }

      final directUrl = _makeDirectDownloadUrl(fileUrl) ?? fileUrl;
      final uri = Uri.tryParse(directUrl);
      if (uri == null || !uri.hasScheme) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Invalid file URL.')),
        );
        return;
      }

      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not open this PDF link.')),
        );
      }
    } catch (e, st) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not open PDF in app: $e')),
      );
      await _showPdfDebugDialog(context, title, 'Exception: $e\n$st');
    }
  }

  Future<_PdfDownloadResult> _downloadPdfLocally({
    required String accessToken,
    required String fileUrl,
    required String title,
    required String driveFileId,
  }) async {
    final headers = {'Authorization': 'Bearer $accessToken'};
    final fileId = driveFileId.isNotEmpty
        ? driveFileId
        : _extractDriveFileId(fileUrl);

    // 1) Direct media download
    final trace = StringBuffer()
      ..writeln('fileId=$fileId')
      ..writeln('fileUrl=$fileUrl');

    late http.Response response;
    if (fileId.isNotEmpty) {
      final directUri =
          Uri.parse(
            'https://www.googleapis.com/drive/v3/files/$fileId',
          ).replace(
            queryParameters: {
              'alt': 'media',
              'supportsAllDrives': 'true',
              'acknowledgeAbuse': 'true',
            },
          );
      response = await http.get(directUri, headers: headers);
      trace
        ..writeln(
          'direct GET status=${response.statusCode} bytes=${response.bodyBytes.length}',
        )
        ..writeln('direct GET reason=${_extractHttpReason(response)}');
    } else {
      final directUri = Uri.tryParse(fileUrl);
      if (directUri == null || !directUri.hasScheme) {
        return _PdfDownloadResult(
          localPath: null,
          trace: 'Could not extract Drive file id from URL or payload.',
        );
      }
      response = await http.get(directUri, headers: headers);
      trace
        ..writeln(
          'direct URL GET status=${response.statusCode} bytes=${response.bodyBytes.length}',
        )
        ..writeln('direct URL GET reason=${_extractHttpReason(response)}');
    }

    // 2) Fallback: fetch metadata and use webContentLink if available
    if (response.statusCode != 200) {
      if (fileId.isEmpty) {
        trace.writeln('metadata fetch unavailable for direct URL downloads.');
        return _PdfDownloadResult(localPath: null, trace: trace.toString());
      }

      final metaUri =
          Uri.parse(
            'https://www.googleapis.com/drive/v3/files/$fileId',
          ).replace(
            queryParameters: {
              'fields': 'id,name,mimeType,webContentLink',
              'supportsAllDrives': 'true',
            },
          );
      final metaRes = await http.get(metaUri, headers: headers);
      trace
        ..writeln('meta GET status=${metaRes.statusCode}')
        ..writeln('meta GET reason=${_extractHttpReason(metaRes)}');
      if (metaRes.statusCode == 200) {
        final meta = jsonDecode(metaRes.body) as Map<String, dynamic>;
        final webContentLink = (meta['webContentLink'] ?? '').toString();
        trace.writeln(
          'meta mimeType=${meta['mimeType']} webContentLink=${webContentLink.isNotEmpty}',
        );
        if (webContentLink.isNotEmpty) {
          response = await http.get(
            Uri.parse(webContentLink),
            headers: headers,
          );
          trace
            ..writeln(
              'webContentLink GET status=${response.statusCode} bytes=${response.bodyBytes.length}',
            )
            ..writeln('webContentLink reason=${_extractHttpReason(response)}');
        } else {
          trace.writeln('webContentLink missing in metadata response.');
        }
      } else {
        trace.writeln('metadata fetch failed; fallback path unavailable.');
      }
    }

    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      trace.writeln('final result: download failed.');
      return _PdfDownloadResult(localPath: null, trace: trace.toString());
    }

    final tempDir = await getTemporaryDirectory();
    final safeName = _sanitizeFileName(title);
    final path = '${tempDir.path}/$safeName.pdf';
    final file = File(path);
    await file.writeAsBytes(response.bodyBytes, flush: true);
    trace.writeln('final result: saved to $path');
    return _PdfDownloadResult(localPath: path, trace: trace.toString());
  }

  String _extractDriveFileId(String url) {
    final parsed = Uri.tryParse(url);
    if (parsed == null) return '';

    final idFromQuery = parsed.queryParameters['id'];
    if (idFromQuery != null && idFromQuery.isNotEmpty) {
      return idFromQuery;
    }

    final segments = parsed.pathSegments;
    final dIndex = segments.indexOf('d');
    if (dIndex >= 0 && dIndex + 1 < segments.length) {
      return segments[dIndex + 1];
    }

    final fileIndex = segments.indexOf('files');
    if (fileIndex >= 0 && fileIndex + 1 < segments.length) {
      return segments[fileIndex + 1];
    }

    return '';
  }

  Future<String?> _loadAccessToken({bool forceSilentRefresh = false}) async {
    if (!forceSilentRefresh) {
      try {
        final userDoc = await FirebaseFirestore.instance
            .collection('users')
            .doc(widget.uid)
            .get();

        final classroom = userDoc.data()?['classroom'] as Map<String, dynamic>?;
        final token = classroom?['accessToken'] as String?;
        if (token != null && token.isNotEmpty) {
          return token;
        }
      } catch (_) {
        // Continue to GoogleSignIn fallback if Firestore is unavailable.
      }
    }

    final googleSignIn = GoogleSignIn(scopes: _classroomScopes);
    final account = await googleSignIn.signInSilently();
    final auth = await account?.authentication;
    return auth?.accessToken;
  }

  Future<String?> _ensureScopesAndGetToken() async {
    final googleSignIn = GoogleSignIn(scopes: _classroomScopes);
    final account = await googleSignIn.signInSilently();
    if (account == null) return null;

    final granted = await googleSignIn.requestScopes(_classroomScopes);
    if (!granted) return null;

    final auth = await account.authentication;
    return auth.accessToken;
  }

  /// Build a direct-download URL where possible.
  ///
  /// - If the URL already points to a PDF, returns it unchanged.
  /// - If the URL is a Google Drive sharing link, converts it to
  ///   `https://drive.google.com/uc?export=download&id=FILEID`.
  /// - Otherwise returns the original HTTP(S) URL or null if it's not usable.
  String? _makeDirectDownloadUrl(String url) {
    if (url.isEmpty) return null;
    final parsed = Uri.tryParse(url);
    if (parsed == null) return null;

    final lower = url.toLowerCase();
    if (lower.contains('.pdf') || parsed.path.endsWith('.pdf')) return url;

    final id = _extractDriveFileId(url);
    if (id.isNotEmpty)
      return 'https://drive.google.com/uc?export=download&id=$id';

    if (url.startsWith('http')) return url;
    return null;
  }

  String _extractHttpReason(http.Response response) {
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final error = body['error'];
      if (error is Map<String, dynamic>) {
        final message = (error['message'] ?? '').toString();
        final errors = error['errors'];
        if (errors is List && errors.isNotEmpty && errors.first is Map) {
          final first = Map<String, dynamic>.from(errors.first as Map);
          final reason = (first['reason'] ?? '').toString();
          if (reason.isNotEmpty && message.isNotEmpty) {
            return '$reason | $message';
          }
          if (reason.isNotEmpty) return reason;
        }
        if (message.isNotEmpty) return message;
      }
    } catch (_) {}
    return 'n/a';
  }

  String _sanitizeFileName(String title) {
    final normalized = title.trim().isEmpty ? 'classroom_pdf' : title.trim();
    return normalized
        .replaceAll(RegExp(r'[\\/:*?"<>|]'), '_')
        .replaceAll(RegExp(r'\s+'), '_');
  }

  Future<void> _showPdfDebugDialog(
    BuildContext context,
    String title,
    String trace,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(
            'PDF debug: $title',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          content: SingleChildScrollView(child: SelectableText(trace)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

}

class _PdfDownloadResult {
  final String? localPath;
  final String trace;

  const _PdfDownloadResult({required this.localPath, required this.trace});
}

class _PdfDownloadResult {
  final String? localPath;
  final String trace;

  const _PdfDownloadResult({required this.localPath, required this.trace});
}

class _UploadAnalysisResult {
  final String documentId;

  const _UploadAnalysisResult({required this.documentId});

  factory _UploadAnalysisResult.fromJson(Map<String, dynamic> json) {
    return _UploadAnalysisResult(
      documentId: json['document_id'] as String? ?? '',
    );
  }
}

// ─────────────────────────────────────────────────────
// PDF Card Widget with Read and Quiz buttons
// ─────────────────────────────────────────────────────
class _PDFCard extends StatefulWidget {
  final Map<String, dynamic> data;
  final VoidCallback onReadPdf;
  final Future<void> Function() onGenerateQuiz;

  const _PDFCard({
    required this.data,
    required this.onReadPdf,
    required this.onGenerateQuiz,
  });

  @override
  State<_PDFCard> createState() => _PDFCardState();
}

class _PDFCardState extends State<_PDFCard> {
  bool _isGeneratingQuiz = false;

  @override
  Widget build(BuildContext context) {
    final title =
        widget.data['title'] ?? widget.data['fileName'] ?? 'Untitled file';
    final sourceTitle = widget.data['sourceTitle'] as String? ?? '';

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF111827),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.3),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with icon and title
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.redAccent.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.picture_as_pdf_outlined,
                    color: Colors.redAccent,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (sourceTitle.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          sourceTitle,
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontSize: 12,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(color: Colors.white.withOpacity(0.05), height: 1),
          // Action buttons
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: widget.onReadPdf,
                    icon: const Icon(Icons.open_in_new, size: 18),
                    label: const Text('Read PDF'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF4F8EF7),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isGeneratingQuiz
                        ? null
                        : () async {
                            setState(() => _isGeneratingQuiz = true);
                            try {
                              await widget.onGenerateQuiz();
                            } finally {
                              if (mounted) {
                                setState(() => _isGeneratingQuiz = false);
                              }
                            }
                          },
                    icon: _isGeneratingQuiz
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.quiz, size: 18),
                    label: Text(
                      _isGeneratingQuiz ? 'Generating...' : 'Generate Quiz',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────
// Legacy File Tile (kept for reference)
// ─────────────────────────────────────────────────────
class _FileTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final VoidCallback onTap;

  const _FileTile({required this.data, required this.onTap});

  IconData _iconForMime(String? mime) {
    if (mime == null) return Icons.insert_drive_file_outlined;
    if (mime.contains('pdf')) return Icons.picture_as_pdf_outlined;
    if (mime.contains('word') || mime.contains('document'))
      return Icons.description_outlined;
    if (mime.contains('image')) return Icons.image_outlined;
    if (mime.contains('video')) return Icons.video_file_outlined;
    if (mime.contains('presentation') || mime.contains('slides'))
      return Icons.slideshow_outlined;
    return Icons.insert_drive_file_outlined;
  }

  Color _colorForMime(String? mime) {
    if (mime == null) return Colors.white38;
    if (mime.contains('pdf')) return Colors.redAccent;
    if (mime.contains('word') || mime.contains('document'))
      return const Color(0xFF4F8EF7);
    if (mime.contains('image')) return Colors.greenAccent;
    if (mime.contains('video')) return Colors.orange;
    if (mime.contains('presentation') || mime.contains('slides'))
      return Colors.deepOrangeAccent;
    return Colors.white38;
  }

  @override
  Widget build(BuildContext context) {
    final title = data['title'] ?? data['fileName'] ?? 'Untitled file';
    final mime = data['mimeType'] as String?;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        decoration: BoxDecoration(
          color: const Color(0xFF111827),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.06)),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: _colorForMime(mime).withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                _iconForMime(mime),
                color: _colorForMime(mime),
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              Icons.chevron_right,
              color: Colors.white.withOpacity(0.3),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}
