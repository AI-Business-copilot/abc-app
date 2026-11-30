import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import '../models/cashbook_model.dart';
import '../services/cashbook_service.dart';
import 'cash_shift_detail_screen.dart';

class CashbookScreen extends StatefulWidget {
  const CashbookScreen({super.key});

  @override
  State<CashbookScreen> createState() => _CashbookScreenState();
}

class _CashbookScreenState extends State<CashbookScreen> {
  final _service = CashbookService();
  final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');

  CashShiftPage _page = const CashShiftPage(
    currentShift: null,
    shifts: [],
    page: 1,
    pageSize: 10,
    total: 0,
    totalPages: 1,
  );
  bool _loading = false;
  String? _error;

  bool get _canRead => AuthService.hasPermission('cash.shift.read');
  bool get _canManage => AuthService.hasPermission('cash.shift.manage');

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
    });
    try {
      final result = await _service.getSummary();
      if (!mounted) return;
      setState(() => _page = result);
    } catch (e) {
      if (mounted) setState(() => _error = _service.messageOf(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openShift() async {
    if (!_canManage) {
      _message('Bạn cần quyền cash.shift.manage để mở ca.');
      return;
    }
    final amountCtrl = TextEditingController(text: '0');
    bool saving = false;
    String? dialogError;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Mở ca tiền mặt'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: amountCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Tiền đầu ca *',
                  suffixText: 'đ',
                  isDense: true,
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(dialogError!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      final raw = amountCtrl.text.trim().replaceAll(',', '');
                      if (raw.isEmpty) {
                        setDialogState(() => dialogError = 'Nhập tiền đầu ca.');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        await _service.openShift(openingCash: raw);
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            saving = false;
                            dialogError = _service.messageOf(e);
                          });
                        }
                      }
                    },
              child: Text(saving ? 'Đang mở…' : 'Mở ca'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      _message('Đã mở ca tiền mặt.');
      _load();
    }
  }

  Future<void> _openDetail(CashShiftItem shift) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => CashShiftDetailScreen(shift: shift)),
    );
    if (mounted) _load();
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  String _fmtDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '—';
    return _dateFmt.format(dt.toLocal());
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
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loading ? null : _load),
        ],
      ),
      floatingActionButton: _canManage && _page.currentShift == null
          ? FloatingActionButton.extended(
              onPressed: _openShift,
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.play_circle_outline_rounded),
              label: const Text('Mở ca'),
            )
          : null,
      body: _buildBody(),
    );
  }

  Widget _buildBody() {
    if (_loading && _page.shifts.isEmpty && _page.currentShift == null) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent));
    }
    if (_error != null && _page.shifts.isEmpty && _page.currentShift == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 38, color: AppTheme.subtle),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.muted)),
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
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        children: [
          if (_page.currentShift != null) _buildCurrentShift(_page.currentShift!),
          if (_page.currentShift == null) _buildNoShift(),
          const SizedBox(height: 14),
          const Text('Lịch sử ca', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary)),
          const SizedBox(height: 8),
          if (_page.shifts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('Chưa có ca nào', style: TextStyle(color: AppTheme.muted))),
            )
          else
            ..._page.shifts.map(_buildShiftCard),
        ],
      ),
    );
  }

  Widget _buildNoShift() {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Icon(Icons.point_of_sale_outlined, size: 36, color: AppTheme.subtle),
            const SizedBox(height: 8),
            const Text('Chưa có ca đang mở', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              _canManage ? 'Bấm "Mở ca" để bắt đầu ghi nhận thu chi tiền mặt.' : 'Liên hệ người có quyền để mở ca.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrentShift(CashShiftItem shift) {
    return Card(
      margin: EdgeInsets.zero,
      color: const Color(0xFFECFDF5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFF86EFAC)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openDetail(shift),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF059669),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text('ĐANG MỞ', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Colors.white)),
                  ),
                  const Spacer(),
                  const Icon(Icons.chevron_right_rounded, color: AppTheme.muted),
                ],
              ),
              const SizedBox(height: 10),
              Text(shift.cashierName.isEmpty ? 'Ca hiện tại' : shift.cashierName,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.primary)),
              const SizedBox(height: 4),
              Text('Mở lúc: ${_fmtDate(shift.openedAt)}', style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _metric('Đầu ca', formatDecimalMoney(shift.openingCash))),
                  if (shift.systemExpectedCash.isNotEmpty)
                    Expanded(child: _metric('Tiền hệ thống', formatDecimalMoney(shift.systemExpectedCash))),
                ],
              ),
              if (!shift.cashDataComplete) ...[
                const SizedBox(height: 8),
                Text(
                  'Có ${shift.untrackedCashEventCount} giao dịch tiền mặt chưa được ghi nhận đầy đủ.',
                  style: const TextStyle(fontSize: 11.5, color: Color(0xFFB45309)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _metric(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary)),
      ],
    );
  }

  Widget _buildShiftCard(CashShiftItem shift) {
    final isOpen = shift.isOpen;
    final statusColor = isOpen ? const Color(0xFF059669) : AppTheme.subtle;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: AppTheme.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => _openDetail(shift),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shift.cashierName.isEmpty ? 'Ca tiền mặt' : shift.cashierName,
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 3),
                      Text(_fmtDate(shift.openedAt), style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
                      const SizedBox(height: 3),
                      Text('Đầu ca: ${formatDecimalMoney(shift.openingCash)}',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.subtle)),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    isOpen ? 'Đang mở' : 'Đã đóng',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: statusColor),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
