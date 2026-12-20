import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

import '../../core/ui.dart';
import '../booking/checkout.dart';

Future<PlatformFile?> pickChatDocument() async {
  final file = await pickDocumentFile(withData: kIsWeb);
  if (file == null) return null;
  if (file.size == 0 || (file.bytes == null && (file.path ?? '').isEmpty)) {
    throw const FormatException('File unreadable');
  }
  return file;
}

Future<MultipartFile> chatUpload(PlatformFile file) async {
  final bytes = file.bytes;
  if (bytes != null) {
    return MultipartFile.fromBytes(bytes, filename: file.name);
  }
  return MultipartFile.fromFile(file.path!, filename: file.name);
}

class ChatDocument extends ConsumerStatefulWidget {
  final String name;
  final int size;
  final String? path;
  final VoidCallback? remove;

  const ChatDocument({
    super.key,
    required this.name,
    required this.size,
    this.path,
    this.remove,
  });

  @override
  ConsumerState<ChatDocument> createState() => _ChatDocumentState();
}

class _ChatDocumentState extends ConsumerState<ChatDocument> {
  bool saving = false;

  Future<void> save() async {
    setState(() => saving = true);
    try {
      final bytes = await ref.api.download(widget.path!);
      if (!mounted) return;
      await FilePicker.platform.saveFile(fileName: widget.name, bytes: bytes);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pdf = widget.name.toLowerCase().endsWith('.pdf');
    final size = widget.size < 1024 * 1024
        ? '${(widget.size / 1024).ceil()} KB'
        : '${(widget.size / (1024 * 1024)).toStringAsFixed(1)} MB';
    final draft = widget.path == null;
    return Material(
      color: draft ? context.panel : Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(12),
      child: Row(
        children: [
          side,
          Icon(
            pdf ? Icons.picture_as_pdf_outlined : Icons.image_outlined,
            color: pdf ? AppColors.errorColor : AppColors.mainColor,
          ),
          side,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  size,
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: 12, color: context.muted),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: context.t(
              draft ? 'Remove attachment' : 'Download document',
            ),
            onPressed: draft
                ? widget.remove
                : saving
                ? null
                : () => guard(context, save),
            icon: saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Icon(draft ? Icons.close : Icons.download_rounded),
          ),
        ],
      ),
    );
  }
}
