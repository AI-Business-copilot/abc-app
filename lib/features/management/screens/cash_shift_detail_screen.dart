import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import '../models/cashbook_model.dart';
import '../services/cashbook_service.dart';

class CashShiftDetailScreen extends StatefulWidget {
  final CashShiftItem shift;
  const CashShiftDetailScreen({super.key, required this.shift});

  @override
  State<CashShiftDetailScreen> createState() => _CashShiftDetailScreenState();
}

class _CashShiftDetailScreenState extends State<CashShiftDetailScreen> {
  final _service = CashbookService();
  final _dateFmt = DateFormat('dd/MM/yyyy HH:mm');

  CashTransactionPage _page = const CashTransactionPage(
    items: [],
    page: 1,
    pageSize: 20,
    total: 0,
    totalPages: 1,
  );
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;

  bool get _canManage => AuthService.hasPermission('cash.shift.manage');
  bool get _isOpen => widget.shift.isOpen;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool append = false}) async {
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    final nextPage = append ? _page.page + 1 : 1;
    try {
      final result = await _service.getTransactions(widget.shift.id, page: nextPage);
      if (!mounted) return;
      setState(() {
        _page = append
            ? CashTransactionPage(
                items: [..._page.items, ...result.items],
                page: result.page,
                pageSize: result.pageSize,
                total: result.total,
                totalPages: result.totalPages,
              )
            : result;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _service.messageOf(e));
    } finally {
      if (mounted) setState(() { _loading = false; _loadingMore = false; });
    }
  }

  Future<void> _recordTransaction() async {
    if (!_canManage || !_isOpen) return;
    String type = 'IN';
    String category = 'OTHER_IN';
    final amountCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool saving = false;
    String? dialogError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final inCategories = const {'OTHER_IN': 'Thu khác'};
          final outCategories = const {
            'CASH_EXPENSE': 'Chi phí',
            'CUSTOMER_REFUND': 'Hoàn tiền khách',
            'OTHER_OUT': 'Chi khác',
          };
          final categories = type == 'IN' ? inCategories : outCategories;
          if (!categories.containsKey(category)) category = categories.keys.first;
          return AlertDialog(
            backgroundColor: AppTheme.surface,
            title: const Text('Ghi nhận thu / chi'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    // ignore: deprecated_member_use
                    value: type,
                    decoration: const InputDecoration(labelText: 'Loại', isDense: true),
                    items: const [
                      DropdownMenuItem(value: 'IN', child: Text('Thu vào')),
                      DropdownMenuItem(value: 'OUT', child: Text('Chi ra')),
                    ],
                    onChanged: (v) => setDialogState(() {
                      type = v ?? 'IN';
                      category = type == 'IN' ? 'OTHER_IN' : 'CASH_EXPENSE';
                    }),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('cat-$type-$category'),
                    // ignore: deprecated_member_use
                    value: category,
                    decoration: const InputDecoration(labelText: 'Danh mục', isDense: true),
                    items: categories.entries
                        .map((e) => DropdownMenuItem(value: e.key, child: Text(e.value)))
                        .toList(),
                    onChanged: (v) => setDialogState(() => category = v ?? category),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Số tiền *', suffixText: 'đ', isDense: true),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: notesCtrl,
                    decoration: const InputDecoration(labelText: 'Ghi chú', isDense: true),
                  ),
                  if (dialogError != null) ...[
                    const SizedBox(height: 10),
                    Text(dialogError!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
              FilledButton(
                onPressed: saving
                    ? null
                    : () async {
                        final raw = amountCtrl.text.trim().replaceAll(',', '');
                        if (raw.isEmpty) {
                          setDialogState(() => dialogError = 'Nhập số tiền.');
                          return;
                        }
                        setDialogState(() => saving = true);
                        try {
                          await _service.recordTransaction(
                            shiftId: widget.shift.id,
                            transactionType: type,
                            category: category,
                            amount: raw,
                            notes: notesCtrl.text,
                          );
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
                child: Text(saving ? 'Đang lưu…' : 'Lưu'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && mounted) {
      _message('Đã ghi nhận giao dịch.');
      _load();
    }
  }

  Future<void> _closeShift() async {
    if (!_canManage || !_isOpen) return;
    final actualCtrl = TextEditingController();
    final explainCtrl = TextEditingController();
    bool saving = false;
    String? dialogError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Đóng ca'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: actualCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Tiền thực tế đếm được *', suffixText: 'đ', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: explainCtrl,
                  decoration: const InputDecoration(labelText: 'Giải trình chênh lệch (nếu có)', isDense: true),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(dialogError!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.danger),
              onPressed: saving
                  ? null
                  : () async {
                      final raw = actualCtrl.text.trim().replaceAll(',', '');
                      if (raw.isEmpty) {
                        setDialogState(() => dialogError = 'Nhập tiền thực tế.');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        await _service.closeShift(
                          shiftId: widget.shift.id,
                          actualCash: raw,
                          explanation: explainCtrl.text,
                        );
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
              child: Text(saving ? 'Đang đóng…' : 'Đóng ca'),
            ),
          ],
        ),
      ),
    );
    if (ok == true && mounted) {
      _message('Đã đóng ca.');
      Navigator.of(context).pop();
    }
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

  String _categoryLabel(String cat) {
    switch (cat) {
      case 'OTHER_IN': return 'Thu khác';
      case 'CASH_EXPENSE': return 'Chi phí';
      case 'CUSTOMER_REFUND': return 'Hoàn tiền khách';
      case 'OTHER_OUT': return 'Chi khác';
      default: return cat;
    }
  }

  @override
  Widget build(BuildContext context) {
    final shift = widget.shift;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Chi tiết ca'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loading ? null : _load),
        ],
      ),
      floatingActionButton: _isOpen && _canManage
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FloatingActionButton.small(
                  heroTag: 'record',
                  onPressed: _recordTransaction,
                  backgroundColor: AppTheme.accent,
                  foregroundColor: Colors.white,
                  child: const Icon(Icons.add_rounded),
                ),
                const SizedBox(height: 10),
                FloatingActionButton.extended(
                  heroTag: 'close',
                  onPressed: _closeShift,
                  backgroundColor: AppTheme.danger,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.lock_outline_rounded),
                  label: const Text('Đóng ca'),
                ),
              ],
            )
          : null,
      body: RefreshIndicator(
        color: AppTheme.accent,
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 120),
          children: [
            _buildShiftInfo(shift),
            const SizedBox(height: 14),
            Text('Giao dịch (${_page.total})',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary)),
            const SizedBox(height: 8),
            _buildTransactions(),
          ],
        ),
      ),
    );
  }

  Widget _buildShiftInfo(CashShiftItem shift) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: AppTheme.border)),
      child: Padding(
        padding: const EdgeInsets.all(13),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(shift.cashierName.isEmpty ? 'Ca tiền mặt' : shift.cashierName,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: (shift.isOpen ? const Color(0xFF059669) : AppTheme.subtle).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(shift.isOpen ? 'Đang mở' : 'Đã đóng',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: shift.isOpen ? const Color(0xFF059669) : AppTheme.subtle)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _infoRow('Mở lúc', _fmtDate(shift.openedAt)),
            if (shift.closedAt.isNotEmpty) _infoRow('Đóng lúc', _fmtDate(shift.closedAt)),
            _infoRow('Tiền đầu ca', formatDecimalMoney(shift.openingCash)),
            if (shift.systemExpectedCash.isNotEmpty) _infoRow('Tiền hệ thống', formatDecimalMoney(shift.systemExpectedCash)),
            if (shift.actualCash.isNotEmpty) _infoRow('Tiền thực tế', formatDecimalMoney(shift.actualCash)),
            if (shift.differenceCash.isNotEmpty) _infoRow('Chênh lệch', formatDecimalMoney(shift.differenceCash)),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(width: 110, child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted))),
          Expanded(child: Text(value, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
        ],
      ),
    );
  }

  Widget _buildTransactions() {
    if (_loading && _page.items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent)),
      );
    }
    if (_error != null && _page.items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(_error!, style: const TextStyle(color: AppTheme.muted)),
      );
    }
    if (_page.items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: Text('Chưa có giao dịch', style: TextStyle(color: AppTheme.muted))),
      );
    }

    return Column(
      children: [
        ..._page.items.map((tx) {
          final isIn = tx.isIn;
          final color = isIn ? const Color(0xFF047857) : const Color(0xFFDC2626);
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: AppTheme.border)),
            child: ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: color.withValues(alpha: 0.12),
                child: Icon(isIn ? Icons.south_west_rounded : Icons.north_east_rounded, size: 16, color: color),
              ),
              title: Text(_categoryLabel(tx.category), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              subtitle: Text(
                [_fmtDate(tx.createdAt), if (tx.notes.isNotEmpty) tx.notes, if (tx.createdByName.isNotEmpty) tx.createdByName].join(' · '),
                style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
              trailing: Text(
                '${isIn ? '+' : '-'}${formatDecimalMoney(tx.amount)}',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: color),
              ),
            ),
          );
        }),
        if (_page.hasMore)
          OutlinedButton(
            onPressed: _loadingMore ? null : () => _load(append: true),
            child: Text(_loadingMore ? 'Đang tải...' : 'Tải thêm'),
          ),
      ],
    );
  }
}
