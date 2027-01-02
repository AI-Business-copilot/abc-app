import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/commerce/widgets/shift_panel.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipt_detail_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';
import '../../auth/services/auth_service.dart';
import '../../commerce/widgets/actual_time_field.dart';
import '../models/receipt_evidence_photo.dart';
import '../services/receipt_photo_source.dart';
import '../widgets/receipt_photos.dart';

class ReceiveOrderScreen extends StatefulWidget {
  const ReceiveOrderScreen({
    super.key,
    required this.api,
    required this.order,
    this.photoSource,
  });
  final PurchasesService api;
  final Json order;
  final ReceiptPhotoSource? photoSource;
  @override
  State<ReceiveOrderScreen> createState() => _ReceiveOrderScreenState();
}

class _ReceiveRow {
  _ReceiveRow(this.item)
    : qty = TextEditingController(text: '0'),
      price = TextEditingController(text: textOf(item['unitPrice']));
  final Json item;
  final TextEditingController qty,
      price,
      lot = TextEditingController(),
      expiry = TextEditingController(),
      manufacturing = TextEditingController();
  void dispose() {
    for (final c in [qty, price, lot, expiry, manufacturing]) {
      c.dispose();
    }
  }

  ReceiveLine get input => ReceiveLine(
    poItemId: textOf(item['id']),
    qty: qty.text,
    price: price.text,
    lot: lot.text,
    expiration: expiry.text,
    manufacturing: manufacturing.text,
  );
}

