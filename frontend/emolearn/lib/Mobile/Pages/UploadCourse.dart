import 'dart:io';
import 'dart:convert';
import 'package:emolearn/Mobile/Assignment/Card.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:firebase_auth/firebase_auth.dart';
import 'package:emolearn/services/backend_config.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:path_provider/path_provider.dart';

class UploadCourse extends StatefulWidget {
  const UploadCourse({super.key});

  @override
  State<UploadCourse> createState() => _UploadCourseState();
}

class _UploadCourseState extends State<UploadCourse> {
  final List<PlatformFile> _uploadedFiles = [];
  bool _isUploading = false;

  String get _currentUserId =>
      FirebaseAuth.instance.currentUser?.uid ?? 'user_test';

  static const List<String> _classroomScopes = [
    'https://www.googleapis.com/auth/drive.readonly',
  ];

  bool get _canUpload => _uploadedFiles.isNotEmpty && !_isUploading;

  // ── Helper to extract Google Drive File ID ──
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

  // ── Helper to download from Google Drive ──
  Future<File?> _downloadDriveFile(String fileId) async {
    try {
      final googleSignIn = GoogleSignIn(scopes: _classroomScopes);
      final account =
          await googleSignIn.signInSilently() ?? await googleSignIn.signIn();
      if (account == null) return null;

      final auth = await account.authentication;
      final accessToken = auth.accessToken;
      if (accessToken == null) return null;

      final uri = Uri.parse('https://www.googleapis.com/drive/v3/files/$fileId')
          .replace(
            queryParameters: {
              'alt': 'media',
              'supportsAllDrives': 'true',
              'acknowledgeAbuse': 'true',
            },
          );

      final response = await http.get(
        uri,
        headers: {'Authorization': 'Bearer $accessToken'},
      );

      if (response.statusCode == 200) {
        final tempDir = await getTemporaryDirectory();
        final file = File('${tempDir.path}/drive_$fileId.pdf');
        await file.writeAsBytes(response.bodyBytes);
        return file;
      }
    } catch (e) {
      debugPrint('Drive download error: $e');
    }
    return null;
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: true,
    );

