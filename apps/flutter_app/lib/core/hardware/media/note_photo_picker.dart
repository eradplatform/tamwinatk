import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../design_system/erp_tokens.dart';
import '../../l10n/erp_strings.dart';

Uint8List? decodeNotePhotoBytes(String? dataUrlOrB64) {
  if (dataUrlOrB64 == null || dataUrlOrB64.trim().isEmpty) return null;
  try {
    final raw = dataUrlOrB64.trim();
    final b64 = raw.contains(',') ? raw.split(',').last : raw;
    return base64Decode(b64);
  } catch (_) {
    return null;
  }
}

Future<String?> pickNotePhotoDataUrl({required bool fromCamera}) async {
  try {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: fromCamera ? ImageSource.camera : ImageSource.gallery,
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 72,
    );
    if (file == null) return null;
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty) return null;
    return 'data:image/jpeg;base64,${base64Encode(bytes)}';
  } catch (_) {
    return null;
  }
}

void showNotePhotoPreview(BuildContext context, String dataUrl) {
  final bytes = decodeNotePhotoBytes(dataUrl);
  if (bytes == null) return;
  final strings = ErpStrings.of(context);
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 680),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(Icons.image_outlined, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      strings.t('Transaction Photo', 'صورة الملاحظة / الحركة'),
                      style: ErpTypography.h3(ctx),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: InteractiveViewer(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Image.memory(bytes, fit: BoxFit.contain),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Compact camera/gallery picker + thumbnail preview for attaching a photo to notes.
class NotePhotoAttachmentField extends StatelessWidget {
  final String? photoDataUrl;
  final ValueChanged<String?> onChanged;
  final bool enabled;

  const NotePhotoAttachmentField({
    super.key,
    required this.photoDataUrl,
    required this.onChanged,
    this.enabled = true,
  });

  Future<void> _pick(BuildContext context, bool fromCamera) async {
    final dataUrl = await pickNotePhotoDataUrl(fromCamera: fromCamera);
    if (dataUrl != null) {
      onChanged(dataUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final bytes = decodeNotePhotoBytes(photoDataUrl);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: enabled ? () => _pick(context, true) : null,
              icon: const Icon(Icons.camera_alt_outlined, size: 17),
              label: Text(strings.t('Camera Photo', 'تصوير بالكاميرا')),
            ),
            OutlinedButton.icon(
              onPressed: enabled ? () => _pick(context, false) : null,
              icon: const Icon(Icons.photo_library_outlined, size: 17),
              label: Text(strings.t('Choose Photo', 'اختيار صورة')),
            ),
          ],
        ),
        if (bytes != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              InkWell(
                onTap: () => showNotePhotoPreview(context, photoDataUrl!),
                borderRadius: BorderRadius.circular(ErpRadius.sm),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(ErpRadius.sm),
                  child: Image.memory(
                    bytes,
                    width: 68,
                    height: 68,
                    fit: BoxFit.cover,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.t('Photo attached (tap to view)', 'تم إرفاق صورة (اضغط للمعاينة)'),
                  style: ErpTypography.caption(context),
                ),
              ),
              if (enabled)
                IconButton(
                  tooltip: strings.t('Remove photo', 'إزالة الصورة'),
                  icon: const Icon(Icons.close, size: 18, color: ErpColors.danger),
                  onPressed: () => onChanged(null),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Clickable badge/thumbnail shown in transaction tables when a photo is attached.
class NotePhotoPreviewButton extends StatelessWidget {
  final String? photoDataUrl;

  const NotePhotoPreviewButton({super.key, required this.photoDataUrl});

  @override
  Widget build(BuildContext context) {
    final bytes = decodeNotePhotoBytes(photoDataUrl);
    if (bytes == null) return const SizedBox.shrink();
    final strings = ErpStrings.of(context);
    return InkWell(
      onTap: () => showNotePhotoPreview(context, photoDataUrl!),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: ErpColors.border(context)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: Image.memory(bytes, width: 22, height: 22, fit: BoxFit.cover),
            ),
            const SizedBox(width: 4),
            Text(
              strings.t('Photo', 'صورة'),
              style: ErpTypography.micro(context).copyWith(color: ErpColors.primary),
            ),
          ],
        ),
      ),
    );
  }
}
