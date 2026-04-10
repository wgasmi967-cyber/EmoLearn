import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:emolearn/Mobile/Chat/ChatProvider.dart';
import 'dart:io';

class ChatInputBar extends StatefulWidget {
  const ChatInputBar({super.key});

  @override
  State<ChatInputBar> createState() => _ChatInputBarState();
}

class _ChatInputBarState extends State<ChatInputBar> {
  bool _showAttachMenu = false;
  final TextEditingController _controller = TextEditingController();
  final ImagePicker _imagePicker = ImagePicker();

  final List<_AttachOption> _options = [
    _AttachOption(
      icon: Icons.insert_drive_file,
      label: 'Document',
      color: Color(0xFF5C6BC0),
    ),
    _AttachOption(icon: Icons.photo, label: 'Photo', color: Color(0xFF26A69A)),
    _AttachOption(
      icon: Icons.camera_alt,
      label: 'Take Photo',
      color: Color(0xFFEF5350),
    ),
  ];

  @override
  void initState() {
    super.initState();
    // FIX: repaint send button when text changes
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  // ── Pick PDF ─────────────────────────────────────────────────
  Future<void> _pickPDF() async {
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      allowMultiple: true,
    );
    if (result != null && mounted) {
      for (var file in result.files) {
        await context.read<ChatProvider>().addPendingFile(
          file,
          fileType: PendingFileType.pdf,
        );
      }
    }
  }

  // ── Pick from Gallery ────────────────────────────────────────
  Future<void> _pickFromGallery() async {
    final List<XFile> images = await _imagePicker.pickMultiImage(
      imageQuality: 85,
    );
    if (images.isNotEmpty && mounted) {
      for (var image in images) {
        await context.read<ChatProvider>().addPendingFile(
          PlatformFile(
            name: image.name,
            path: image.path,
            size: await File(image.path).length(),
          ),
          fileType: PendingFileType.image,
        );
      }
    }
  }

  // ── Take Photo from Camera ───────────────────────────────────
  Future<void> _takePhoto() async {
    final XFile? photo = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (photo != null && mounted) {
      await context.read<ChatProvider>().addPendingFile(
        PlatformFile(
          name: photo.name,
          path: photo.path,
          size: await File(photo.path).length(),
        ),
        fileType: PendingFileType.image,
      );
    }
  }

  Future<void> _handleSend() async {
    final provider = context.read<ChatProvider>();
    final text = _controller.text.trim();

    if (provider.pendingFiles.isEmpty && text.isEmpty) return;

    if (provider.pendingFiles.isNotEmpty) {
      await provider.confirmAndSend(text);
    } else {
      await provider.sendMessage(text);
    }
    _controller.clear();
  }

