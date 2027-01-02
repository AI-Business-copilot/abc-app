import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/image_viewer.dart';
import '../models/audit_models.dart';
import '../services/audits_service.dart';

/// The evidence photos of one counter's audit count.
///
/// The photos belong to the count, so the owner sees each counter's own set side by side. The
/// signed links expire after a few minutes, so they are fetched separately from the item payload
/// and refreshed when one fails to load.
class AuditCountImageStrip extends StatefulWidget {
  const AuditCountImageStrip({
    super.key,
    required this.auditId,
    required this.itemId,
    required this.countId,
    required this.images,
    required this.service,
  });

  final String auditId;
  final String itemId;
  final String countId;

  /// The photos from the item payload. Used until the signed links arrive.
  final List<AuditItemCountImage> images;

  final AuditsService service;

  @override
  State<AuditCountImageStrip> createState() => _AuditCountImageStripState();
}

class _AuditCountImageStripState extends State<AuditCountImageStrip> {
  late List<AuditItemCountImage> _images;
  bool _loading = true;
  bool _refreshing = false;

  @override
  void initState() {
    super.initState();
    _images = widget.images;
    _load();
  }

  Future<void> _load() async {
    // The links in the item payload expire after a few minutes, so always ask the server for
    // fresh ones — including when the payload already carried archived history photos.
    await _refresh();
    if (!mounted) return;
    setState(() => _loading = false);
  }

  /// Ask the server for fresh signed links and return the updated list so callers can rebuild
  /// any open viewer with them.
  Future<List<AuditItemCountImage>> _refresh() async {
    if (_refreshing) return _images;
    _refreshing = true;
    try {
      final images = await widget.service.getAuditCountImages(
        widget.auditId,
        widget.itemId,
        widget.countId,
      );
      if (!mounted || images.isEmpty) return _images;
      setState(() => _images = images);
      return images;
    } catch (_) {
      // Keep the existing links/placeholders so the thumbnails stay visible.
      return _images;
    } finally {
      _refreshing = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_images.isEmpty && !_loading) return const SizedBox.shrink();

    return Align(
      alignment: Alignment.centerLeft,
      child: _loading && _images.isEmpty
          ? const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : OutlinedButton.icon(
              onPressed: () => _openViewer(context, 0),
              icon: const Icon(Icons.visibility_outlined, size: 16),
              label: Text('Xem ảnh (${_images.length})'),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
    );
  }

  Future<void> _openViewer(BuildContext context, int index) {
    return ImageViewer.show(
      context,
      images: _images
          .map((item) => ViewerImage(
                id: item.id,
                url: item.url,
                caption: item.uploadedByName,
              ))
          .toList(),
      index: index,
      onImageError: () async {
        await _refresh();
        if (!context.mounted) return;
        // Rebuild the dialog's image list with the fresh URLs.
        Navigator.of(context).pop();
        await _openViewer(context, index);
      },
    );
  }
}
