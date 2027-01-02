import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import '../models/invoice_models.dart';
import '../services/invoice_service.dart';
import '../widgets/invoice_status_badge.dart';

/// Chi tiết một hóa đơn: khách hàng, người tạo, từng dòng hàng, tổng tiền,
/// giảm giá, số tiền khách cần trả và đã trả.
class InvoiceDetailScreen extends StatefulWidget {
  final String id;
  final String code;

  const InvoiceDetailScreen({super.key, required this.id, required this.code});

  @override
  State<InvoiceDetailScreen> createState() => _InvoiceDetailScreenState();
}

class _InvoiceDetailScreenState extends State<InvoiceDetailScreen> {
  final _service = InvoiceService();
  InvoiceOrder? _invoice;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final invoice = await _service.getInvoice(widget.id);
      if (mounted) setState(() => _invoice = invoice);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _invoice?.code.isNotEmpty == true ? _invoice!.code : widget.code;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text('Hóa đơn ${code.isNotEmpty ? code : ""}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
            )
          : _error != null
              ? _buildError()
              : RefreshIndicator(
                  color: AppTheme.accent,
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                    children: [
                      _buildHeader(_invoice!),
                      const SizedBox(height: 12),
                      _buildItems(_invoice!),
                      const SizedBox(height: 12),
                      _buildTotals(_invoice!),
                      const SizedBox(height: 12),
                      _buildPayments(_invoice!.payments),
                    ],
                  ),
                ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded, size: 38, color: AppTheme.danger),
            const SizedBox(height: 10),
            Text(
              'Không tải được chi tiết hóa đơn.\n$_error',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13, color: AppTheme.muted),
            ),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(InvoiceOrder invoice) {
    return _section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  invoice.code,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InvoiceStatusBadge(status: invoice.status),
            ],
          ),
          const Divider(height: 18, color: AppTheme.border),
          _row(
            'Khách hàng',
            invoice.customerDisplayName,
            hint: invoice.isWalkIn ? 'Không gắn hồ sơ khách' : null,
          ),
          if (invoice.customerPhone.isNotEmpty) _row('Điện thoại', invoice.customerPhone),
          _row('Ngày tạo', formatInvoiceDate(invoice.createdAt)),
          _row(
            'Người tạo',
            invoice.cashierName.isNotEmpty ? invoice.cashierName : '—',
          ),
        ],
      ),
    );
  }

  Widget _buildItems(InvoiceOrder invoice) {
    final items = invoice.items;
    return _section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Hàng hóa',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(width: 6),
              Text(
                '${items.length} món · ${invoice.totalQuantity} SP',
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            const Text('Không có dòng hàng.', style: TextStyle(color: AppTheme.muted)),
          for (var index = 0; index < items.length; index++) ...[
            if (index > 0) const Divider(height: 14, color: AppTheme.border),
            _itemRow(items[index]),
          ],
        ],
      ),
    );
  }

  Widget _itemRow(InvoiceItem item) {
    final lineDiscount = decimalMoneyToCents(item.discountAmount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                item.productName,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatInvoiceMoney(item.subtotal),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Text(
          'Mã: ${item.sku.isNotEmpty ? item.sku : "—"}'
          '${item.lotNumber.isNotEmpty ? "  •  Lô: ${item.lotNumber}" : ""}',
          style: const TextStyle(fontSize: 11, color: AppTheme.muted),
        ),
        const SizedBox(height: 2),
        Text(
          '${formatInvoiceMoney(item.unitPrice)} × ${formatInvoiceQuantity(item.quantity)}',
          style: const TextStyle(fontSize: 11, color: AppTheme.muted),
        ),
        if (lineDiscount > 0)
          Text(
            'Giảm giá dòng: ${formatInvoiceMoney(item.discountAmount)}',
            style: const TextStyle(fontSize: 11, color: AppTheme.warning),
          ),
      ],
    );
  }

  Widget _buildTotals(InvoiceOrder invoice) {
    final outstanding = decimalMoneyToCents(invoice.outstandingAmount);
    return _section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Thanh toán',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 8),
          _moneyRow('Tổng tiền hàng', invoice.totalGrossAmount),
          _moneyRow('Giảm giá', invoice.discountAmount, negative: true),
          const Divider(height: 16, color: AppTheme.border),
          _moneyRow(
            'Khách cần trả',
            invoice.totalNetAmount,
            bold: true,
            color: AppTheme.accent,
          ),
          _moneyRow('Khách đã trả', invoice.paidAmount),
          if (outstanding > 0)
            _moneyRow(
              'Còn phải thu',
              invoice.outstandingAmount,
              bold: true,
              color: AppTheme.danger,
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  const Icon(Icons.verified_rounded, size: 14, color: AppTheme.success),
                  const SizedBox(width: 4),
                  Text(
                    outstanding < 0 ? 'Khách trả thừa' : 'Đã thanh toán đủ',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.success,
                    ),
                  ),
                  if (outstanding < 0) ...[
                    const SizedBox(width: 4),
                    Text(
                      formatInvoiceMoney(
                        centsToDecimalMoney(-outstanding),
                      ),
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.success,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          const Divider(height: 16, color: AppTheme.border),
          _moneyRow('Lợi nhuận gộp', invoice.grossProfit),
        ],
      ),
    );
  }

  Widget _buildPayments(List<InvoicePayment> payments) {
    return _section(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Phiếu thu',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
          ),
          const SizedBox(height: 10),
          if (payments.isEmpty)
            const Text(
              'Chưa có phiếu thu.',
              style: TextStyle(color: AppTheme.muted, fontSize: 12.5),
            ),
          for (var index = 0; index < payments.length; index++) ...[
            if (index > 0) const Divider(height: 14, color: AppTheme.border),
            _paymentRow(payments[index]),
          ],
        ],
      ),
    );
  }

  Widget _paymentRow(InvoicePayment payment) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                invoicePaymentLabel(payment.method),
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              if (payment.createdAt.isNotEmpty)
                Text(
                  formatInvoiceDate(payment.createdAt),
                  style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                ),
              if (payment.reference.isNotEmpty)
                Text(
                  'Tham chiếu: ${payment.reference}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatInvoiceMoney(payment.amount),
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
        ),
      ],
    );
  }

  Widget _section({required Widget child}) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: child,
      ),
    );
  }

  Widget _row(
    String label,
    String value, {
    bool bold = false,
    Color? color,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  value,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                    color: color ?? AppTheme.primary,
                  ),
                ),
                if (hint != null)
                  Text(
                    hint,
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 10, color: AppTheme.subtle),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Dòng tiền: nhận chuỗi decimal thô của API để không mất chính xác số lẻ.
  Widget _moneyRow(
    String label,
    Object? raw, {
    bool bold = false,
    bool negative = false,
    Color? color,
  }) {
    final cents = decimalMoneyToCents(raw);
    final display = negative ? -cents.abs() : cents;
    final text = formatInvoiceMoney(centsToDecimalMoney(display));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          const Spacer(),
          Text(
            text,
            textAlign: TextAlign.right,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              color: color ?? AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
