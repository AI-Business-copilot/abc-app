import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';
import 'package:abc_app/features/products/screens/barcode_scanner_screen.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';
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
  String _disposalLocation = '';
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
    _quantityController.text = widget.quantity?.toString() ?? '';
  }

  @override
  void dispose() {
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _pick(ImageSource source) async {
    if (_photos.length >= maxScrapImages) {
      setState(() => _error = 'Mỗi phiếu có tối đa $maxScrapImages ảnh.');
      return;
    }
    try {
      final picked = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1600,
      );
      if (picked == null || !mounted) return;

      final bytes = await File(picked.path).readAsBytes();
      final validSignature = _hasSupportedSignature(bytes);
      if (!validSignature) {
        setState(() => _error = 'Ảnh không hợp lệ. Chỉ chấp nhận JPEG, PNG hoặc WebP.');
        return;
      }
      final size = bytes.length;
      if (size > maxScrapImageBytes) {
        setState(() => _error = 'Ảnh lớn hơn 5 MB. Hãy chọn ảnh nhỏ hơn.');
        return;
      }

      setState(() {
        _photos.add(picked);
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Không mở được máy ảnh hoặc thư viện ảnh.');
    }
  }

  bool _hasSupportedSignature(List<int> bytes) {
    final jpeg = bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;
    final png = bytes.length >= 8 && bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4e && bytes[3] == 0x47 && bytes[4] == 0x0d && bytes[5] == 0x0a && bytes[6] == 0x1a && bytes[7] == 0x0a;
    final webp = bytes.length >= 12 && String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' && String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
    return jpeg || png || webp;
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
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;

    setState(() {
      _isCheckingScan = true;
      _scanError = null;
    });
    try {
      final scanned = await _lotsService.findLotItemByBarcode(code);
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
              'Tem này thuộc lô ${scanned.lotNumber} (${scanned.sku}), không phải lô đang tạo phiếu (${widget.lotItem.lotNumber}). Vui lòng quét đúng tem.';
        });
        return;
      }
      setState(() => _scannedCode = code.trim());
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
    final disposal = DisposalValidation(
      causeCode: _causeCode,
      disposalMethod: _disposalMethod,
      disposalLocation: _disposalLocation,
    );
    final disposalError = disposal.error;
    if (disposalError != null) {
      setState(() => _error = disposalError);
      return;
    }
    if (_causeCode?.needsDetail == true && _causeDetail.trim().isEmpty) {
      setState(() => _error = 'Vui lòng nhập chi tiết lý do hư hỏng.');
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
    final pool = _causeCode == ScrapCauseCode.oldStock ? lot.onHand : lot.totalStock;
    if (!expired && parsedQuantity! > pool) {
      setState(() => _error = 'Số lượng hủy không được vượt quá $pool đơn vị.');
      return;
    }
    if (_photos.isEmpty) {
      setState(() => _error = 'Vui lòng thêm ít nhất một ảnh bằng chứng.');
      return;
    }
    if (_scannedCode == null) {
      setState(() => _error = 'Vui lòng quét tem lô trước khi tạo phiếu.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await _uploadService.createScrapOrder(
        lotItemId: widget.lotItem.id,
        causeCode: _causeCode!,
        disposalMethod: _disposalMethod!,
        disposalLocation: _disposalLocation.trim(),
        scannedBarcode: _scannedCode,
        scope: scope,
        quantity: expired ? null : parsedQuantity,
        causeDetail: _causeDetail,
        images: _photos.map((photo) => File(photo.path)).toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã tạo phiếu hủy hàng')),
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
            Text(
              '${lot.variant.productName} · ${lot.variant.sku} · lô ${lot.lotNumber}',
              style: const TextStyle(fontSize: 13, color: AppTheme.muted),
            ),
            const SizedBox(height: 6),
            Text(
              lot.isExpired ? 'Lô hết hạn sẽ được cách ly toàn bộ.' : 'Chỉ số lượng trên phiếu được giữ lại; phần còn lại vẫn bán được.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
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
                      const Text(
                        'Tem lô',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primary,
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
                        : 'Quét tem của lô ${lot.lotNumber} để xác nhận đúng hàng trước khi tạo phiếu.',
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
                  const Text(
                    'Số lượng hủy',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    lot.isExpired
                        ? 'Toàn bộ tồn của lô (${lot.totalStock}) đã hết hạn.'
                        : 'Hàng lỗi: tối đa ${lot.totalStock} đơn vị (gồm ${lot.damaged} hàng lỗi và ${lot.onHand} trên kệ). Hàng tồn lâu ngày: tối đa ${lot.onHand} đơn vị đang bán được.',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            DisposalFields(
              causeCode: _causeCode,
              allowedCauseCodes: lot.isExpired
                  ? ScrapScope.lotExpired.causes
                  : widget.scope?.causes.where((cause) => cause != ScrapCauseCode.expired && (cause != ScrapCauseCode.oldStock || lot.onHand > 0)).toList() ?? [ScrapCauseCode.damaged, ScrapCauseCode.qualityFail, if (lot.onHand > 0) ScrapCauseCode.oldStock],
              disposalMethod: _disposalMethod,
              disposalLocation: _disposalLocation,
              onCauseCodeChanged: (value) => setState(() => _causeCode = value),
              onDisposalMethodChanged: (value) => setState(() => _disposalMethod = value),
              onDisposalLocationChanged: (value) => setState(() => _disposalLocation = value),
              causeDetail: _causeDetail,
              onCauseDetailChanged: (value) => setState(() => _causeDetail = value),
            ),
            if (!widget.lotItem.isExpired) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _quantityController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Số lượng hủy *',
                  hintText: 'Tối đa ${widget.lotItem.totalStock}',
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Ảnh bằng chứng',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                ),
                Text(
                  '${_photos.length}/$maxScrapImages ảnh • JPEG, PNG, WebP • tối đa 5 MB',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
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
                            onTap: () => setState(() => _photos.removeAt(index)),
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
