import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import '../../../core/widgets/image_viewer.dart';
import '../../commerce/models/commerce_models.dart';
import '../../commerce/support/commerce_formatters.dart';
import '../../commerce/widgets/commerce_display.dart';
import '../models/receipt_evidence_photo.dart';
import '../services/purchases_service.dart';

class ReceiptSelectedPhotos extends StatelessWidget {
  const ReceiptSelectedPhotos({
    super.key,
    required this.photos,
    this.onCamera,
    this.onGallery,
    this.onRemove,
  });
  final List<ReceiptEvidencePhoto> photos;
  final VoidCallback? onCamera, onGallery;
  final ValueChanged<int>? onRemove;

  @override
  Widget build(BuildContext context) => CommerceCard(
    title: 'Ảnh giao nhận (${photos.length}/$maxReceiptPhotos)',
    children: [
      if (onCamera != null || onGallery != null) ...[
        const Text(
          'Chụp giấy giao hàng, nhãn thùng hoặc hàng thực nhận. Có ảnh thì không cần gõ mã phiếu / người giao.',
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: photos.length >= maxReceiptPhotos ? null : onCamera,
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Chụp ảnh'),
            ),
            OutlinedButton.icon(
              onPressed: photos.length >= maxReceiptPhotos ? null : onGallery,
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Chọn ảnh'),
            ),
          ],
        ),
        const Text(
          'Tối đa 10 ảnh · 5 MB/ảnh · JPG, PNG, WebP',
          style: TextStyle(fontSize: 12),
        ),
      ],
      if (photos.isNotEmpty) ...[
        const SizedBox(height: 8),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
          ),
          itemCount: photos.length,
          itemBuilder: (context, index) => Stack(
            fit: StackFit.expand,
            children: [
              InkWell(
                key: ValueKey('receipt-photo-$index'),
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => Dialog.fullscreen(
                    child: Scaffold(
                      appBar: AppBar(
                        title: Text('Ảnh ${index + 1} · ${photos[index].name}'),
                      ),
                      body: InteractiveViewer(
                        child: Center(
                          child: Image.memory(
                            photos[index].bytes,
                            fit: BoxFit.contain,
                            errorBuilder: (_, error, stack) => const Center(
                              child: Text(
                                'Không mở được ảnh. Hãy chọn ảnh khác.',
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Image.memory(
                    photos[index].bytes,
                    fit: BoxFit.cover,
                    cacheWidth: 480,
                    semanticLabel: 'Ảnh giao nhận ${index + 1}',
                    errorBuilder: (_, error, stack) =>
                        const Icon(Icons.broken_image_outlined),
                  ),
                ),
              ),
              if (onRemove != null)
                Positioned(
                  top: 0,
                  right: 0,
                  child: IconButton.filledTonal(
                    tooltip: 'Bỏ ảnh ${index + 1}',
                    onPressed: () => onRemove!(index),
                    icon: const Icon(Icons.close, size: 18),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
            ],
          ),
        ),
      ],
    ],
  );
}

class ReceiptPhotoGallery extends StatefulWidget {
  const ReceiptPhotoGallery({
    super.key,
    required this.api,
    required this.receiptId,
  });
  final PurchasesService api;
  final String receiptId;
  @override
  State<ReceiptPhotoGallery> createState() => _ReceiptPhotoGalleryState();
}

class _ReceiptPhotoGalleryState extends State<ReceiptPhotoGallery> {
  late Future<Json> _request = widget.api.receiptPhotos(widget.receiptId);
  void _reload() {
    final request = widget.api.receiptPhotos(widget.receiptId);
    setState(() {
      _request = request;
    });
  }

  @override
  void didUpdateWidget(ReceiptPhotoGallery oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.receiptId != widget.receiptId ||
        oldWidget.api != widget.api) {
      _request = widget.api.receiptPhotos(widget.receiptId);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Json>(
    future: _request,
    builder: (context, snapshot) {
      final photos = records(snapshot.data?['items']);
      return CommerceCard(
        title: 'Ảnh giao nhận${snapshot.hasData ? ' (${photos.length})' : ''}',
        children: [
          if (snapshot.connectionState == ConnectionState.waiting)
            const LinearProgressIndicator()
          else if (snapshot.hasError)
            ErrorNotice(errorLabel(snapshot.error!))
          else if (photos.isEmpty)
            const Text('Phiếu này chưa có ảnh giao nhận.')
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: .85,
              ),
              itemCount: photos.length,
              itemBuilder: (context, index) {
                final photo = photos[index], url = textOf(photos[index]['url']);
                return InkWell(
                  onTap: () => ImageViewer.show(
                    context,
                    index: index,
                    images: photos
                        .map(
                          (p) => ViewerImage(
                            id: textOf(p['id']),
                            url: p['url'] as String?,
                            caption:
                                '${textOf(p['name'])}\n${textOf(p['uploadedByName'])} · ${_savedAt(p['uploadedAt'])}',
                          ),
                        )
                        .toList(),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: url.isEmpty
                              ? const Icon(Icons.broken_image_outlined)
                              : Image.network(
                                  url,
                                  fit: BoxFit.cover,
                                  cacheWidth: 480,
                                  semanticLabel: textOf(photo['name']),
                                  errorBuilder: (_, error, stack) =>
                                      const Center(
                                        child: Text(
                                          'Không tải được ảnh.\nHãy tải lại.',
                                          textAlign: TextAlign.center,
                                        ),
                                      ),
                                ),
                        ),
                      ),
                      Text(
                        textOf(photo['name']),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${textOf(photo['uploadedByName'])} · ${_savedAt(photo['uploadedAt'])}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11),
                      ),
                    ],
                  ),
                );
              },
            ),
          TextButton.icon(
            onPressed: snapshot.connectionState == ConnectionState.waiting
                ? null
                : _reload,
            icon: const Icon(Icons.refresh),
            label: const Text('Tải lại ảnh'),
          ),
        ],
      );
    },
  );
}

String _savedAt(Object? value) {
  final time = DateTime.tryParse(textOf(value));
  return time == null
      ? 'Chưa rõ giờ lưu'
      : 'Lưu ${DateFormat('dd/MM/yyyy HH:mm').format(time.toUtc().add(const Duration(hours: 7)))} (VN)';
}
