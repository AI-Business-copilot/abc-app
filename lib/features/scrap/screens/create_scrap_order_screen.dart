import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/core/widgets/product_image_thumb.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';
import 'package:abc_app/features/products/screens/barcode_scanner_screen.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';
import 'package:abc_app/features/scrap/screens/scrap_detail_screen.dart';
import 'package:abc_app/features/scrap/services/lot_label_qr.dart';
import 'package:abc_app/features/scrap/services/scrap_upload_service.dart';
import 'package:abc_app/features/scrap/widgets/disposal_fields.dart';

/// F08 — the staff raises a scrap order for a quarantined lot.
///
/// The evidence photos (1 to 10) are sent with the create request and cannot be added
/// or removed afterwards.
class CreateScrapOrderScreen extends StatefulWidget {
  const CreateScrapOrderScreen({
    super.key,
    required this.lotItem,
    this.scope,
    this.quantity,
  });

  final LotItem lotItem;
  final ScrapScope? scope;
  final int? quantity;

  @override
  State<CreateScrapOrderScreen> createState() => _CreateScrapOrderScreenState();
}

class _CreateScrapOrderScreenState extends State<CreateScrapOrderScreen> {
  final _uploadService = ScrapUploadService();
  final _lotsService = LotsService();
  final _picker = ImagePicker();

  ScrapCauseCode? _causeCode;
  DisposalMethod? _disposalMethod;
  String _causeDetail = '';
  final _quantityController = TextEditingController();
  final List<XFile> _photos = [];
  bool _isSaving = false;
  String? _error;
  /// The code of the label the staff scanned, once it matched this lot item.
  String? _scannedCode;
  /// The message shown when the scanned label belongs to another lot.
  String? _scanError;
  bool _isCheckingScan = false;

  @override
  void initState() {
    super.initState();
    _quantityController.text = widget.quantity?.toString() ??
        (_damagedPool > 0 ? '$_damagedPool' : '1');
  }

  /// One partial order takes exactly one source. When the audit found broken units, the quantity is
  /// those broken units; otherwise the damage causes take units still on the shelf. OLD_STOCK
  /// always takes the units on the shelf.
  int get _damagedPool => widget.lotItem.damagedFromAuditAvailable;

  bool get _fromAudit =>
      _causeCode != ScrapCauseCode.oldStock && _damagedPool > 0;

  String get _stockTypeLabel {
    if (widget.lotItem.isExpired) return 'Hết hạn';
    if (_causeCode == ScrapCauseCode.oldStock) return 'Hàng tồn kho cũ';
    if (_fromAudit) return 'Hàng hỏng từ kiểm kê';
    return 'Hàng hỏng';
  }

  int get _pool => _fromAudit ? _damagedPool : widget.lotItem.onHand;

  /// The most units an expired order may cover: the whole stock plus the units already held.
  int get _expiredMax => widget.lotItem.totalStock + widget.lotItem.held;

  /// The causes that cannot be picked for this lot, with the reason shown next to them. The
  /// list stays complete so the staff sees every reason; the closed ones are greyed out.
  Map<ScrapCauseCode, String> get _disabledCauseReasons {
    final lot = widget.lotItem;
    if (lot.isExpired) {
      // An expired lot is scrapped whole, so only the expiry explains the loss.
      return {
        ScrapCauseCode.oldStock: 'lô hàng đã hết hạn',
        ScrapCauseCode.damaged: 'lô hàng đã hết hạn',
      };
    }
    return {
      ScrapCauseCode.expired: 'lô hàng chưa hết hạn',
      if (lot.onHand <= 0) ScrapCauseCode.oldStock: 'lô không còn hàng đang bán được',
    };
  }

