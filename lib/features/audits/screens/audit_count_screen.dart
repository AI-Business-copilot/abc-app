import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/core/widgets/product_image_thumb.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';
import 'package:abc_app/features/products/screens/barcode_scanner_screen.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// F07 — the counter for one audit row.
///
/// The lot was chosen by the owner and is fixed: the employee counts it and may correct its dates.
class AuditCountScreen extends StatefulWidget {
  const AuditCountScreen({
    super.key,
    required this.auditId,
    required this.itemId,
  });

  final String auditId;
  final String itemId;

  @override
  State<AuditCountScreen> createState() => _AuditCountScreenState();
}

class _AuditCountScreenState extends State<AuditCountScreen> {
  final _service = AuditsService();

  StockAuditItem? _item;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  final _countController = TextEditingController();
  final _damagedCountController = TextEditingController();
  final _reasonController = TextEditingController();
  bool _showReason = false;
  final _fixedLotNumberController = TextEditingController();
  final _picker = ImagePicker();
  /// The evidence photos of the broken goods, sent with the count.
  final List<XFile> _photos = [];
  String? _expirationDate;
  String? _manufacturingDate;
  int _systemQty = 0;

  /// True while the scanned label is being looked up.
  bool _isScanning = false;
  /// The message shown after a scan: null when nothing was scanned yet.
  String? _scanNotice;
  /// True when the scanned label does not belong to the row being counted.
  bool _scanMismatch = false;
  /// The lot item the scanned label points at. The count is only sent when this is the lot of
  /// the row, so a label of another lot can never be counted as this one.
  String? _scannedLotItemId;
  /// The code of the scanned label, so the employee sees what was read.
  String? _scannedBarcode;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _countController.dispose();
    _damagedCountController.dispose();
    _reasonController.dispose();
    _fixedLotNumberController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    // The owner never counts: the two counters count, the owner reviews and resolves.
    if (AuthService.isOwner) {
      setState(() {
        _error = 'Chủ cửa hàng không đếm hộ. Hãy giao dòng này cho nhân viên đếm.';
        _isLoading = false;
      });
      return;
    }
    // The server checks submit_item when the count is sent, so the form must not open without it:
    // counting without being able to submit would only lose the employee's work.
    if (!AuthService.hasPermission(AppPermissions.auditSubmitItem)) {
      setState(() {
        _error = 'Bạn không có quyền gửi duyệt số đếm kiểm kê.';
        _isLoading = false;
      });
      return;
    }
    try {
      final item = await _service.getAuditItem(widget.auditId, widget.itemId);
      if (!mounted) return;
      // Blind counting: the server only ever sends this employee their own count,
      // so the form must start from it and never from the other counter's number.
      final ownCount = item.counts.isEmpty ? null : item.counts.first;
      final ownQty = ownCount?.countedQty ?? item.countedQty;
      final ownReason = ownCount?.discrepancyReason ?? item.discrepancyReason;
      // A fresh row starts from the lot's own quantity so the employee only adjusts it.
      final isFreshRow = (ownReason == null || ownReason.isEmpty) && ownQty == 0;
      // A rejected row is counted again from scratch: the old number was refused by the owner,
      // so the box must go back to the lot's own quantity in the system.
      final wasRejected = item.rejectionReason != null && item.rejectionReason!.isNotEmpty;
      setState(() {
        _item = item;
        _systemQty = item.snapshotQty;
        _countController.text =
            '${wasRejected || isFreshRow ? item.snapshotQty : ownCount?.countedQty ?? item.countedQty}';
        _damagedCountController.text =
            '${wasRejected ? 0 : ownCount?.countedDamagedQty ?? item.countedDamagedQty}';
        // The old reason describes the count that was sent back, so it no longer fits the
        // number on screen; start the new count without it.
        _reasonController.text =
            wasRejected ? '' : ownCount?.discrepancyReason ?? item.discrepancyReason ?? '';
        _showReason = _reasonController.text.isNotEmpty;
        _fixedLotNumberController.text = item.lotNumber ?? '';
        _expirationDate = _toDayValue(item.expirationDate);
        _manufacturingDate = _toDayValue(item.manufacturingDate);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Takes a photo of the broken goods, or picks one from the gallery.
  Future<void> _pickPhoto(ImageSource source) async {
    if (_photos.length >= maxAuditImages) {
      setState(() => _error = 'Một lần đếm có tối đa $maxAuditImages ảnh.');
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
      final isJpeg = bytes.length >= 3 &&
          bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff;
      final isPng = bytes.length >= 8 &&
          bytes[0] == 0x89 && bytes[1] == 0x50 && bytes[2] == 0x4e &&
          bytes[3] == 0x47 && bytes[4] == 0x0d && bytes[5] == 0x0a &&
          bytes[6] == 0x1a && bytes[7] == 0x0a;
      final isWebp = bytes.length >= 12 &&
          String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
          String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP';
      if (!isJpeg && !isPng && !isWebp) {
        setState(() => _error = 'Chỉ chấp nhận ảnh JPEG, PNG hoặc WebP.');
        return;
      }

      final size = bytes.length;
      if (size > maxAuditImageBytes) {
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
                _pickPhoto(ImageSource.camera);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Chọn từ thư viện'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickPhoto(ImageSource.gallery);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// True when the entered dates are out of order: a manufacturing date after the expiry.
  bool get _dateOrderInvalid =>
      _expirationDate != null &&
      _manufacturingDate != null &&
      _manufacturingDate!.compareTo(_expirationDate!) > 0;

  /// True when the count may be sent.
  ///
  /// A row with a lot must have had its label scanned first, so a label of another lot can
  /// never be counted as this one. A row without a lot has nothing to compare, so it is free.
  /// The dates must also make sense: a manufacturing date after the expiry is never accepted.
  bool get _canSubmit {
    final item = _item;
    if (item == null) return false;
    if (_dateOrderInvalid) return false;
    if (item.lotItemId == null) return true;
    return _scannedLotItemId == item.lotItemId;
  }

  /// Scan the label of the goods and compare it with the row being counted.
  ///
  /// The label holds the code of one lot item, which is what an audit row points at. So a scan
  /// tells the employee whether the goods in front of them are the goods this row counts.
  ///
  /// A label of another lot does not stop the counting: the employee still counts and corrects
  /// the dates. It only stops the count from being sent, so a wrong label cannot be filed as
  /// this row.
  Future<void> _scanLotLabel() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const BarcodeScannerScreen()),
    );
    if (code == null || code.trim().isEmpty || !mounted) return;
    await _applyScannedCode(code);
  }

  /// Reads the label off a photo and checks it against the row being counted.
  ///
  /// The photo is read by the scanner itself, so no extra library is needed and the code is
  /// checked straight away, without the employee doing anything else.
  Future<void> _uploadLotImage() async {
    try {
      final picked = await _picker.pickImage(source: ImageSource.gallery);
      if (picked == null || !mounted) return;

      setState(() {
        _isScanning = true;
        _scanNotice = null;
        _error = null;
      });

      // The camera is not needed here: only the photo is read, so the scanner is not started.
      final controller = MobileScannerController(autoStart: false);
      try {
        final capture = await controller.analyzeImage(picked.path);
        final code = capture?.barcodes
            .map((barcode) => barcode.rawValue)
            .firstWhere(
              (value) => value != null && value.isNotEmpty,
              orElse: () => null,
            );
        if (!mounted) return;
        if (code == null) {
          setState(() {
            _scannedLotItemId = null;
            _scanMismatch = true;
            _scanNotice = 'Không nhận diện được mã lô trong ảnh này. '
                'Hãy chụp ảnh rõ hơn hoặc quét trực tiếp bằng camera.';
          });
          return;
        }
        await _applyScannedCode(code);
      } finally {
        await controller.dispose();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scannedLotItemId = null;
        _scanMismatch = true;
        _scanNotice = 'Không đọc được mã lô trong ảnh. Hãy thử ảnh khác hoặc quét bằng camera.';
      });
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  /// Looks a scanned code up and compares it with the row being counted.
  ///
  /// Both the camera and the photo end up here, so both are judged by the same rules.
  Future<void> _applyScannedCode(String rawCode) async {
    final item = _item;
    if (item == null) return;
    final code = rawCode.trim();

    setState(() {
      _isScanning = true;
      _scanNotice = null;
      _error = null;
    });

    try {
      final scanned = await _service.findLotItemByBarcode(code);
      if (!mounted) return;

      if (scanned == null) {
        setState(() {
          _scannedBarcode = code.trim();
          _scannedLotItemId = null;
          _scanMismatch = true;
          _scanNotice = 'Không tìm thấy lô hàng với mã "$code".';
        });
        return;
      }

      if (scanned.isBlocked) {
        setState(() {
          _scannedBarcode = scanned.barcode ?? code.trim();
          _scannedLotItemId = null;
          _scanMismatch = true;
          _scanNotice = scanned.isScrapped
              ? 'Lô hàng này đã bị hủy nên không thể kiểm kê.'
              : scanned.isQuarantined
                  ? 'Lô hàng này đang cách ly nên không thể kiểm kê.'
                  : 'Lô hàng này đang có phiếu hủy chờ duyệt nên không thể kiểm kê.';
        });
        return;
      }

      if (scanned.lotItemId == item.lotItemId) {
        setState(() {
          _scannedBarcode = scanned.barcode ?? code.trim();
          _scannedLotItemId = scanned.lotItemId;
          _scanMismatch = false;
          _scanNotice = 'Đúng tem: ${scanned.sku} • Lô ${scanned.lotNumber}';
        });
        return;
      }

      // A row without a lot has nothing to compare the label with, so the label is only read
      // for information and the count is not held back.
      if (item.lotItemId == null) {
        setState(() {
          _scannedBarcode = scanned.barcode ?? code.trim();
          _scannedLotItemId = null;
          _scanMismatch = false;
          _scanNotice = 'Tem: ${scanned.sku} • Lô ${scanned.lotNumber} • HSD ${formatDay(scanned.expirationDate)}. '
              'Dòng này chưa được gán lô nên không đối chiếu được.';
        });
        return;
      }

      // The label is a real lot of this shop, but not the lot this row counts. The two kinds of
      // mismatch are told apart: another SKU is the wrong goods, the same SKU in another batch
      // is the wrong lot, which is the one that mixes the stock up.
      setState(() {
        _scannedBarcode = scanned.barcode ?? code.trim();
        _scannedLotItemId = null;
        _scanMismatch = true;
        _scanNotice = scanned.variantId == item.variantId
            ? 'Cảnh báo: tem thuộc lô khác của cùng SKU này (Lô ${scanned.lotNumber}). '
                'Dùng tem của lô ${item.lotNumber}.'
            : 'Tem này thuộc SKU khác (${scanned.sku} • Lô ${scanned.lotNumber}). '
                'Dùng tem của dòng này: ${item.sku} • Lô ${item.lotNumber}.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _scannedLotItemId = null;
        _scanMismatch = true;
        _scanNotice = apiErrorMessage(e);
      });
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  Future<void> _saveAndSubmit() async {
    final item = _item;
    if (item == null) return;

    // Same order as web: the scanned label, the dates, the discrepancy reason, the photos,
    // then the numbers themselves.
    if (!_canSubmit) {
      setState(
        () => _error = 'Bạn chưa quét đúng tem của dòng này. '
            'Hãy quét tem có mã lô đúng với dòng đang đếm trước khi gửi.',
      );
      return;
    }
    if (_dateOrderInvalid) {
      setState(() => _error = 'Ngày sản xuất không được sau hạn sử dụng.');
      return;
    }
    final reason = _reasonController.text.trim();
    // The written reason is optional; photo evidence is still mandatory.
    // Every count is the evidence of the row, so it must carry at least one photo. The photos
    // are cleared after each save, so this always asks for a fresh one.
    if (_photos.isEmpty) {
      setState(() => _error = 'Bắt buộc có ít nhất một ảnh bằng chứng.');
      return;
    }

    final countedQty = int.tryParse(_countController.text.trim()) ?? -1;
    if (countedQty < 0) {
      setState(() => _error = 'Số lượng đếm phải là số lớn hơn hoặc bằng 0.');
      return;
    }
    // The broken goods are counted separately from the usable quantity; the total is derived.
    final countedDamagedQty = int.tryParse(_damagedCountController.text.trim()) ?? 0;
    if (countedDamagedQty < 0) {
      setState(() => _error = 'Số lượng hàng hỏng phải là số lớn hơn hoặc bằng 0.');
      return;
    }
    // Cosmetics always carry an expiry date, so the counter has to write it down.
    if (item.industryType == 'COSMETICS' && _expirationDate == null) {
      setState(() => _error = 'Mỹ phẩm bắt buộc nhập hạn sử dụng của lô.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      // Only the changed dates go out: the backend already ignores the ones that match, but
      // sending them anyway would mark the lot as "corrected" for nothing.
      final expiryChanged = _expirationDate != _toDayValue(item.lotExpirationDate);
      final mfgChanged = _manufacturingDate != _toDayValue(item.lotManufacturingDate);
      await _service.updateCount(
        widget.auditId,
        widget.itemId,
        countedQty: countedQty,
        countedDamagedQty: countedDamagedQty,
        discrepancyReason: reason.isEmpty ? null : reason,
        lotItemId: item.lotItemId,
        newLotExpirationDate: expiryChanged ? _expirationDate : null,
        newLotManufacturingDate: mfgChanged ? _manufacturingDate : null,
        images: _photos.map((photo) => File(photo.path)).toList(),
      );
      await _service.submitItem(widget.auditId, widget.itemId);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${item.sku} đã được gửi duyệt')),
      );
    } catch (e) {
      if (!mounted) return;
      final message = apiErrorStatus(e) == 409
          ? 'Không thể gửi: lô đã bị khóa, hủy, cách ly hoặc có phiếu hủy đang mở.'
          : apiErrorMessage(e);
      setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Đếm hàng'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                ),
              )
            : item == null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: MessageBanner(
                      message: _error ?? 'Không tìm thấy dòng kiểm kê.',
                      isError: true,
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null) MessageBanner(message: _error!, isError: true),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ProductImageThumb(imageUrl: item.imageUrl),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.productName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15,
                                          color: AppTheme.primary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        'SKU: ${item.sku}'
                                        '${item.attributeText.isEmpty ? '' : ' • ${item.attributeText}'}',
                                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                                      ),
                                      const SizedBox(height: 8),
                                      StatusBadge(
                                        label: item.itemStatus.label,
                                        color: item.itemStatus == AuditItemStatus.inProgress
                                            ? AppTheme.warning
                                            : AppTheme.accent,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (item.rejectionReason != null &&
                          item.rejectionReason!.isNotEmpty &&
                          item.itemStatus == AuditItemStatus.inProgress) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.dangerBg,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bị trả lại để đếm lại'
                                '${item.rejectedBy == null ? '' : ' bởi ${item.rejectedBy!.name}'}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.danger,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.rejectionReason!,
                                style: const TextStyle(fontSize: 12, color: AppTheme.danger),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      _buildFixedLotSection(item),
                      const SizedBox(height: 16),
                      _buildCounterSection(item),
                      const SizedBox(height: 16),
                      _buildReasonSection(),
                      const SizedBox(height: 16),
                      _buildPhotoSection(),
                      const SizedBox(height: 24),
                      if (item.itemStatus == AuditItemStatus.inProgress)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _isSaving
                                    ? null
                                    : () => Navigator.of(context).pop(false),
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                child: const Text('Hủy'),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 2,
                              child: ElevatedButton(
                                onPressed: _isSaving || _isScanning || !_canSubmit
                                    ? null
                                    : _saveAndSubmit,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.success,
                                  padding: const EdgeInsets.symmetric(vertical: 12),
                                ),
                                child: _isSaving
                                    ? const SizedBox(
                                        height: 18,
                                        width: 18,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Text('Gửi duyệt'),
                              ),
                            ),
                          ],
                        )
                      else
                        const MessageBanner(
                          message: 'Dòng kiểm kê không còn ở trạng thái đang thực hiện nên không thể sửa.',
                        ),
                      if (item.itemStatus == AuditItemStatus.inProgress &&
                          item.lotItemId != null &&
                          !_canSubmit)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Text(
                            'Phải quét đúng tem của dòng này trước khi gửi số đếm.',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.warning),
                            textAlign: TextAlign.center,
                          ),
                        ),
                    ],
                  ),
      ),
    );
  }

  Widget _buildFixedLotSection(StockAuditItem item) {
    final isFashion = item.industryType == 'FASHION';
    final isCosmetics = item.industryType == 'COSMETICS';
    final expiryChanged = _expirationDate != _toDayValue(item.lotExpirationDate);
    final mfgChanged = _manufacturingDate != _toDayValue(item.lotManufacturingDate);
    final dateOrderInvalid = _expirationDate != null &&
        _manufacturingDate != null &&
        _manufacturingDate!.compareTo(_expirationDate!) > 0;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _fixedLotNumberController,
            readOnly: true,
            enabled: false,
            style: const TextStyle(fontSize: 14),
            decoration: const InputDecoration(labelText: 'Số lô'),
          ),
          // F07: the label of the goods carries the code of one lot item, so a scan tells the
          // employee whether the goods in front of them are the goods this row counts.
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isScanning ? null : _scanLotLabel,
                  icon: _isScanning
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.qr_code_scanner_rounded, size: 18),
                  label: Text(_isScanning ? 'Đang tra cứu mã lô...' : 'Quét mã lô'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isScanning ? null : _uploadLotImage,
                  icon: const Icon(Icons.image_search_rounded, size: 18),
                  label: const Text('Tải ảnh tem'),
                ),
              ),
            ],
          ),
          if (_scanNotice != null) ...[
            const SizedBox(height: 8),
            MessageBanner(message: _scanNotice!, isError: _scanMismatch),
          ],
          if (_scannedBarcode != null) ...[
            const SizedBox(height: 4),
            Text(
              'Mã lô đã quét: $_scannedBarcode',
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
          ],
          if (item.shelfCell != null) ...[
            const SizedBox(height: 8),
            Text(
              'Ô kệ: ${item.shelfCell!.locationText}',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (!isFashion)
                Expanded(
                  child: _DateField(
                    label: isCosmetics ? 'Hạn sử dụng (bắt buộc)' : 'Hạn sử dụng (không bắt buộc)',
                    value: _expirationDate,
                    onChanged: (value) => setState(() => _expirationDate = value),
                  ),
                ),
              if (!isFashion) const SizedBox(width: 10),
              Expanded(
                child: _DateField(
                  label: 'Ngày sản xuất',
                  value: _manufacturingDate,
                  onChanged: (value) => setState(() => _manufacturingDate = value),
                ),
              ),
            ],
          ),
          if (isFashion)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Thời trang không cần nhập hạn sử dụng.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
            ),
          if (isCosmetics && _expirationDate == null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Mỹ phẩm bắt buộc nhập hạn sử dụng của lô.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.danger),
              ),
            ),
          if ((expiryChanged || mfgChanged) && !isFashion) ...[
            const SizedBox(height: 8),
            Text(
              'Hệ thống đang ghi: HSD ${formatDay(item.lotExpirationDate)} • NSX ${formatDay(item.lotManufacturingDate)}',
              style: const TextStyle(fontSize: 11, color: AppTheme.warning),
            ),
          ],
          if (dateOrderInvalid)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                'Ngày sản xuất không được sau hạn sử dụng.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.danger),
              ),
            ),
          const SizedBox(height: 8),
          const Text(
            'Lô đã được chủ cửa hàng chỉ định và không thể thay đổi. Bạn vẫn có thể sửa ngày của lô.',
            style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
          ),
          const SizedBox(height: 4),
          const Text(
            'Bỏ trống nếu sản phẩm không có hạn sử dụng (quần áo, phụ kiện). Mỹ phẩm thì nhập hạn sử dụng của lô.',
            style: TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }

  Widget _buildCounterSection(StockAuditItem item) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Số lượng hệ thống: $_systemQty',
            style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _countController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(labelText: 'Số lượng sử dụng được *'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline_rounded, color: AppTheme.muted),
                onPressed: () {
                  final current = int.tryParse(_countController.text.trim()) ?? 0;
                  _countController.text = '${current > 0 ? current - 1 : 0}';
                  setState(() {});
                },
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.muted),
                onPressed: () {
                  final current = int.tryParse(_countController.text.trim()) ?? 0;
                  _countController.text = '${current + 1}';
                  setState(() {});
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _damagedCountController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  decoration: const InputDecoration(labelText: 'Số lượng hàng hỏng'),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                icon: const Icon(Icons.remove_circle_outline_rounded, color: AppTheme.muted),
                onPressed: () {
                  final current = int.tryParse(_damagedCountController.text.trim()) ?? 0;
                  _damagedCountController.text = '${current > 0 ? current - 1 : 0}';
                  setState(() {});
                },
              ),
              IconButton(
                icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.muted),
                onPressed: () {
                  final current = int.tryParse(_damagedCountController.text.trim()) ?? 0;
                  _damagedCountController.text = '${current + 1}';
                  setState(() {});
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (int.tryParse(_countController.text.trim()) case final int diff?) ...[
            const SizedBox(height: 8),
            Text(
              'Chênh lệch: ${diff - _systemQty >= 0 ? '+' : ''}${diff - _systemQty}',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: diff - _systemQty == 0 ? AppTheme.success : AppTheme.danger,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The evidence photos of the count. At least one photo is required for every count.
  Widget _buildPhotoSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'Ảnh bằng chứng'),
                      TextSpan(
                        text: ' *',
                        style: TextStyle(color: AppTheme.danger),
                      ),
                    ],
                  ),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                ),
              ),
              // The long format hint is clipped on a narrow phone instead of pushing the row.
              Flexible(
                child: Text(
                  '${_photos.length}/$maxAuditImages ảnh • JPEG, PNG, WebP • tối đa 5 MB',
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Cần ít nhất một ảnh cho mỗi lần đếm.',
            style: TextStyle(fontSize: 11, color: AppTheme.warning),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isSaving || _photos.length >= maxAuditImages ? null : _showPhotoOptions,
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
        ],
      ),
    );
  }

  Widget _buildReasonSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!_showReason)
            OutlinedButton.icon(
              onPressed: () => setState(() => _showReason = true),
              icon: const Icon(Icons.note_add_rounded, size: 18),
              label: const Text('Thêm lý do'),
            )
          else ...[
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Lý do chênh lệch',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
                  ),
                ),
                IconButton(
                  onPressed: () => setState(() {
                    _reasonController.clear();
                    _showReason = false;
                  }),
                  icon: const Icon(Icons.close_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _reasonController,
              maxLines: 3,
              maxLength: 100,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Ví dụ: kệ B2 bị thiếu 2 sản phẩm, đã kiểm tra lại kỹ.',
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: value != null ? DateTime.tryParse(value!) ?? now : now,
          firstDate: DateTime(now.year - 10),
          lastDate: DateTime(now.year + 20),
        );
        if (picked == null) return;
        final text =
            '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
        onChanged(text);
      },
      child: InputDecorator(
        decoration: InputDecoration(labelText: label),
        child: Text(
          value == null ? 'Chọn ngày' : formatDay(DateTime.tryParse(value!)),
          style: const TextStyle(fontSize: 14),
        ),
      ),
    );
  }
}

String? _toDayValue(DateTime? value) {
  if (value == null) return null;
  final d = value.toLocal();
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