class _ReceiveOrderScreenState extends State<ReceiveOrderScreen>
    with CommerceActions {
  final _code = TextEditingController(text: documentCode('PR')),
      _paid = TextEditingController(text: '0'),
      _delivery = TextEditingController(),
      _note = TextEditingController();
  DateTime _receivedAt = DateTime.now();
  final List<_ReceiveRow> _lines = [];
  final List<ReceiptEvidencePhoto> _photos = [];
  late final _photoSource = widget.photoSource ?? ReceiptPhotoSource();
  bool get _mustPayNow => widget.order['paymentPolicy'] == 'FULL_ON_RECEIPT';
  String get _effectivePaid => !AuthService.isOwner
      ? '0'
      : _mustPayNow
      ? _receivedTotal.toString()
      : _paid.text;
  Money get _receivedTotal {
    try {
      return _lines.fold(Money.zero, (sum, row) {
        final quantity = int.tryParse(row.qty.text) ?? 0;
        return quantity <= 0
            ? sum
            : sum + Money.parse(row.price.text).times(quantity);
      });
    } on FormatException {
      return Money.zero;
    }
  }

  Future<void> _pickPhotos(bool camera) async {
    await act(() async {
      final added = await _photoSource.pick(
        camera: camera,
        limit: maxReceiptPhotos - _photos.length,
      );
      if (_photos.length + added.length > maxReceiptPhotos) {
        throw const FormatException(
          'Mỗi phiếu nhận được đính kèm tối đa 10 ảnh.',
        );
      }
      if (mounted) setState(() => _photos.addAll(added));
    });
  }

  Json? _draft;
  bool _uncertain = false;
  @override
  void initState() {
    super.initState();
    for (final item in records(
      widget.order['purchaseOrderItems'],
    ).where((i) => (i['remainingQty'] as num) > 0)) {
      _lines.add(_ReceiveRow(item));
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _paid.dispose();
    _delivery.dispose();
    _note.dispose();
    for (final row in _lines) {
      row.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext viewContext) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text('Nhận hàng · ${widget.order['poCode']}')),
      body: widget.order['paymentPolicyAvailable'] == false
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Cửa hàng đang chờ cập nhật dữ liệu thanh toán. Hãy tải lại đơn sau khi cập nhật.',
                ),
              ),
            )
          : _mustPayNow && !AuthService.isOwner
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Đơn yêu cầu trả đủ khi nhận. Chủ cửa hàng cần đối chiếu, nhận hàng và xác nhận khoản chi trong cùng phiếu.',
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                ErrorNotice(actionError),
                if (_uncertain) ...[
                  Text(
                    'Chưa xác định được kết quả nhận hàng. Tra mã ${_code.text} trong danh sách phiếu trước khi thử lại.',
                  ),
                  TextButton(
                    onPressed: () async {
                      await act(() async {
                        final page = await widget.api.receipts({
                          'search': _code.text,
                          'poId': widget.order['id'],
                          'pageSize': 100,
                        });
                        final matches = page.items.where(
                          (r) => r['receiptCode'] == _code.text,
                        );
                        if (matches.isEmpty) {
                          if (mounted) {
                            setState(() {
                              _uncertain = false;
                              _draft = null;
                              actionError =
                                  'Chưa tìm thấy phiếu. Kiểm tra lại đơn và kho trước khi lập lại.';
                            });
                          }
                        } else if (mounted) {
                          await openCommerce(
                            context,
                            PurchaseReceiptDetail(
                              api: widget.api,
                              id: textOf(matches.first['id']),
                            ),
                          );
                          if (mounted) Navigator.pop(context, true);
                        }
                      });
                    },
                    child: const Text('Tra cứu kết quả theo mã phiếu'),
                  ),
                ],
                if (_draft == null)
                  AbsorbPointer(
                    absorbing: busy || _uncertain,
                    child: Column(
                      children: [
                        ActualTimeField(
                          label: 'Thời điểm thực nhận',
                          value: _receivedAt,
                          onChanged: (v) => setState(() => _receivedAt = v),
                        ),
                        CommerceField(
                          _delivery,
                          'Mã phiếu giao hàng / Người giao',
                          maxLength: 255,
                        ),
                        CommerceField(
                          _note,
                          'Ghi chú giao nhận (tùy chọn)',
                          maxLength: 1000,
                        ),
                        ReceiptSelectedPhotos(
                          photos: _photos,
                          onCamera: () => _pickPhotos(true),
                          onGallery: () => _pickPhotos(false),
                          onRemove: (index) =>
                              setState(() => _photos.removeAt(index)),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() {
                            for (final row in _lines) {
                              row.qty.text = textOf(row.item['remainingQty']);
                            }
                          }),
                          icon: const Icon(Icons.done_all),
                          label: const Text('Điền đủ số lượng còn lại'),
                        ),
                        for (final row in _lines)
                          CommerceCard(
                            title: variantLabel(row.item),
                            children: [
                              Text('Còn thiếu ${row.item['remainingQty']}'),
                              CommerceField(
                                row.qty,
                                'Số thực nhận (0 nếu chưa giao)',
                                onChanged: (_) => setState(() {}),
                              ),
                              CommerceField(
                                row.price,
                                'Giá nhận thực tế',
                                money: true,
                                readOnly: !AuthService.isOwner,
                                onChanged: (_) => setState(() {}),
                              ),
                              if (object(
                                    object(row.item['variant'])['template'],
                                  )['hasLotTracking'] ==
                                  true) ...[
                                CommerceField(row.lot, 'Số lô', maxLength: 100),
                                DateField(row.expiry, 'Hạn sử dụng'),
                                DateField(
                                  row.manufacturing,
                                  'Ngày sản xuất (tùy chọn)',
                                ),
                                TextButton.icon(
                                  onPressed: () => setState(
                                    () => _lines.insert(
                                      _lines.indexOf(row) + 1,
                                      _ReceiveRow(row.item),
                                    ),
                                  ),
                                  icon: const Icon(Icons.call_split),
                                  label: const Text('Thêm lô cho SKU này'),
                                ),
                              ],
                              TextButton(
                                onPressed: () => setState(() {
                                  _lines.remove(row);
                                  row.dispose();
                                }),
                                child: const Text('Bỏ dòng'),
                              ),
                            ],
                          ),
                        if (AuthService.isOwner && !_mustPayNow)
                          CommerceField(
                            _paid,
                            'Trả NCC ngay (để 0 nếu trả sau)',
                            money: true,
                            onChanged: (_) => setState(() {}),
                          ),
                        if ((num.tryParse(_effectivePaid) ?? 0) > 0)
                          ShiftPanel(service: widget.api, domain: 'purchases'),
                        FilledButton(
                          onPressed: () => act(() async {
                            final body = buildReceiptPayload(
                              widget.order,
                              _code.text,
                              _effectivePaid,
                              _lines.map((l) => l.input).toList(),
                            );
                            if (_delivery.text.trim().isEmpty &&
                                _photos.isEmpty) {
                              throw const FormatException(
                                'Đính kèm ảnh giao nhận hoặc nhập mã phiếu giao hàng / người giao.',
                              );
                            }
                            if (_receivedAt.isAfter(DateTime.now())) {
                              throw const FormatException(
                                'Thời điểm nhận không được ở tương lai.',
                              );
                            }
                            body.addAll({
                              'receivedAt': _receivedAt
                                  .toUtc()
                                  .toIso8601String(),
                              'deliveryReference': _delivery.text.trim().isEmpty
                                  ? null
                                  : _delivery.text.trim(),
                              'deliveryNote': _note.text.trim(),
                              'photoManifest': _photos
                                  .map((photo) => photo.manifest)
                                  .toList(),
                            });
                            final draft = await widget.api.previewReceipt(
                              textOf(widget.order['id']),
                              body,
                            );
                            if (mounted) setState(() => _draft = draft);
                          }),
                          child: const Text('Xem trước phiếu nhận'),
                        ),
                      ],
                    ),
                  ),
                if (_draft != null)
                  CommerceCard(
                    title: 'Kiểm tra phiếu nhận trước khi nhập kho',
                    children: [
                      InfoRow('Mã phiếu', _code.text),
                      InfoRow('Tiền hàng', moneyLabel(_draft!['totalAmount'])),
                      InfoRow(
                        'Trả ngay',
                        moneyLabel(object(_draft!['receipt'])['paidAmount']),
                      ),
                      InfoRow('Còn nợ', moneyLabel(_draft!['debtAmount'])),
                      if (_delivery.text.trim().isNotEmpty)
                        InfoRow('Mã phiếu / Người giao', _delivery.text.trim()),
                      if (_photos.isNotEmpty)
                        ReceiptSelectedPhotos(photos: _photos),
                      for (final item in records(
                        object(_draft!['receipt'])['items'],
                      ))
                        InfoRow(
                          'Nhận ${item['receivedQty']} · ${item['lotNumber'] ?? ''}',
                          moneyLabel(item['actualCost']),
                        ),
                      TextButton(
                        onPressed: busy || _uncertain
                            ? null
                            : () => setState(() => _draft = null),
                        child: const Text('Quay lại kiểm đếm'),
                      ),
                      FilledButton(
                        onPressed: busy || _uncertain
                            ? null
                            : () => act(() async {
                                final expiry = DateTime.tryParse(
                                  textOf(_draft!['expiresAt']),
                                );
                                if (expiry == null ||
                                    !DateTime.now().isBefore(expiry)) {
                                  setState(() => _draft = null);
                                  throw const FormatException(
                                    'Bản nháp hết hạn. Hãy xem trước lại.',
                                  );
                                }
                                // No automatic retry: a disconnected confirmation may already have committed.
                                try {
                                  await widget.api.confirmReceipt(
                                    textOf(widget.order['id']),
                                    textOf(_draft!['draftToken']),
                                    photos: List.unmodifiable(_photos),
                                  );
                                } catch (_) {
                                  if (mounted) {
                                    setState(() => _uncertain = true);
                                  }
                                  rethrow;
                                }
                                if (mounted) Navigator.pop(context, true);
                              }),
                        child: Text(
                          AuthService.isOwner
                              ? 'Xác nhận nhập kho'
                              : 'Xác nhận số hàng thực nhận',
                        ),
                      ),
                    ],
                  ),
                if (busy) const LinearProgressIndicator(),
              ],
            ),
    ),
  );
}