  /// The cause changes the pool of units the order may take, but never the number already typed:
  /// the staff keeps their count and is told the new ceiling instead of losing it.
  void _onCauseChanged(ScrapCauseCode? value) {
    setState(() => _causeCode = value);
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    final remaining = maxScrapImages - _photos.length;
    if (remaining <= 0) {
      setState(() => _error = 'Mỗi phiếu có tối đa $maxScrapImages ảnh.');
      return;
    }
    try {
      final List<XFile> picked;
      if (source == ImageSource.gallery) {
        picked = await _picker.pickMultiImage(
          imageQuality: 85,
          maxWidth: 1600,
          limit: remaining,
        );
      } else {
        final shot = await _picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
          maxWidth: 1600,
        );
        picked = shot == null ? const <XFile>[] : [shot];
      }
      if (picked.isEmpty || !mounted) return;

      // One bad file refuses the whole pick, so an order never carries a half-accepted batch.
      String? problem;
      for (final photo in picked.take(remaining)) {
        final bytes = await File(photo.path).readAsBytes();
        final name = photo.name;
        if (!hasSupportedImageSignature(bytes)) {
          problem = 'Ảnh "$name" không hợp lệ. Chỉ chấp nhận JPEG, PNG hoặc WebP.';
          break;
        }
        if (bytes.length > maxScrapImageBytes) {
          problem = 'Ảnh "$name" lớn hơn 5 MB. Hãy chọn ảnh nhỏ hơn.';
          break;
        }
      }
      if (!mounted) return;
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
      setState(() {
        _photos.addAll(picked.take(remaining));
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không mở được máy ảnh hoặc thư viện ảnh.');
    }
  }

  void _showPhotoOptions() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Chụp ảnh'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pick(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Chọn từ thư viện'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pick(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Scans the label of the lot and checks it against the lot of this order.
  ///
  /// The label holds the code of one lot item, so a scan tells the employee whether the goods in
  /// front of them are the goods this order scraps. A label of another lot does not raise the
  /// order: it stops it, so a wrong label cannot be filed as this lot.
  Future<void> _scanLotLabel() async {
    final source = await showLotLabelSourceSheet(context);
    if (source == null || !mounted) return;

    String? code;
    if (source == LotLabelSource.camera) {
      code = await Navigator.of(context).push<String>(
        MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
      );
    } else {
      try {
        code = await pickLotLabelQrFromGallery();
      } catch (e) {
        if (!mounted) return;
        setState(() {
          _scannedCode = null;
          _scanError = apiErrorMessage(e);
        });
        return;
      }
    }
    if (code == null || code.trim().isEmpty || !mounted) return;
    final scannedCode = code.trim();

    setState(() {
      _isCheckingScan = true;
      _scanError = null;
    });
    try {
      final scanned = await _lotsService.findLotItemByBarcode(scannedCode);
      if (!mounted) return;
      if (scanned == null) {
        setState(() {
          _scannedCode = null;
          _scanError = 'Không tìm thấy lô hàng với mã tem này.';
        });
        return;
      }
      if (scanned.lotItemId != widget.lotItem.id) {
        setState(() {
          _scannedCode = null;
          _scanError =
              'Tem này thuộc lô ${scanned.lotNumber} (${scanned.sku}), không phải lô đang tạo phiếu ${widget.lotItem.lotNumber} (${widget.lotItem.variant.sku}). Vui lòng quét đúng tem.';
        });
        return;
      }
      setState(() => _scannedCode = scannedCode);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scannedCode = null;
        _scanError = apiErrorMessage(e);
      });
    } finally {
      if (mounted) setState(() => _isCheckingScan = false);
    }
  }

