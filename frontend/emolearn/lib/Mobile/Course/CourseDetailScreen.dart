import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
// TODO: import your actual PDF reader widget here, e.g.:
// import 'PdfReaderScreen.dart';

// ─────────────────────────────────────────────────────
// CourseDetailScreen
// Shows all materials (PDF, DOC, etc.) for a given course.
// Opened when user taps "Open course" in ClassroomScreen.
//
// How files are opened:
//   - We use Navigator.push to your existing PDF reader widget.
//   - open_filex is NOT used — your PDF reader is already in the project.
//   - Each material in Firestore should have: { title, fileUrl, mimeType }
//   - fileUrl can be a Google Drive link or a direct download URL.
//
// TODO:
//   - Import and wire up your actual PDF reader widget (see _openFile below).
//   - If files need to be downloaded first, add a download step before navigating.
//   - Sync materials from Google Classroom API into
//     users/{uid}/courses/{courseId}/materials in Firestore via ClassroomService.
// ─────────────────────────────────────────────────────

class CourseDetailScreen extends StatelessWidget {
  final String uid;
  final String courseId;
  final String courseName;

  const CourseDetailScreen({
    Key? key,
    required this.uid,
    required this.courseId,
    required this.courseName,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E1A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF0A0E1A),
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          courseName,
          style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .collection('courses')
            .doc(courseId)
            .collection('materials')
            .snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: Color(0xFF4F8EF7)));
          }

          final docs = snapshot.data?.docs ?? [];

          if (docs.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.folder_open_outlined, size: 48, color: Colors.white.withOpacity(0.2)),
                  const SizedBox(height: 12),
                  Text(
                    'No files for this course yet.',
                    style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 14),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final data = docs[i].data() as Map<String, dynamic>;
              return _FileTile(
                data: data,
                onTap: () => _openFile(context, data),
              );
            },
          );
        },
      ),
    );
  }

  void _openFile(BuildContext context, Map<String, dynamic> data) {
    final fileUrl = data['fileUrl'] as String? ?? '';
    final title = data['title'] as String? ?? 'File';

    if (fileUrl.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No file URL available.')),
      );
      return;
    }

    // TODO: Replace the snackbar with your PDF reader navigation:
    //
    // Navigator.push(
    //   context,
    //   MaterialPageRoute(
    //     builder: (_) => PdfReaderScreen(url: fileUrl, title: title),
    //   ),
    // );
    //
    // If your reader takes a local file path, download first then navigate.

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Opening: $title')),
    );
  }
}

class _FileTile extends StatelessWidget {
  final Map<String, dynamic> data;
  final VoidCallback onTap;

  const _FileTile({required this.data, required this.onTap});

  IconData _iconForMime(String? mime) {
    if (mime == null) return Icons.insert_drive_file_outlined;
    if (mime.contains('pdf')) return Icons.picture_as_pdf_outlined;
    if (mime.contains('word') || mime.contains('document')) return Icons.description_outlined;
    if (mime.contains('image')) return Icons.image_outlined;
    if (mime.contains('video')) return Icons.video_file_outlined;
    if (mime.contains('presentation') || mime.contains('slides')) return Icons.slideshow_outlined;
    return Icons.insert_drive_file_outlined;
  }

  Color _colorForMime(String? mime) {
    if (mime == null) return Colors.white38;
    if (mime.contains('pdf')) return Colors.redAccent;
    if (mime.contains('word') || mime.contains('document')) return const Color(0xFF4F8EF7);
    if (mime.contains('image')) return Colors.greenAccent;
    if (mime.contains('video')) return Colors.orange;
    if (mime.contains('presentation') || mime.contains('slides')) return Colors.deepOrangeAccent;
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
              child: Icon(_iconForMime(mime), color: _colorForMime(mime), size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.chevron_right, color: Colors.white.withOpacity(0.3), size: 20),
          ],
        ),
      ),
    );
  }
}