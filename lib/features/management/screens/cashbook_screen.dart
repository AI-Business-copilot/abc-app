import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';
import '../models/cash_voucher.dart';
import '../models/cash_voucher_note.dart';
import '../models/cashbook_model.dart';
import '../models/report_models.dart';
import '../services/cashbook_api_service.dart';
import '../services/cashbook_data_service.dart';
import '../services/cashbook_service.dart';
import '../services/customer_insights_service.dart';
import '../widgets/cash_voucher_form_dialog.dart';
import '../widgets/management_stat_card.dart';
import '../widgets/time_range_filter.dart';
import 'cash_shift_detail_screen.dart';

/// Sổ quỹ 3 tab: tiền mặt / ngân hàng / tổng quỹ.
/// Phiếu tùy biến lưu qua /cashbook; phiếu cũ trong ca tiền mặt vẫn được gộp
/// để không mất lịch sử, còn thu ngân hàng lấy thêm từ hóa đơn VietQR/chuyển khoản.
class CashbookScreen extends StatefulWidget {
  const CashbookScreen({super.key});

  @override
  State<CashbookScreen> createState() => _CashbookScreenState();
}

class _CashbookScreenState extends State<CashbookScreen> {
  final _service = CashbookService();
  final _data = CashbookDataService();
  final _api = CashbookApiService();
  final _orderService = CustomerInsightsService();
  final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');

  int _tab = 0;
  InvoiceDateRange _range = InvoiceDateRange.all;
  InvoiceTimeRange _rangeType = InvoiceTimeRange.all;
  CashbookSnapshot _snapshot = const CashbookSnapshot();
  List<CashVoucherItem> _vouchers = const [];
  List<InvoiceOrder> _orders = const [];
  bool _loading = true;
  String? _error;
  String? _voucherError;
  String? _orderError;