  void _handleOptionTap(String label) {
    setState(() => _showAttachMenu = false);
    switch (label) {
      case 'Document':
        _pickPDF();
        break;
      case 'Photo':
        _pickFromGallery();
        break;
      case 'Take Photo':
        _takePhoto();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingFiles = context.watch<ChatProvider>().pendingFiles;
    final pendingTypes = context.watch<ChatProvider>().pendingFileTypes;
    final isSending = context.watch<ChatProvider>().isSending;
    final canSend =
        !isSending &&
        (pendingFiles.isNotEmpty || _controller.text.trim().isNotEmpty);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── Attach menu popup ────────────────────────────────────
        AnimatedSize(
          duration: Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          child: _showAttachMenu
              ? Container(
                  margin: EdgeInsets.only(bottom: 8, left: 8),
                  padding: EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.grey.withOpacity(0.3),
                        blurRadius: 8,
                        spreadRadius: 1,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: _options
                        .map(
                          (opt) => _AttachOptionButton(
                            option: opt,
                            onTap: () => _handleOptionTap(opt.label),
                          ),
                        )
                        .toList(),
                  ),
                )
              : SizedBox.shrink(),
        ),

        // ── Horizontal scrollable previews ───────────────────────
        AnimatedSize(
          duration: Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          child: pendingFiles.isNotEmpty
              ? Container(
                  height: 80,
                  margin: EdgeInsets.only(bottom: 6),
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: pendingFiles.length,
                    separatorBuilder: (_, __) => SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final file = pendingFiles[index];
                      final type = pendingTypes[index];
                      final isImage = type == PendingFileType.image;

                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // ── Image thumbnail or PDF chip ────────
                          isImage
                              ? ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  // FIX: read from the persistent path stored in provider
                                  child: Image.file(
                                    File(
                                      context
                                          .read<ChatProvider>()
                                          .tempFilePaths[index],
                                    ),
                                    width: 70,
                                    height: 70,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => Container(
                                      width: 70,
                                      height: 70,
                                      decoration: BoxDecoration(
                                        color: Colors.grey.shade200,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        Icons.broken_image,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ),
                                )
                              : Container(
                                  height: 70,
                                  padding: EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Color(0xFF5C6BC0).withOpacity(0.08),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: Color(0xFF5C6BC0).withOpacity(0.3),
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.picture_as_pdf,
                                        color: Color(0xFF5C6BC0),
                                        size: 24,
                                      ),
                                      SizedBox(height: 4),
                                      ConstrainedBox(
                                        constraints: BoxConstraints(
                                          maxWidth: 80,
                                        ),
                                        child: Text(
                                          file.name,
                                          style: TextStyle(
                                            fontSize: 10,
                                            color: Color(0xFF5C6BC0),
                                            fontWeight: FontWeight.w500,
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                          maxLines: 1,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                          // ── X button ───────────────────────────
                          Positioned(
                            top: -6,
                            right: -6,
                            child: GestureDetector(
                              onTap: () => context
                                  .read<ChatProvider>()
                                  .removePendingFile(index),
                              child: Container(
                                padding: EdgeInsets.all(2),
                                decoration: BoxDecoration(
                                  color: Colors.red,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  Icons.close,
                                  size: 12,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                )
              : SizedBox.shrink(),
        ),

        // ── Input bar ────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.grey.withOpacity(0.5),
                spreadRadius: 2,
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
            borderRadius: BorderRadius.circular(16),
          ),
          padding: EdgeInsets.all(8),
          child: Row(
            children: [
              AnimatedRotation(
                turns: _showAttachMenu ? 0.125 : 0,
                duration: Duration(milliseconds: 200),
                child: IconButton(
                  onPressed: () =>
                      setState(() => _showAttachMenu = !_showAttachMenu),
                  icon: Icon(
                    Icons.add,
                    color: _showAttachMenu ? Colors.red : Colors.black,
                  ),
                ),
              ),
              Expanded(
                child: TextField(
                  controller: _controller,
                  decoration: InputDecoration(
                    hintText: 'Type your message ...',
                    hintStyle: TextStyle(color: Colors.grey),
                    border: InputBorder.none,
                  ),
                  enabled: !isSending,
                  onSubmitted: (_) => _handleSend(),
                ),
              ),
              IconButton(
                onPressed: canSend ? _handleSend : null,
                icon: isSending
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        Icons.send,
                        color: canSend ? Color(0xFF5C6BC0) : Colors.grey,
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Data model ───────────────────────────────────────────────────
class _AttachOption {
  final IconData icon;
  final String label;
  final Color color;
  const _AttachOption({
    required this.icon,
    required this.label,
    required this.color,
  });
}

class _AttachOptionButton extends StatelessWidget {
  final _AttachOption option;
  final VoidCallback onTap;
  const _AttachOptionButton({required this.option, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.all(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: option.color.withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(option.icon, color: option.color, size: 18),
            ),
            SizedBox(width: 6),
            Text(
              option.label,
              style: TextStyle(fontSize: 14, color: Colors.black87),
            ),
          ],
        ),
      ),
    );
  }
}