    if (result != null && result.files.isNotEmpty) {
      setState(() {
        // Avoid duplicates by name
        for (final file in result.files) {
          final alreadyAdded = _uploadedFiles.any((f) => f.name == file.name);
          if (!alreadyAdded) {
            _uploadedFiles.add(file);
          }
        }
      });
    }
  }

  void _removeFile(int index) {
    setState(() {
      _uploadedFiles.removeAt(index);
    });
  }

  Future<void> _uploadCourse() async {
    if (_uploadedFiles.isEmpty) return;

    setState(() => _isUploading = true);

    try {
      final baseUrl = BackendConfig.baseUrl;
      final uploadUrl = Uri.parse('$baseUrl/documents/upload');

      debugPrint(
        '🚀 Starting upload process for ${_uploadedFiles.length} file(s)',
      );

      for (final file in _uploadedFiles) {
        String? actualPath = file.path;
        List<int>? actualBytes = file.bytes;

        debugPrint('📄 Processing file: ${file.name}');
        debugPrint('   Initial path: ${actualPath ?? 'null'}');

        if (actualPath != null &&
            (actualPath.contains('com.google.android.apps.docs') ||
                actualPath.contains('drive.google.com'))) {
          final driveId = _extractDriveFileId(actualPath);
          if (driveId.isNotEmpty) {
            debugPrint(
              '🔍 Detected Google Drive file. Attempting download for ID: $driveId',
            );
            final downloadedFile = await _downloadDriveFile(driveId);
            if (downloadedFile != null) {
              actualPath = downloadedFile.path;
              actualBytes = null;
              debugPrint(
                '✅ Drive file downloaded successfully to: $actualPath',
              );
            } else {
              debugPrint('❌ Failed to download Drive file.');
            }
          }
        }

        final request = http.MultipartRequest('POST', uploadUrl);
        request.fields['user_id'] = _currentUserId;

        if (actualPath != null) {
          request.files.add(
            await http.MultipartFile.fromPath(
              'file',
              actualPath,
              filename: file.name,
            ),
          );
        } else if (actualBytes != null) {
          request.files.add(
            http.MultipartFile.fromBytes(
              'file',
              actualBytes,
              filename: file.name,
            ),
          );
        } else {
          debugPrint('⚠️ Skipping ${file.name}: No valid path or bytes found.');
          continue;
        }

        debugPrint('📤 Sending POST request to: $uploadUrl');
        final streamedResponse = await request.send();
        final response = await http.Response.fromStream(streamedResponse);

        debugPrint('📥 Received Response Code: ${response.statusCode}');

        if (response.statusCode == 200 || response.statusCode == 201) {
          final data = jsonDecode(response.body);
          final String documentId = data['document_id'] ?? '';
          debugPrint('✅ Upload successful. document_id: $documentId');

          if (documentId.isNotEmpty) {
            debugPrint('🎮 Attempting to start quiz for document: $documentId');
            await _generateAndStartQuiz(documentId);
          } else {
            debugPrint('⚠️ No document_id found in response data.');
          }
        } else {
          debugPrint('❌ Upload failed with body: ${response.body}');
          throw Exception(
            'Failed to upload ${file.name}: ${response.statusCode} ${response.body}',
          );
        }
      }
    } catch (e) {
      debugPrint('💥 Critical error in upload flow: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  Future<void> _generateAndStartQuiz(String documentId) async {
    try {
      final baseUrl = BackendConfig.baseUrl;
      final generateUrl = Uri.parse('$baseUrl/session/start');

      debugPrint('📡 Requesting session start from: $generateUrl');

      final response = await http.post(
        generateUrl,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': _currentUserId,
          'session_id': 'session_${DateTime.now().millisecondsSinceEpoch}',
          'course_id': documentId,
        }),
      );

      debugPrint('📥 Session Start Status: ${response.statusCode}');

      if (response.statusCode == 200 || response.statusCode == 201) {
        final quizData = jsonDecode(response.body);
        debugPrint('✅ Quiz generated successfully.');

        if (mounted) {
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(builder: (_) => CardWidget(quiz: quizData)),
          );
        }
      } else {
        debugPrint('❌ Session start failed: ${response.body}');
        throw Exception(
          'Failed to start assignment session: ${response.statusCode}',
        );
      }
    } catch (e) {
      debugPrint('💥 Error generating quiz: $e');
      rethrow;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Upload Course')),
      body: Column(
        children: [
          // ── Top 50% ── Upload drop zone
          Expanded(
            child: GestureDetector(
              onTap: _pickFiles,
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.transparent, width: 0),
                ),
                child: CustomPaint(
                  painter: _DashedBorderPainter(
                    color: theme.colorScheme.primary.withOpacity(0.5),
                    strokeWidth: 2,
                    dashWidth: 8,
                    dashSpace: 6,
                    borderRadius: 16,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.cloud_upload_outlined,
                          size: 64,
                          color: theme.colorScheme.primary,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Tap to select PDF files',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'You can select multiple PDF files',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // ── Bottom 50% ── File list + button
          Expanded(
            child: Column(
              children: [
                // File list
                Expanded(
                  child: _uploadedFiles.isEmpty
                      ? Center(
                          child: Text(
                            'No files selected yet',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.grey,
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: _uploadedFiles.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final file = _uploadedFiles[index];
                            final sizeKb = ((file.size) / 1024).toStringAsFixed(
                              1,
                            );
                            return ListTile(
                              tileColor:
                                  theme.colorScheme.surfaceContainerHighest,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              leading: const Icon(
                                Icons.picture_as_pdf,
                                color: Colors.redAccent,
                              ),
                              title: Text(
                                file.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                              subtitle: Text('$sizeKb KB'),
                              trailing: IconButton(
                                icon: const Icon(Icons.close, size: 18),
                                onPressed: () => _removeFile(index),
                              ),
                            );
                          },
                        ),
                ),

                // Upload button
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
                  child: SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: FilledButton.icon(
                      onPressed: _canUpload ? _uploadCourse : null,
                      icon: _isUploading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.upload_rounded),
                      label: Text(
                        _isUploading ? 'Uploading...' : 'Upload Course',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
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

/// Paints a dashed rounded border using [Canvas].
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double dashWidth;
  final double dashSpace;
  final double borderRadius;

  const _DashedBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.dashWidth,
    required this.dashSpace,
    required this.borderRadius,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Radius.circular(borderRadius),
    );

    final path = Path()..addRRect(rrect);
    final metrics = path.computeMetrics();

    for (final metric in metrics) {
      double distance = 0;
      while (distance < metric.length) {
        canvas.drawPath(
          metric.extractPath(distance, distance + dashWidth),
          paint,
        );
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter old) =>
      old.color != color ||
      old.strokeWidth != strokeWidth ||
      old.dashWidth != dashWidth ||
      old.dashSpace != dashSpace ||
      old.borderRadius != borderRadius;
}
