import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/management_stat_card.dart';

/// Báo cáo cuối ngày: tổng kết bán hàng, phương thức thu và chi tiết thu/chi.
class DailyReportScreen extends StatefulWidget {
  const DailyReportScreen({super.key});

  @override
  State<DailyReportScreen> createState() => _DailyReportScreenState();
}

class _DailyReportScreenState extends State<DailyReportScreen> {
  final _service = ReportsService();
  final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');
  final _dayFmt = DateFormat('dd/MM/yyyy');

  DateTime _day = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);
  DailyReportData? _data;
  bool _loading = true;
  String? _error;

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
      final data = await _service.loadDaily(_day);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _service.messageOf(e);
        _loading = false;
      });
    }
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
      helpText: 'Chọn ngày báo cáo',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _day = DateTime(picked.year, picked.month, picked.day);
    });
    await _load();
  }

  static String _money(int cents) => formatDecimalMoney(centsToDecimalMoney(cents));

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) {
      return const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent));
    }
    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
          _buildDateBar(),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
          ],
          const SizedBox(height: 12),
          _buildTopSummary(),
          const SizedBox(height: 8),
          _buildFundSummary(),
          const SizedBox(height: 16),
          _buildSectionTitle('Phương thức thanh toán'),
          const SizedBox(height: 8),
          _buildPaymentMethods(),
          const SizedBox(height: 16),
          _buildSectionTitle('Tổng kết bán hàng'),
          const SizedBox(height: 8),
          _buildSalesSummary(),
          const SizedBox(height: 16),
          _buildSectionTitle('Chi tiết thu/chi'),
          const SizedBox(height: 8),
          _buildEntries(),
        ],
      ),
    );
  }

  Widget _buildDateBar() {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_today_outlined, size: 15, color: AppTheme.accent),
              const SizedBox(width: 7),
              Text(_dayFmt.format(_day),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            ],
          ),
        ),
        const SizedBox(width: 8),
        InkWell(
          onTap: _pickDay,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: AppTheme.accentBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text('Đổi ngày',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accent)),
          ),
        ),
        const Spacer(),
        IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh_rounded, size: 19),
            onPressed: _loading ? null : _load),
      ],
    );
  }

  Widget _buildTopSummary() {
    final data = _data ?? DailyReportData(day: DateTime(2000));
    return ManagementStatRow(cards: [
      ManagementStatCard(
          label: 'Tổng thu',
          value: _money(data.cashInCents),
          valueColor: AppTheme.success,
          icon: Icons.arrow_downward_rounded),
      ManagementStatCard(
          label: 'Tổng chi',
          value: _money(data.cashOutCents + data.refundCents),
          valueColor: AppTheme.danger,
          icon: Icons.arrow_upward_rounded),
      ManagementStatCard(
          label: 'Tổng quỹ cuối ngày',
          value: _money(data.openingCents + data.cashInCents - data.cashOutCents),
          icon: Icons.account_balance_wallet_outlined),
    ]);
  }

  Widget _buildFundSummary() {
    final data = _data ?? DailyReportData(day: DateTime(2000));
    return ManagementStatRow(cards: [
      ManagementStatCard(
          label: 'Đầu ngày', value: _money(data.openingCents)),
      ManagementStatCard(
          label: 'Thu khác', value: _money(data.otherIncomeCents)),
      ManagementStatCard(
          label: 'Giảm giá', value: _money(data.discountCents)),
    ]);
  }

  Widget _buildSectionTitle(String title) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
    );
  }

  Widget _buildPaymentMethods() {
    final data = _data ?? DailyReportData(day: DateTime(2000));
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          _methodRow('Tiền mặt', data.cashPaymentCents, Icons.money_rounded),
          const Divider(height: 1),
          _methodRow('VietQR', data.vietqrPaymentCents, Icons.qr_code_rounded),
          const Divider(height: 1),
          _methodRow(
              'Chuyển khoản', data.bankTransferPaymentCents, Icons.account_balance_rounded),
        ],
      ),
    );
  }

  Widget _methodRow(String label, int cents, IconData icon) {
    return ListTile(
      dense: true,
      leading: Icon(icon, size: 18, color: AppTheme.accent),
      title: Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      trailing: Text(_money(cents),
          style: const TextStyle(
              fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent)),
    );
  }

  Widget _buildSalesSummary() {
    final data = _data ?? DailyReportData(day: DateTime(2000));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          _summaryRow('Số hóa đơn', '${data.orderCount}'),
          const Divider(height: 10),
          _summaryRow('Số lượng sản phẩm', '${data.productQty}'),
          if (data.products.isNotEmpty) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                data.products.take(5).map((p) => '${p.name} (${p.qty})').join(' · '),
                style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
              ),
            ),
          ],
          const Divider(height: 10),
          _summaryRow('Doanh thu', _money(data.revenueCents)),
          const Divider(height: 10),
          _summaryRow('Số trả hàng', '${data.returnCount}'),
          const Divider(height: 10),
          _summaryRow('Số sản phẩm trả', '${data.returnedQty}'),
          const Divider(height: 10),
          _summaryRow('Số tiền trả hàng', _money(data.refundCents)),
          const Divider(height: 10),
          _summaryRow(
            'Phí trả hàng',
            data.hasReturnFee ? _money(data.returnFeeCents) : '—',
            note: data.hasReturnFee ? null : 'Không có phiếu trả hàng trong kỳ này',
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {String? note}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
              if (note != null)
                Text(note, style: const TextStyle(fontSize: 9.5, color: AppTheme.subtle)),
            ],
          ),
        ),
        Text(value,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
      ],
    );
  }

  Widget _buildEntries() {
    final entries = _data?.entries ?? const <DailyCashEntry>[];
    if (entries.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 24),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: const Text('Không có phát sinh trong ngày.',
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
          for (var i = 0; i < entries.length && i < 50; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 17,
                backgroundColor: entries[i].isIn ? AppTheme.successBg : AppTheme.dangerBg,
                child: Icon(
                  entries[i].isIn ? Icons.add_rounded : Icons.remove_rounded,
                  size: 17,
                  color: entries[i].isIn ? AppTheme.success : AppTheme.danger,
                ),
              ),
              title: Row(
                children: [
                  Expanded(
                    child: Text(entries[i].code,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppTheme.accentBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(entries[i].paymentMethod,
                        style: const TextStyle(fontSize: 9.5, color: AppTheme.accent)),
                  ),
                ],
              ),
              subtitle: Text(
                '${entries[i].isIn ? 'Thu từ' : 'Chi cho'} '
                '${entries[i].counterparty.isEmpty ? '—' : entries[i].counterparty}'
                ' · ${_dateFmt.format(DateTime.tryParse(entries[i].createdAt)?.toLocal() ?? DateTime.now())}'
                '${entries[i].note.isEmpty ? '' : ' · ${entries[i].note}'}',
                style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(
                '${entries[i].isIn ? '+' : '−'}${_money(entries[i].amountCents)}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: entries[i].isIn ? AppTheme.success : AppTheme.danger),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
