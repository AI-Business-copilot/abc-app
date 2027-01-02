import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/remote_detail.dart';
import 'package:abc_app/features/purchases/screens/purchase_order_detail_screen.dart';
import 'package:abc_app/features/purchases/screens/supplier_payment_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/purchases/models/purchase_models.dart'
    show formatPurchaseDate;
import 'package:abc_app/features/purchases/models/purchase_receipt_models.dart';
import '../widgets/receipt_photos.dart';

class PurchaseReceiptDetail extends StatelessWidget {
  const PurchaseReceiptDetail({super.key, required this.api, required this.id});
  final PurchasesService api;
  final String id;
  @override
  Widget build(BuildContext context) => RemoteDetail(
    title: 'Chi tiết phiếu nhận',
    load: () => api.receipt(id),
    builder: (r, reload) => ListView(
      padding: const EdgeInsets.all(12),
      children: [
        CommerceCard(
          title: textOf(r['receiptCode']),
          children: [
            InfoRow('Nhà cung cấp', object(r['supplier'])['name']),
            InfoRow('Ngày nhận', r['receivedAt']),
            InfoRow('Trạng thái', statusLabel(r['status'])),
            InfoRow('Tổng tiền hàng', moneyLabel(r['totalAmount'])),
            if (canPurchaseFinance)
              InfoRow('Đã trả NCC', moneyLabel(r['paidAmount'])),
            OutlinedButton.icon(
              onPressed: () => openCommerce(
                context,
                PurchaseReceiptDetailScreen(
                  id: id,
                  code: textOf(r['receiptCode']),
                ),
              ),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Xem & in phiếu nhận'),
            ),
            if (canPurchaseFinance) InfoRow(
              'Còn phải trả sau giảm trừ',
              moneyLabel(r['payableAmount'] ?? r['debtAmount']),
            ),
            if (textOf(r['deliveryReference']).isNotEmpty)
              InfoRow('Mã phiếu / Người giao', r['deliveryReference']),
            if (textOf(r['deliveryNote']).trim().isNotEmpty)
              InfoRow('Ghi chú giao nhận', r['deliveryNote']),
            if (r['poId'] != null)
              TextButton(
                onPressed: () => openCommerce(
                  context,
                  PurchaseOrderDetail(api: api, id: textOf(r['poId'])),
                ),
                child: Text('Đơn mua ${object(r['po'])['poCode'] ?? ''}'),
              ),
            if (canPurchaseWrite &&
                AuthService.isOwner &&
                r['status'] == 'RECEIVED') ...[
              if (Money.parse(
                    r['payableAmount'] ?? r['debtAmount'],
                    wholeDigits: 12,
                  ).compareTo(Money.zero) >
                  0)
                FilledButton(
                  onPressed: () async {
                    await openCommerce(
                      context,
                      SupplierPaymentScreen(api: api, receipt: r),
                    );
                    if (context.mounted) reload();
                  },
                  child: const Text('Thanh toán thêm NCC'),
                ),
            ],
            if (canPurchaseFinance) TextButton(
              onPressed: () => openCommerce(
                context,
                RemoteDetail(
                  title: 'Lịch sử thanh toán NCC',
                  load: () => api.payments(id),
                  builder: (history, _) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      InfoRow('Tổng đã trả', moneyLabel(history['paidAmount'])),
                      InfoRow(
                        'Đã ghi nhận',
                        moneyLabel(history['recordedPaymentAmount']),
                      ),
                      if (history['historyComplete'] != true)
                        Text(
                          'Lịch sử chưa đầy đủ. Phần đã trả chưa có giao dịch: ${moneyLabel(history['untrackedPaidAmount'])}',
                        ),
                      for (final item in records(history['items']))
                        ListTile(
                          title: Text(moneyLabel(item['amount'])),
                          subtitle: Text(
                            '${item['paidAt'] ?? item['createdAt']} · ${object(item['createdByUser'])['fullName'] ?? ''}\n${item['paymentReference'] ?? ''}',
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              child: const Text('Lịch sử các khoản chi'),
            ),
          ],
        ),
        ReceiptPhotoGallery(api: api, receiptId: id),
        CommerceCard(
          title: 'Hàng thực nhận',
          children: records(r['purchaseReceiptItems'])
              .map(
                (l) => ListTile(
                  title: Text(variantLabel(l)),
                  subtitle: Text(
                    '${purchaseQuantityLabel(l)}\n'
                    '${moneyLabel(l['purchasePrice'] ?? l['actualCost'])} / ${l['purchaseUnit'] ?? purchaseBaseUnit(l)} · Thành tiền ${moneyLabel(l['subtotal'])}'
                    '${object(l['lot'])['lotNumber'] == null ? '' : '\nLô sản xuất: ${object(l['lot'])['lotNumber']} · HSD: ${dayOf(object(l['lot'])['expirationDate'])}'}'
                    '${textOf(l['purchaseGroup']).isEmpty ? '' : '\nNhóm kiện: ${l['purchaseGroup']}'}',
                  ),
                ),
              )
              .toList(),
        ),
      ],
    ),
  );
}

/// Chi tiết phiếu nhập hàng: dòng hàng, tổng tiền, công nợ và in phiếu.
/// VAT/giảm giá không hiển thị vì backend F03 không lưu hai số liệu này.
class PurchaseReceiptDetailScreen extends StatefulWidget {
  final String id;
  final String code;

  const PurchaseReceiptDetailScreen({
    super.key,
    required this.id,
    required this.code,
  });

  @override
  State<PurchaseReceiptDetailScreen> createState() =>
      _PurchaseReceiptDetailScreenState();
}

class _PurchaseReceiptDetailScreenState
    extends State<PurchaseReceiptDetailScreen> {
  final _service = PurchasesService();
  PurchaseReceipt? _receipt;
  String? _error;
  bool _loading = true;

  bool get _canRead => canPurchaseRead;

  @override
  void initState() {
    super.initState();
    if (_canRead) _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final receipt = await _service.getReceipt(widget.id);
      if (mounted) setState(() => _receipt = receipt);
    } catch (e) {
      if (mounted) setState(() => _error = _service.messageOf(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _print() async {
    final receipt = _receipt;
    if (receipt == null) return;
    final doc = pw.Document();
    pw.Font? regular;
    pw.Font? bold;
    try {
      regular = await PdfGoogleFonts.robotoRegular();
      bold = await PdfGoogleFonts.robotoBold();
    } catch (_) {
      // Không có mạng thì rơi về font mặc định của pdf package.
    }

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(16 * PdfPageFormat.mm),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Text(
              'PHIẾU NHẬP HÀNG',
              textAlign: pw.TextAlign.center,
              style: pw.TextStyle(
                font: bold,
                fontSize: 18,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.SizedBox(height: 4 * PdfPageFormat.mm),
            _pdfRow('Mã phiếu', receipt.code, bold, regular),
            _pdfRow(
              'Ngày giờ',
              formatPurchaseDate(receipt.receivedAt, withTime: true),
              bold,
              regular,
            ),
            _pdfRow('Nhà cung cấp', receipt.supplierName, bold, regular),
            if (receipt.poCode.isNotEmpty)
              _pdfRow('Đơn đặt hàng', receipt.poCode, bold, regular),
            _pdfRow(
              'Người tạo',
              receipt.createdByName.isEmpty ? '—' : receipt.createdByName,
              bold,
              regular,
            ),
            pw.SizedBox(height: 6 * PdfPageFormat.mm),
            pw.Container(
              padding: const pw.EdgeInsets.all(1.5 * PdfPageFormat.mm),
              color: PdfColors.grey300,
              child: pw.Row(
                children: [
                  pw.Expanded(flex: 4, child: _pdfHead('Hàng hóa', bold)),
                  pw.Expanded(flex: 2, child: _pdfHead('Đơn giá', bold)),
                  pw.Expanded(flex: 1, child: _pdfHead('SL', bold)),
                  pw.Expanded(flex: 2, child: _pdfHead('Thành tiền', bold)),
                ],
              ),
            ),
            for (final item in receipt.items)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 1.5 * PdfPageFormat.mm,
                ),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey300),
                  ),
                ),
                child: pw.Row(
                  children: [
                    pw.Expanded(
                      flex: 4,
                      child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          _pdfText(item.productName, regular),
                          if (item.sku.isNotEmpty)
                            _pdfText('Mã: ${item.sku}', regular, size: 7),
                          _pdfText(item.quantityDescription, regular, size: 7),
                          if (item.purchaseGroup?.isNotEmpty ?? false)
                            _pdfText('Nhóm kiện: ${item.purchaseGroup}', regular, size: 7),
                          if (item.lotNumber.isNotEmpty)
                            _pdfText('Lô sản xuất: ${item.lotNumber}', regular, size: 7),
                        ],
                      ),
                    ),
                    pw.Expanded(
                      flex: 2,
                      child: _pdfText(
                        '${formatDecimalMoney(item.receivingPrice)} / ${item.receivingUnit}',
                        regular,
                      ),
                    ),
                    pw.Expanded(
                      flex: 1,
                      child: _pdfText('${item.receivingQty}', regular),
                    ),
                    pw.Expanded(
                      flex: 2,
                      child: _pdfText(
                        formatDecimalMoney(item.subtotal),
                        regular,
                      ),
                    ),
                  ],
                ),
              ),
            pw.SizedBox(height: 6 * PdfPageFormat.mm),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  _pdfRow(
                    'Số lượng biến thể',
                    '${receipt.itemCount}',
                    bold,
                    regular,
                    width: 70 * PdfPageFormat.mm,
                  ),
                  _pdfRow(
                    'Tổng tiền hàng',
                    formatDecimalMoney(receipt.totalAmount),
                    bold,
                    regular,
                    width: 70 * PdfPageFormat.mm,
                  ),
                  if (canPurchaseFinance) _pdfRow(
                    'Đã trả',
                    formatDecimalMoney(receipt.paidAmount),
                    bold,
                    regular,
                    width: 70 * PdfPageFormat.mm,
                  ),
                  if (canPurchaseFinance) _pdfRow(
                    'Cần trả NCC',
                    formatDecimalMoney(receipt.outstandingAmount),
                    bold,
                    regular,
                    width: 70 * PdfPageFormat.mm,
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 12 * PdfPageFormat.mm),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _pdfText('Người lập', regular),
                _pdfText('Thủ kho / Người nhận', regular),
              ],
            ),
          ],
        ),
      ),
    );

    await Printing.layoutPdf(
      onLayout: (format) async => doc.save(),
      name: 'Phieu_nhap_${receipt.code}',
    );
  }

  static pw.Widget _pdfText(String text, pw.Font? font, {double size = 9}) =>
      pw.Text(
        text,
        style: pw.TextStyle(font: font, fontSize: size),
      );

  static pw.Widget _pdfHead(String text, pw.Font? bold) => pw.Text(
    text,
    style: pw.TextStyle(
      font: bold,
      fontSize: 9,
      fontWeight: pw.FontWeight.bold,
    ),
  );

  static pw.Widget _pdfRow(
    String label,
    String value,
    pw.Font? bold,
    pw.Font? regular, {
    double? width,
  }) {
    final row = pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        _pdfText(label, regular, size: 8.5),
        pw.SizedBox(width: 4 * PdfPageFormat.mm),
        _pdfText(value, bold, size: 9),
      ],
    );
    return width == null ? row : pw.SizedBox(width: width, child: row);
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(
          message:
              'Bạn cần quyền xem kho và nhận hàng hoặc xem tài chính để xem phiếu nhập.',
        ),
      );
    }

    final receipt = _receipt;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(widget.code),
        actions: [
          if (receipt != null)
            IconButton(
              icon: const Icon(Icons.print_rounded),
              tooltip: 'In phiếu',
              onPressed: _print,
            ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: receipt == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _print,
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.print_rounded),
              label: const Text('In phiếu'),
            ),
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading && _receipt == null) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppTheme.accent,
        ),
      );
    }
    if (_error != null && _receipt == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 38,
                color: AppTheme.subtle,
              ),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    final receipt = _receipt!;
    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          _buildInfoCard(receipt),
          const SizedBox(height: 10),
          _buildItems(receipt),
          const SizedBox(height: 10),
          _buildTotals(receipt),
          const SizedBox(height: 10),
          ReceiptPhotoGallery(api: _service, receiptId: widget.id),
        ],
      ),
    );
  }

  Widget _buildInfoCard(PurchaseReceipt r) {
    final cancelled = r.status.toUpperCase() == 'CANCELLED';
    final statusColor = receiptStatusColor(r.status);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Phiếu ${r.code}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    receiptStatusLabel(r.status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            if (cancelled) ...[
              const SizedBox(height: 6),
              const Text(
                'Phiếu đã hủy — không tính vào tổng tiền hàng.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.subtle),
              ),
            ],
            const SizedBox(height: 10),
            _infoRow(
              Icons.calendar_today_outlined,
              'Thời gian',
              formatPurchaseDate(r.receivedAt, withTime: true),
            ),
            _infoRow(Icons.business_outlined, 'Nhà cung cấp', r.supplierName),
            if (r.supplierPhone.isNotEmpty)
              _infoRow(Icons.phone_outlined, 'Điện thoại', r.supplierPhone),
            if (r.contactPerson.isNotEmpty)
              _infoRow(Icons.person_outline, 'Người liên hệ', r.contactPerson),
            if (r.poCode.isNotEmpty)
              _infoRow(Icons.receipt_long_outlined, 'Đơn đặt hàng', r.poCode),
            if (r.createdByName.isNotEmpty)
              _infoRow(Icons.badge_outlined, 'Người tạo', r.createdByName),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 14, color: AppTheme.subtle),
          const SizedBox(width: 8),
          SizedBox(
            width: 92,
            child: Text(
              label,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItems(PurchaseReceipt r) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Text(
            'Hàng nhập (${r.itemCount})',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
          ),
        ),
        if (r.items.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.border),
            ),
            child: const Text(
              'Backend không trả dòng hàng cho phiếu này.',
              style: TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ),
        for (final item in r.items)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(9),
              side: const BorderSide(color: AppTheme.border),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.productName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        formatDecimalMoney(item.subtotal),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                  if (item.sku.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Mã: ${item.sku}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.muted,
                      ),
                    ),
                  ],
                  const SizedBox(height: 7),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _itemTag(
                        '${formatDecimalMoney(item.receivingPrice)} × ${item.receivingQty} ${item.receivingUnit}',
                      ),
                      _itemTag('Đã đặt ${item.orderedQty}'),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(item.quantityDescription, style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
                  if (item.purchaseGroup?.isNotEmpty ?? false)
                    Text('Nhóm kiện: ${item.purchaseGroup}', style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
                  if (item.lotNumber.isNotEmpty ||
                      item.manufacturingDate.isNotEmpty ||
                      item.expirationDate.isNotEmpty) ...[
                    const SizedBox(height: 7),
                    Text(
                      [
                        if (item.lotNumber.isNotEmpty) 'Lô sản xuất ${item.lotNumber}',
                        if (item.manufacturingDate.isNotEmpty)
                          'NSX ${formatPurchaseDate(item.manufacturingDate)}',
                        if (item.expirationDate.isNotEmpty)
                          'HSD ${formatPurchaseDate(item.expirationDate)}',
                      ].join(' · '),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: AppTheme.subtle,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _itemTag(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(
        text,
        style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
      ),
    );
  }

  Widget _buildTotals(PurchaseReceipt r) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          children: [
            _totalRow('Số lượng biến thể', '${r.itemCount}'),
            const Divider(height: 12, color: AppTheme.border),
            _totalRow('Tổng tiền hàng', formatDecimalMoney(r.totalAmount)),
            if (canPurchaseFinance) ...[
            const SizedBox(height: 7),
            _totalRow('Đã trả', formatDecimalMoney(r.paidAmount)),
            const SizedBox(height: 7),
            _totalRow(
              'Cần trả NCC',
              formatDecimalMoney(r.outstandingAmount),
              color: r.outstandingAmount == '0.00'
                  ? AppTheme.accent
                  : AppTheme.primary,
              bold: true,
            ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _totalRow(
    String label,
    String value, {
    Color? color,
    bool bold = false,
  }) {
    return Row(
      mainAxisAlignment: pwMainAxisAlignment,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppTheme.muted),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: bold ? 14 : 12.5,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w700,
            color: color ?? AppTheme.primary,
          ),
        ),
      ],
    );
  }

  static const MainAxisAlignment pwMainAxisAlignment =
      MainAxisAlignment.spaceBetween;
}
