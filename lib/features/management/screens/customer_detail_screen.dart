import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/invoices/screens/invoice_detail_screen.dart';
import '../models/customer_insights.dart';
import '../models/customer_model.dart';
import '../services/customer_insights_service.dart';
import '../widgets/management_stat_card.dart';
import '../widgets/time_range_filter.dart';

/// Chi tiết khách hàng: thông tin, lịch sử bán/trả và công nợ còn phải thu.
/// Mọi dòng giao dịch đều mở đúng chi tiết hóa đơn gốc.
class CustomerDetailScreen extends StatefulWidget {
  final CustomerItem customer;
  final InvoiceDateRange initialRange;
  final InvoiceTimeRange initialRangeType;

  const CustomerDetailScreen({
    super.key,
    required this.customer,
    this.initialRange = InvoiceDateRange.all,
    this.initialRangeType = InvoiceTimeRange.all,
  });

  @override
  State<CustomerDetailScreen> createState() => _CustomerDetailScreenState();
}

class _CustomerDetailScreenState extends State<CustomerDetailScreen> {
  final _insights = CustomerInsightsService();
  final _fmt = DateFormat('dd/MM/yyyy HH:mm');

  InvoiceDateRange _range = InvoiceDateRange.all;
  InvoiceTimeRange _rangeType = InvoiceTimeRange.all;
  String _historyFilter = 'ALL';
  CustomerItem? _profile;
  List<CustomerTransaction> _transactions = const [];
  List<CustomerDebt> _debts = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _range = widget.initialRange;
    _rangeType = widget.initialRangeType;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final orders = await _insights.loadOrders(range: _range);
      final returns = await _insights.loadReturns(
        range: _range,
        customerId: widget.customer.id,
      );
      final profile = await _insights.loadProfile(widget.customer.id);
      final backendDebts = await _insights.loadDebts(widget.customer.id, _range);
      if (!mounted) return;
      setState(() {
        _profile = profile;
        _transactions = _insights.buildHistory(
          customerId: widget.customer.id,
          phone: widget.customer.phone,
          range: _range,
          orders: orders,
          returns: returns,
        );
        _debts = backendDebts ?? aggregateCustomerDebts(orders, widget.customer.id);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _insights.messageOf(e);
        _loading = false;
      });
    }
  }

  CustomerHistorySummary get _summary =>
      CustomerHistorySummary.fromTransactions(_transactions);

  List<CustomerTransaction> get _filteredTransactions {
    if (_historyFilter == 'ALL') return _transactions;
    return _transactions.where((e) => e.type == _historyFilter).toList();
  }

  int get _totalDebtCents =>
      _debts.fold<int>(0, (sum, e) => sum + e.remainingCents);

  CustomerItem get _displayCustomer => _profile ?? widget.customer;

  String get _customerCode {
    if (_displayCustomer.code.trim().isNotEmpty) return _displayCustomer.code.trim();
    final raw = widget.customer.id.replaceAll('-', '');
    return 'KH-${raw.length > 8 ? raw.substring(0, 8).toUpperCase() : raw.toUpperCase()}';
  }

  void _openInvoice(String id, String code) {
    if (id.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không tìm thấy hóa đơn gốc.')),
      );
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => InvoiceDetailScreen(id: id, code: code),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(_displayCustomer.name.isEmpty ? 'Chi tiết khách hàng' : _displayCustomer.name),
        actions: [
          IconButton(
              tooltip: 'Tải lại',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _load),
        ],
      ),
      body: _loading && _transactions.isEmpty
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
                  _buildSummary(),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: AppTheme.danger, fontSize: 12)),
                  ],
                  const SizedBox(height: 16),
                  _buildSectionTitle('Lịch sử giao dịch'),
                  const SizedBox(height: 8),
                  _buildHistoryFilter(),
                  const SizedBox(height: 10),
                  _buildHistoryList(),
                  const SizedBox(height: 18),
                  _buildSectionTitle('Công nợ'),
                  const SizedBox(height: 8),
                  _buildDebtCard(),
                  const SizedBox(height: 10),
                  _buildDebtList(),
                ],
              ),
            ),
    );
  }

  Widget _buildProfile() {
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
                  radius: 27,
                  backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
                  backgroundImage: _displayCustomer.avatarUrl.isEmpty
                      ? null
                      : NetworkImage(_displayCustomer.avatarUrl),
                  onBackgroundImageError: _displayCustomer.avatarUrl.isEmpty
                      ? null
                      : (_, _) {},
                  child: _displayCustomer.avatarUrl.isEmpty
                      ? Text(
                          _displayCustomer.name.isEmpty
                              ? '?'
                              : _displayCustomer.name.characters.first.toUpperCase(),
                          style: const TextStyle(
                              fontSize: 20, fontWeight: FontWeight.w800, color: AppTheme.accent),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_displayCustomer.name,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(
                        _displayCustomer.phone.isEmpty
                            ? 'Chưa có số điện thoại'
                            : _displayCustomer.phone,
                        style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.background,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.border),
                  ),
                  child: Text(_customerCode,
                      style: const TextStyle(
                          fontSize: 10.5, fontWeight: FontWeight.w700, color: AppTheme.muted)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 10),
            _infoRow(
              Icons.location_on_outlined,
              'Địa chỉ',
              _displayCustomer.address.isEmpty ? 'Chưa cập nhật' : _displayCustomer.address,
            ),
            const SizedBox(height: 8),
            _infoRow(
              Icons.notes_rounded,
              'Ghi chú',
              _displayCustomer.note.isEmpty ? 'Chưa cập nhật' : _displayCustomer.note,
            ),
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
          width: 58,
          child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
        ),
        Expanded(
          child: Text(value,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _buildSummary() {
    return ManagementStatRow(cards: [
      ManagementStatCard(
        label: 'Tổng bán',
        value: formatDecimalMoney(centsToDecimalMoney(_summary.saleCents)),
        icon: Icons.trending_up_rounded,
        valueColor: AppTheme.success,
      ),
      ManagementStatCard(
        label: 'Tổng trả',
        value: formatDecimalMoney(centsToDecimalMoney(_summary.returnCents)),
        icon: Icons.undo_rounded,
        valueColor: AppTheme.danger,
      ),
      ManagementStatCard(
        label: 'Giao dịch',
        value: '${_summary.transactionCount}',
        icon: Icons.receipt_long_outlined,
      ),
    ]);
  }

  Widget _buildSectionTitle(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(title,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
    );
  }

  Widget _buildHistoryFilter() {
    const options = [
      ('ALL', 'Tất cả'),
      ('SALE', 'Bán hàng'),
      ('RETURN', 'Trả hàng'),
    ];
    return SizedBox(
      height: 30,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (_, index) {
          final (value, label) = options[index];
          final active = _historyFilter == value;
          return InkWell(
            onTap: () => setState(() => _historyFilter = value),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: active ? AppTheme.accent : AppTheme.surface,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: active ? AppTheme.accent : AppTheme.border),
              ),
              child: Text(label,
                  style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: active ? Colors.white : AppTheme.muted)),
            ),
          );
        },
      ),
    );
  }

  Widget _buildHistoryList() {
    final items = _filteredTransactions;
    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 28),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Text('Không có giao dịch trong kỳ này.',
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
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 17,
                backgroundColor: items[i].isSale
                    ? AppTheme.successBg
                    : AppTheme.dangerBg,
                child: Icon(
                  items[i].isSale
                      ? Icons.arrow_downward_rounded
                      : Icons.arrow_upward_rounded,
                  size: 16,
                  color: items[i].isSale ? AppTheme.success : AppTheme.danger,
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(items[i].code,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                  _statusChip(items[i].statusLabel, items[i].status),
                ],
              ),
              subtitle: Text(
                '${items[i].isSale ? 'Bán' : 'Trả'} · ${_formatDate(items[i].createdAt)}'
                '${items[i].performer.isEmpty ? '' : ' · ${items[i].performer}'}',
                style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
              ),
              trailing: Text(
                '${items[i].isSale ? '+' : '−'}${formatDecimalMoney(centsToDecimalMoney(items[i].amountCents))}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: items[i].isSale ? AppTheme.success : AppTheme.danger),
              ),
              onTap: () => _openInvoice(items[i].detailOrderId, items[i].code),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusChip(String label, String status) {
    final color = switch (status) {
      'COMPLETED' => AppTheme.success,
      'CANCELLED' => AppTheme.danger,
      _ => AppTheme.muted,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(label,
          style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color)),
    );
  }

  Widget _buildDebtCard() {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Expanded(
              child: _debtStat('Số bản ghi', '${_debts.length}'),
            ),
            Container(width: 1, height: 34, color: AppTheme.border),
            Expanded(
              child: _debtStat(
                'Nợ cần thu',
                formatDecimalMoney(centsToDecimalMoney(_totalDebtCents)),
                color: _totalDebtCents > 0 ? AppTheme.danger : AppTheme.success,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _debtStat(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 10.5, color: AppTheme.muted)),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: color ?? AppTheme.primary)),
      ],
    );
  }

  Widget _buildDebtList() {
    if (_debts.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Text('Không có công nợ trong kỳ này.',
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
          for (var i = 0; i < _debts.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              dense: true,
              title: Text(_debts[i].code,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              subtitle: Text(_formatDate(_debts[i].createdAt),
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted)),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatDecimalMoney(centsToDecimalMoney(_debts[i].remainingCents)),
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.danger),
                  ),
                  Text(
                    'Đã trả ${formatDecimalMoney(centsToDecimalMoney(_debts[i].paidCents))}',
                    style: const TextStyle(fontSize: 9.5, color: AppTheme.subtle),
                  ),
                ],
              ),
              onTap: () => _openInvoice(_debts[i].id, _debts[i].code),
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
