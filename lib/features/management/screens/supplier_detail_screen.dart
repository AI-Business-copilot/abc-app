import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/purchases/models/purchase_receipt_models.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipt_detail_screen.dart';
import '../models/supplier_insights.dart';
import '../models/supplier_model.dart';
import '../services/supplier_insights_service.dart';
import '../widgets/management_stat_card.dart';
import '../widgets/time_range_filter.dart';

/// Chi tiết nhà cung cấp: thông tin liên hệ, tổng đã mua và lịch sử phiếu nhập.
class SupplierDetailScreen extends StatefulWidget {
  final SupplierItem supplier;
  final InvoiceDateRange range;
  final InvoiceTimeRange rangeType;
  final SupplierSpend spend;

  const SupplierDetailScreen({
    super.key,
    required this.supplier,
    required this.range,
    this.rangeType = InvoiceTimeRange.all,
    required this.spend,
  });

  @override
  State<SupplierDetailScreen> createState() => _SupplierDetailScreenState();
}

class _SupplierDetailScreenState extends State<SupplierDetailScreen> {
  final _insights = SupplierInsightsService();
  final _fmt = DateFormat('dd/MM/yyyy HH:mm');

  InvoiceDateRange _range = InvoiceDateRange.all;
  InvoiceTimeRange _rangeType = InvoiceTimeRange.all;
  List<PurchaseReceipt> _receipts = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _range = widget.range;
    _rangeType = widget.rangeType;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final receipts = await _insights.loadReceipts(
        range: _range,
        supplierId: widget.supplier.id,
      );
      if (!mounted) return;
      setState(() {
        _receipts = receipts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Không tải được lịch sử nhập hàng.';
        _loading = false;
      });
    }
  }

  int get _totalCents => _receipts
      .where((r) => r.status.toUpperCase() != 'CANCELLED')
      .fold<int>(0, (sum, r) => sum + decimalMoneyToCents(r.totalAmount));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(widget.supplier.name.isEmpty ? 'Chi tiết NCC' : widget.supplier.name),
        actions: [
          IconButton(
              tooltip: 'Tải lại',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _load),
        ],
      ),
      body: _loading && _receipts.isEmpty
          ? const Center(
              child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent))
          : RefreshIndicator(
              color: AppTheme.accent,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  _buildProfile(),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 2),
                    child: TimeRangeFilter(
                      initialRange: _rangeType,
                      onChanged: (range, type) {
                        setState(() {
                          _range = range;
                          _rangeType = type;
                        });
                        _load();
                      },
                    ),
                  ),
                  const SizedBox(height: 12),
                  ManagementStatRow(cards: [
                    ManagementStatCard(
                      label: 'Tổng giao dịch',
                      value: '${_receipts.length}',
                      icon: Icons.receipt_long_outlined,
                    ),
                    ManagementStatCard(
                      label: 'Tổng mua',
                      value: formatDecimalMoney(centsToDecimalMoney(_totalCents)),
                      icon: Icons.shopping_bag_outlined,
                      valueColor: AppTheme.accent,
                    ),
                  ]),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
                  ],
                  const SizedBox(height: 18),
                  const Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Lịch sử giao dịch',
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(height: 10),
                  _buildHistory(),
                ],
              ),
            ),
    );
  }

  Widget _buildProfile() {
    // Chỉ hiển thị những trường có dữ liệu; trường trống bỏ hẳn, không thay bằng '—'.
    final infoRows = <Widget>[];
    void addInfo(IconData icon, String label, String value) {
      if (value.trim().isEmpty) return;
      if (infoRows.isNotEmpty) infoRows.add(const SizedBox(height: 8));
      infoRows.add(_infoRow(icon, label, value.trim()));
    }

    addInfo(Icons.phone_outlined, 'Điện thoại', widget.supplier.phone);
    addInfo(Icons.email_outlined, 'Email', widget.supplier.email);
    addInfo(Icons.location_on_outlined, 'Địa chỉ', widget.supplier.address);
    addInfo(Icons.receipt_outlined, 'MST', widget.supplier.taxCode);
    addInfo(Icons.notes_rounded, 'Ghi chú', widget.supplier.note);

    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
                  child: Text(
                    widget.supplier.name.isEmpty
                        ? '?'
                        : widget.supplier.name.characters.first.toUpperCase(),
                    style: const TextStyle(
                        fontSize: 19, fontWeight: FontWeight.w800, color: AppTheme.accent),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(widget.supplier.name,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      if (widget.supplier.code.isNotEmpty)
                        Text('Mã: ${widget.supplier.code}',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
                    ],
                  ),
                ),
                if (!widget.supplier.isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.dangerBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('Ngừng hợp tác',
                        style: TextStyle(fontSize: 10, color: AppTheme.danger)),
                  ),
              ],
            ),
            if (infoRows.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              ...infoRows,
            ],
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 15, color: AppTheme.subtle),
        const SizedBox(width: 8),
        SizedBox(
          width: 70,
          child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
        ),
        Expanded(
          child: Text(value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _buildHistory() {
    if (_receipts.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Text('Không có phiếu nhập trong kỳ này.',
            style: TextStyle(fontSize: 12, color: AppTheme.muted)),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          for (var i = 0; i < _receipts.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 17,
                backgroundColor: AppTheme.accentBg,
                child: const Icon(Icons.inventory_2_outlined,
                    size: 16, color: AppTheme.accent),
              ),
              title: Text(
                _receipts[i].code.isEmpty ? 'Phiếu nhập' : _receipts[i].code,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                '${_formatDate(_receipts[i].receivedAt.isEmpty ? _receipts[i].createdAt : _receipts[i].receivedAt)}'
                '${_receipts[i].createdByName.isEmpty ? '' : ' · ${_receipts[i].createdByName}'}',
                style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
              ),
              trailing: Text(
                formatDecimalMoney(_receipts[i].totalAmount),
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent),
              ),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => PurchaseReceiptDetailScreen(
                  id: _receipts[i].id,
                  code: _receipts[i].code,
                ),
              )),
            ),
          ],
        ],
      ),
    );
  }

  String _formatDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? raw : _fmt.format(parsed.toLocal());
  }
}