  Future<void> _submit() async {
    final lot = widget.lotItem;
    if (lot.scrapOrderBlocksNew || lot.totalStock <= 0 || lot.dbStatus == 'SCRAPPED') {
      setState(() => _error = 'Lô không còn tồn kho hoặc đang có phiếu chờ duyệt.');
      return;
    }
    if (_causeCode != null && _disabledCauseReasons.containsKey(_causeCode)) {
      setState(() => _error = 'Nguyên nhân đã chọn không áp dụng cho lô này: ${_disabledCauseReasons[_causeCode]}.');
      return;
    }
    final disposal = DisposalValidation(
      causeCode: _causeCode,
      disposalMethod: _disposalMethod,
      causeDetail: _causeDetail,
    );
    final disposalError = disposal.error;
    if (disposalError != null) {
      setState(() => _error = disposalError);
      return;
    }
    // Same order as web: photos and the scanned label are checked before the quantity,
    // so the first error the staff sees is the same on both clients.
    if (_photos.isEmpty) {
      setState(() => _error = 'Vui lòng thêm ít nhất một ảnh bằng chứng.');
      return;
    }
    if (_scannedCode == null) {
      setState(() => _error = 'Vui lòng quét tem lô trước khi tạo phiếu.');
      return;
    }
    final expired = widget.lotItem.isExpired;
    final scope = widget.scope ?? (expired ? ScrapScope.lotExpired :
        (_causeCode == ScrapCauseCode.oldStock ? ScrapScope.sellableUnits : ScrapScope.defectiveUnits));
    final parsedQuantity = int.tryParse(_quantityController.text.trim());
    if (!expired && (parsedQuantity == null || parsedQuantity <= 0)) {
      setState(() => _error = 'Số lượng hủy phải là số nguyên lớn hơn 0.');
      return;
    }
    final pool = _pool;
    if (!expired && parsedQuantity! > pool) {
          setState(() => _error = _fromAudit
              ? 'Lô này chỉ có $_damagedPool đơn vị hàng lỗi từ kiểm kê, nên không thể hủy $parsedQuantity đơn vị.'
              : 'Lô này chỉ còn ${widget.lotItem.onHand} đơn vị đang bán được, nên không thể hủy $parsedQuantity đơn vị.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final created = await _uploadService.createScrapOrder(
        lotItemId: widget.lotItem.id,
        causeCode: _causeCode!,
        disposalMethod: _disposalMethod!,
        scannedBarcode: _scannedCode,
        scope: scope,
        quantity: expired ? null : parsedQuantity,
        causeDetail: _causeDetail,
        images: _photos.map((photo) => File(photo.path)).toList(),
      );
      if (!mounted) return;
      // The new order opens on its own page so the staff can check it right away.
      await Navigator.of(context).pushReplacement<void, void>(
        MaterialPageRoute(builder: (_) => ScrapDetailScreen(scrapOrderId: created.id)),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lot = widget.lotItem;
    final previousOrder = lot.scrapOrder;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Tạo phiếu hủy hàng'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) MessageBanner(message: _error!, isError: true),
            // A pending order still blocks a new one, a settled order does not.
            if (previousOrder != null && lot.scrapOrderBlocksNew)
              MessageBanner(
                message:
                    'Lô này đã có phiếu hủy ${previousOrder.scrapCode} (${previousOrder.statusLabel}) đang chờ duyệt, nên chưa thể tạo phiếu mới.',
                isError: true,
              ),
            if (previousOrder != null && !lot.scrapOrderBlocksNew)
              MessageBanner(
                message:
                    'Phiếu hủy trước ${previousOrder.scrapCode} đã bị xử lý (${previousOrder.statusLabel}). Lô hàng vẫn đang được cách ly, và bạn có thể tạo một phiếu hủy mới.',
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                ProductImageThumb(imageUrl: lot.variant.imageUrl, size: 48),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${lot.variant.productName} · ${lot.variant.sku} · lô ${lot.lotNumber}',
                        style: const TextStyle(fontSize: 13, color: AppTheme.muted),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        lot.isExpired ? 'Lô hết hạn sẽ được cách ly toàn bộ.' : 'Chỉ số lượng trên phiếu được giữ lại; phần còn lại vẫn bán được.',
                        style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // The staff scans the label of the lot before the order is written.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Tem lô',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _isSaving || _isCheckingScan ? null : _scanLotLabel,
                        icon: _isCheckingScan
                            ? const SizedBox(
                                height: 14,
                                width: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.qr_code_scanner_rounded, size: 18),
                        label: Text(_scannedCode == null ? 'Quét tem lot' : 'Quét lại'),
                      ),
                    ],
                  ),
                  Text(
                    _scannedCode != null
                        ? 'Đã quét đúng tem: $_scannedCode · ${lot.variant.sku} · lô ${lot.lotNumber}'
                        : 'Quét tem của lô ${lot.lotNumber} hoặc chọn ảnh tem từ thư viện để xác nhận đúng hàng trước khi tạo phiếu.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: _scannedCode != null ? AppTheme.success : AppTheme.muted,
                    ),
                  ),
                  if (_scanError != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _scanError!,
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.danger),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            // The order always covers the whole stock of the lot item: the server reads the
            // balance, so no quantity is asked for here.
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      text: 'Loại hàng hủy: ',
                      style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
                      children: [
                        TextSpan(
                          text: _stockTypeLabel,
                          style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.primary),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lot.isExpired
                        ? 'Số lượng hủy'
                        : _fromAudit
                            ? 'Số hàng lỗi từ kiểm kê cần hủy'
                            : 'Số hàng đang bán được cần hủy',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lot.isExpired
                        ? 'Toàn bộ tồn của lô ($_expiredMax) đã hết hạn.'
                        : _fromAudit
                            ? 'Chỉ hủy hàng lỗi từ kiểm kê trong lô này (tối đa $_damagedPool). Không trừ vào ${lot.onHand} hàng đang bán được.'
                            : 'Chỉ hủy hàng đang bán được (tối đa ${lot.onHand}).${_damagedPool > 0 ? ' Lô còn $_damagedPool hàng lỗi từ kiểm kê; muốn hủy chúng thì lập phiếu riêng.' : ''}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            DisposalFields(
              causeCode: _causeCode,
              // The full list is shown: the causes this lot is closed for are greyed out with
              // their reason instead of disappearing.
              allowedCauseCodes: ScrapCauseCode.selectable,
              disabledCauseReasons: _disabledCauseReasons,
              disabled: _isSaving,
              disposalMethod: _disposalMethod,
              onCauseCodeChanged: _onCauseChanged,
              onDisposalMethodChanged: (value) => setState(() => _disposalMethod = value),
              causeDetail: _causeDetail,
              onCauseDetailChanged: (value) => setState(() => _causeDetail = value),
            ),
            if (!widget.lotItem.isExpired) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _quantityController,
                enabled: !_isSaving,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Số lượng hủy',
                  hintText: 'Tối đa $_pool',
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Ảnh bằng chứng',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ),
                // The long format hint is clipped on a narrow phone instead of pushing the row.
                Flexible(
                  child: Text(
                    '${_photos.length}/$maxScrapImages ảnh • JPEG, PNG, WebP • tối đa 5 MB',
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _photos.length >= maxScrapImages ? null : _showPhotoOptions,
              icon: const Icon(Icons.add_a_photo_rounded, size: 18),
              label: const Text('Thêm ảnh'),
            ),
            if (_photos.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 110,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _photos.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final photo = _photos[index];
                    return Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.file(
                            File(photo.path),
                            width: 110,
                            height: 110,
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 2,
                          right: 2,
                          child: GestureDetector(
                            onTap: _isSaving ? null : () => setState(() => _photos.removeAt(index)),
                            child: const CircleAvatar(
                              radius: 12,
                              backgroundColor: Colors.black54,
                              child: Icon(Icons.close_rounded, size: 15, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 24),
            Row(
              children: [
                const Spacer(),
                OutlinedButton(
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Hủy'),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _isSaving ? null : _submit,
                  child: _isSaving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Tạo phiếu'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