  bool get _canRead => AuthService.hasPermission('cash.shift.read');
  bool get _canManage => AuthService.hasPermission('cash.shift.manage');
  bool get _canReadOrders => AuthService.hasPermission('orders.read');
  CashShiftItem? get _currentShift {
    for (final shift in _snapshot.shifts) {
      if (shift.isOpen) return shift;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (_canRead) _load();
  }

  Future<void> _load() async {
    if (!_canRead) return;
    setState(() {
      _loading = true;
      _error = null;
      _voucherError = null;
      _orderError = null;
    });
    try {
      final snapshot = await _data.load(range: _range);
      List<CashVoucherItem> vouchers = const [];
      try {
        vouchers = await _api.loadVouchers(range: _range);
      } catch (e) {
        _voucherError = _api.messageOf(e);
      }
      List<InvoiceOrder> orders = const [];
      if (_canReadOrders) {
        try {
          orders = await _orderService.loadOrders(range: _range);
        } catch (_) {
          _orderError = 'Không tải được phiếu thu ngân hàng.';
        }
      }
      if (!mounted) return;
      setState(() {
        _snapshot = snapshot;
        _vouchers = vouchers;
        _orders = orders;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _data.messageOf(e);
        _loading = false;
      });
    }
  }

  List<CashVoucherItem> get _cashVouchers =>
      _vouchers.where((voucher) => !voucher.isBank).toList();
  List<CashVoucherItem> get _bankVouchers =>
      _vouchers.where((voucher) => voucher.isBank).toList();

  int get _voucherInCents {
    final legacy = _snapshot.transactions
        .where((tx) => tx.transactionType == 'IN')
        .fold<int>(0, (sum, tx) => sum + decimalMoneyToCents(tx.amount));
    return legacy + _cashVouchers.where((v) => v.isIn).fold<int>(
        0, (sum, v) => sum + v.amountCents);
  }

  int get _voucherOutCents {
    final legacy = _snapshot.transactions
        .where((tx) => tx.transactionType == 'OUT')
        .fold<int>(0, (sum, tx) => sum + decimalMoneyToCents(tx.amount));
    return legacy + _cashVouchers.where((v) => !v.isIn).fold<int>(
        0, (sum, v) => sum + v.amountCents);
  }

  int get _voucherInCount =>
      _snapshot.transactions.where((tx) => tx.transactionType == 'IN').length +
      _cashVouchers.where((v) => v.isIn).length;
  int get _voucherOutCount =>
      _snapshot.transactions.where((tx) => tx.transactionType == 'OUT').length +
      _cashVouchers.where((v) => !v.isIn).length;

  int get _bankVoucherInCents => _bankVouchers
      .where((v) => v.isIn)
      .fold<int>(0, (sum, v) => sum + v.amountCents);
  int get _bankVoucherOutCents => _bankVouchers
      .where((v) => !v.isIn)
      .fold<int>(0, (sum, v) => sum + v.amountCents);

  List<InvoiceOrder> get _activeOrders =>
      _orders.where((o) => o.status != 'CANCELLED').toList();

  int _paymentsCents(String method) {
    var total = 0;
    for (final order in _activeOrders) {
      for (final payment in order.payments) {
        if (payment.method.toUpperCase() == method) {
          total += decimalMoneyToCents(payment.amount);
        }
      }
    }
    return total;
  }

  int get _cashSalesCents => _paymentsCents('CASH');
  int get _bankOrderPaymentsCents {
    return _activeOrders.fold<int>(0, (sum, order) {
      return sum +
          order.payments
              .where((p) => p.method.toUpperCase() != 'CASH')
              .fold<int>(0, (inner, p) => inner + decimalMoneyToCents(p.amount));
    });
  }

  int get _bankPaymentsCents =>
      _bankOrderPaymentsCents + _bankVoucherInCents - _bankVoucherOutCents;

  int get _cashFundCents =>
      _snapshot.openingCents + _cashSalesCents + _voucherInCents - _voucherOutCents;
  int get _totalFundCents => _cashFundCents + _bankPaymentsCents;

  List<DailyCashEntry> get _cashEntries {
    final cashSales = _data.orderPaymentEntries(_activeOrders, cashOnly: true);
    final entries = <DailyCashEntry>[
      ..._data.voucherEntries(_snapshot.transactions),
      ..._data.serverVoucherEntries(_cashVouchers),
      ...cashSales,
    ];
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  List<DailyCashEntry> get _bankEntries {
    final entries = <DailyCashEntry>[
      ..._data.serverVoucherEntries(_bankVouchers),
      ..._data.orderPaymentEntries(_activeOrders, cashOnly: false),
    ];
    entries.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return entries;
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openShift() async {
    if (!_canManage) {
      _message('Bạn cần quyền cash.shift.manage để mở ca.');
      return;
    }
    final amountCtrl = TextEditingController(text: '0');
    final formKey = GlobalKey<FormState>();
    var saving = false;
    String? dialogError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Mở ca tiền mặt'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: amountCtrl,
                  autofocus: true,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Tiền đầu ca *', suffixText: 'đ', isDense: true),
                  validator: (v) =>
                      decimalMoneyToCents(v) >= 0 ? null : 'Số tiền không hợp lệ.',
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(dialogError!,
                      style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      final raw = amountCtrl.text.trim().replaceAll(',', '');
                      setDialogState(() => saving = true);
                      try {
                        await _service.openShift(openingCash: raw);
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          dialogError = _service.messageOf(e);
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Mở ca'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      _message('Đã mở ca tiền mặt.');
      await _load();
    }
  }

  Future<void> _createVoucher(String direction, String fundType) async {
    if (!_canManage) {
      _message('Bạn cần quyền cash.shift.manage để tạo phiếu.');
      return;
    }
    final draft = await showCashVoucherDialog(
      context,
      direction: direction,
      fundType: fundType,
    );
    if (draft == null || !mounted) return;
    final label = direction == 'IN' ? 'phiếu thu' : 'phiếu chi';
    try {
      await _api.createVoucher(draft);
      _message('Đã lưu $label ${fundType == 'BANK' ? 'ngân hàng' : 'tiền mặt'}.');
    } catch (e) {
      // Dự phòng khi cụm backend sổ quỹ chưa được triển khai trên môi trường cũ.
      if (fundType == 'BANK' || _currentShift == null) {
        _message(_api.messageOf(e));
        return;
      }
      final note = CashVoucherNote(
        direction: draft.direction,
        categoryName: draft.categoryName,
        categoryDescription: draft.categoryDescription,
        counterparty: draft.counterparty,
        phone: draft.phone,
        note: draft.note,
      );
      try {
        await _service.recordTransaction(
          shiftId: _currentShift!.id,
          transactionType: draft.direction,
          category: draft.categoryCode.startsWith('CUSTOM')
              ? (draft.direction == 'IN' ? 'OTHER_IN' : 'CASH_EXPENSE')
              : draft.categoryCode,
          amount: draft.amount,
          notes: note.encode(),
        );
        _message('Đã lưu $label vào ca tiền mặt (chế độ dự phòng).');
      } catch (_) {
        _message(_api.messageOf(e));
        return;
      }
    }
    if (mounted) await _load();
  }

  Future<void> _openDetail(CashShiftItem shift) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CashShiftDetailScreen(shift: shift)),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(message: 'Bạn cần quyền cash.shift.read để xem sổ quỹ.'),
      );
    }
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Sổ quỹ'),
        actions: [
          IconButton(
              tooltip: 'Tải lại',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading ? null : _load),
        ],
      ),
      floatingActionButton: _canManage && _currentShift == null
          ? FloatingActionButton.extended(
              onPressed: _openShift,
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('Mở ca'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
          _buildTabs(),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildTabs() {
    const tabs = ['Tiền mặt', 'Ngân hàng', 'Tổng quỹ'];
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppTheme.surfaceMuted,
        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                onTap: () => setState(() => _tab = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  decoration: BoxDecoration(
                    color: _tab == i ? AppTheme.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                    boxShadow: _tab == i ? AppTheme.softShadow : null,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    tabs[i],
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: _tab == i ? FontWeight.w700 : FontWeight.w500,
                      color: _tab == i ? AppTheme.primary : AppTheme.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_loading && _snapshot.shifts.isEmpty && _orders.isEmpty) {
      return const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent));
    }
    if (_error != null && _snapshot.shifts.isEmpty && _orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 38, color: AppTheme.subtle),
              const SizedBox(height: 10),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
        children: switch (_tab) {
          0 => _buildCashTab(),
          1 => _buildBankTab(),
          _ => _buildTotalTab(),
        },
      ),
    );
  }

  List<Widget> _buildCashTab() {
    return [
      ManagementStatRow(cards: [
        ManagementStatCard(
            label: 'Quỹ đầu kỳ',
            value: formatDecimalMoney(centsToDecimalMoney(_snapshot.openingCents))),
        ManagementStatCard(
            label: 'Tổng thu',
            value: formatDecimalMoney(centsToDecimalMoney(_voucherInCents + _cashSalesCents)),
            valueColor: AppTheme.success),
        ManagementStatCard(
            label: 'Tổng chi',
            value: formatDecimalMoney(centsToDecimalMoney(_voucherOutCents)),
            valueColor: AppTheme.danger),
      ]),
      const SizedBox(height: 8),
      ManagementStatRow(cards: [
        ManagementStatCard(
          label: 'Tổng quỹ tiền mặt',
          value: formatDecimalMoney(centsToDecimalMoney(_cashFundCents)),
          icon: Icons.account_balance_wallet_outlined,
          valueColor: AppTheme.accent,
        ),
        ManagementStatCard(
          label: 'Số phiếu thu/chi',
          value: '$_voucherInCount / $_voucherOutCount',
          icon: Icons.receipt_long_outlined,
        ),
      ]),
      const SizedBox(height: 12),
      if (_canManage) _buildVoucherButtons('CASH'),
      if (_voucherError != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(_voucherError!,
              style: const TextStyle(fontSize: 11, color: AppTheme.danger)),
        ),
      if (_snapshot.truncated)
        const Padding(
          padding: EdgeInsets.only(bottom: 8),
          child: Text('Dữ liệu quá lớn, đã giới hạn số ca/giao dịch tải về.',
              style: TextStyle(fontSize: 10.5, color: AppTheme.subtle)),
        ),
      const SizedBox(height: 16),
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('Phiếu thu/chi', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(height: 8),
      _buildEntryList(_cashEntries),
      const SizedBox(height: 16),
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('Ca tiền mặt', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(height: 8),
      if (_snapshot.shifts.isEmpty)
        _emptyCard('Chưa có ca tiền mặt trong kỳ này.')
      else
        ..._snapshot.shifts.map(_buildShiftCard),
    ];
  }

  List<Widget> _buildBankTab() {
    if (!_canReadOrders) {
      return [
        _emptyCard('Bạn cần quyền orders.read để xem phiếu thu ngân hàng.'),
      ];
    }
    return [
      ManagementStatRow(cards: [
        ManagementStatCard(
          label: 'Thu từ bán hàng',
          value: formatDecimalMoney(centsToDecimalMoney(_bankOrderPaymentsCents)),
          icon: Icons.qr_code_rounded,
          valueColor: AppTheme.accent,
        ),
        ManagementStatCard(
          label: 'Phiếu thu/chi ngân hàng',
          value: '${formatDecimalMoney(centsToDecimalMoney(_bankVoucherInCents))} / '
              '${formatDecimalMoney(centsToDecimalMoney(_bankVoucherOutCents))}',
          icon: Icons.receipt_long_outlined,
        ),
      ]),
      const SizedBox(height: 8),
      ManagementStatRow(cards: [
        ManagementStatCard(
          label: 'Số dư ngân hàng',
          value: formatDecimalMoney(centsToDecimalMoney(_bankPaymentsCents)),
          valueColor: AppTheme.accent,
        ),
        ManagementStatCard(
          label: 'Tổng dòng',
          value: '${_bankEntries.length}',
        ),
      ]),
      const SizedBox(height: 12),
      if (_canManage) _buildVoucherButtons('BANK'),
      if (_voucherError != null) ...[
        const SizedBox(height: 8),
        Text(_voucherError!, style: const TextStyle(fontSize: 11, color: AppTheme.danger)),
      ],
      if (_orderError != null) ...[
        const SizedBox(height: 8),
        Text(_orderError!, style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
      ],
      const SizedBox(height: 16),
      _buildEntryList(_bankEntries),
    ];
  }

  List<Widget> _buildTotalTab() {
    return [
      ManagementStatRow(cards: [
        ManagementStatCard(
            label: 'Đầu kỳ',
            value: formatDecimalMoney(centsToDecimalMoney(_snapshot.openingCents))),
        ManagementStatCard(
            label: 'Tiền mặt',
            value: formatDecimalMoney(centsToDecimalMoney(_cashFundCents))),
        ManagementStatCard(
            label: 'Ngân hàng',
            value: formatDecimalMoney(centsToDecimalMoney(_bankPaymentsCents))),
      ]),
      const SizedBox(height: 8),
      ManagementStatRow(cards: [
        ManagementStatCard(
          label: 'Tổng quỹ',
          value: formatDecimalMoney(centsToDecimalMoney(_totalFundCents)),
          icon: Icons.account_balance_rounded,
          valueColor: AppTheme.accent,
        ),
        ManagementStatCard(
          label: 'Thu khác',
          value: formatDecimalMoney(centsToDecimalMoney(_voucherInCents)),
        ),
      ]),
      const SizedBox(height: 12),
      const Text(
        'Tổng quỹ = đầu kỳ + bán tiền mặt + phiếu thu/chi + thu bán ngân hàng + phiếu ngân hàng.',
        style: TextStyle(fontSize: 10.5, color: AppTheme.subtle),
      ),
      const SizedBox(height: 16),
      const Align(
        alignment: Alignment.centerLeft,
        child: Text('Biến động gần đây',
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(height: 8),
      _buildEntryList([..._cashEntries, ..._bankEntries]
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt))),
    ];
  }

  Widget _buildVoucherButtons(String fundType) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _createVoucher('IN', fundType),
            icon: const Icon(Icons.arrow_downward_rounded, size: 16),
            label: const Text('Phiếu thu'),
            style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.success, side: const BorderSide(color: AppTheme.success)),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => _createVoucher('OUT', fundType),
            icon: const Icon(Icons.arrow_upward_rounded, size: 16),
            label: const Text('Phiếu chi'),
            style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.danger, side: const BorderSide(color: AppTheme.danger)),
          ),
        ),
      ],
    );
  }

  Widget _emptyCard(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 26),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(text,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
    );
  }

  Widget _buildEntryList(List<DailyCashEntry> entries) {
    if (entries.isEmpty) return _emptyCard('Không có phiếu trong kỳ này.');
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        children: [
          for (var i = 0; i < entries.length && i < 40; i++) ...[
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
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(entries[i].paymentMethod,
                        style: const TextStyle(fontSize: 9.5, color: AppTheme.muted)),
                  ),
                ],
              ),
              subtitle: Text(
                '${entries[i].category}'
                '${entries[i].counterparty.isEmpty ? '' : ' · ${entries[i].counterparty}'}'
                ' · ${_formatDate(entries[i].createdAt)}',
                style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Text(
                '${entries[i].isIn ? '+' : '−'}${formatDecimalMoney(centsToDecimalMoney(entries[i].amountCents))}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: entries[i].isIn ? AppTheme.success : AppTheme.danger),
              ),
            ),
          ],
          if (entries.length > 40)
            Padding(
              padding: const EdgeInsets.all(10),
              child: Text('Hiển thị 40/${entries.length} phiếu.',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.subtle)),
            ),
        ],
      ),
    );
  }

  Widget _buildShiftCard(CashShiftItem shift) {
    final statusColor = shift.isOpen ? AppTheme.success : AppTheme.subtle;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          border: Border.all(color: AppTheme.border),
          boxShadow: AppTheme.softShadow,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.radiusCard),
            onTap: () => _openDetail(shift),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(shift.cashierName.isEmpty ? 'Ca tiền mặt' : shift.cashierName,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 3),
                      Text(_formatDate(shift.openedAt),
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
                      const SizedBox(height: 3),
                      Text('Đầu ca: ${formatDecimalMoney(shift.openingCash)}',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.subtle)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                  ),
                  child: Text(shift.isOpen ? 'Đang mở' : 'Đã đóng',
                      style: TextStyle(
                          fontSize: 10.5, fontWeight: FontWeight.w700, color: statusColor)),
                ),
              ],
            ),
          ),
        ),
        ),
      ),
    );
  }

  String _formatDate(String raw) {
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? '—' : _dateFmt.format(parsed.toLocal());
  }
}
