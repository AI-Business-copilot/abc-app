import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/core/utils/lot_handling_text.dart';
import 'package:abc_app/features/lots/models/lot_handling.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';

/// The lot as the quarantine dialog needs it: the ids to post to, and the label to read.
typedef QuarantineLot = ({String id, String lotId, String lotNumber, String sku});

/// Asks the staff to confirm the units they pulled off the shelf, and why: near expiry or
/// defective. Returns the success message, or null when nothing was saved.
///
/// Near-expiry units can still go back to the supplier when the lot is eligible; defective ones
/// cannot, so they are counted apart. The dialog also shows the history of both.
Future<String?> showQuarantineDialog(
  BuildContext context, {
  required LotHandling handling,
  required QuarantineLot lot,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _QuarantineDialog(handling: handling, lot: lot),
  );
}

class _QuarantineDialog extends StatefulWidget {
  const _QuarantineDialog({required this.handling, required this.lot});

  final LotHandling handling;
  final QuarantineLot lot;

  @override
  State<_QuarantineDialog> createState() => _QuarantineDialogState();
}

class _QuarantineDialogState extends State<_QuarantineDialog> {
  final _service = LotsService();
  final _noteController = TextEditingController();
  bool _showNote = false;
  final _quantityController = TextEditingController();

  late QuarantineReason _reason;
  bool _busy = false;
  String? _error;
  List<LotHistoryEvent>? _history;

  /// The units still on the shelf, not quarantined.
  int get _onShelf => (widget.handling.stock - widget.handling.quarantined).clamp(0, 1 << 30);

  /// The units already broken: they left the sellable count, so they cannot be marked again.
  int get _broken => widget.handling.defective > widget.handling.broken
      ? widget.handling.defective
      : widget.handling.broken;

  int get _limit => _reason == QuarantineReason.defective
      ? (widget.handling.stock - _broken).clamp(0, 1 << 30)
      : _onShelf;

  @override
  void initState() {
    super.initState();
    _reason = _onShelf > 0 ? QuarantineReason.nearExpiry : QuarantineReason.defective;
    _quantityController.text = '${_reason == QuarantineReason.nearExpiry ? _onShelf : _limit}';
    _loadHistory();
  }

  @override
  void dispose() {
    _noteController.dispose();
    _quantityController.dispose();
    super.dispose();
  }

  Future<void> _loadHistory() async {
    try {
      final rows = await _service.getLotHandlingHistory(widget.lot.lotId, widget.lot.id);
      if (mounted) setState(() => _history = rows);
    } catch (_) {
      if (mounted) setState(() => _history = const []);
    }
  }

  void _chooseReason(QuarantineReason reason) {
    setState(() {
      _reason = reason;
      _error = null;
      // Keep what was typed when it still fits; otherwise offer the most that can be quarantined.
      final typed = int.tryParse(_quantityController.text.trim());
      if (typed == null || typed <= 0 || typed > _limit) _quantityController.text = '$_limit';
    });
  }

  Future<void> _submit() async {
    final value = int.tryParse(_quantityController.text.trim());
    if (value == null || value <= 0) {
      setState(() => _error = 'Số lượng cách ly phải là số nguyên lớn hơn 0.');
      return;
    }
    if (value > _limit) {
      setState(() => _error = _reason == QuarantineReason.defective
          ? 'Lô còn ${widget.handling.stock} đơn vị, đã ghi nhận $_broken hàng lỗi, nên chỉ ghi nhận thêm tối đa $_limit đơn vị lỗi.'
          : 'Chỉ còn $_onShelf đơn vị trên kệ chưa cách ly.');
      return;
    }
    if (_noteController.text.length > 100) {
      setState(() => _error = 'Ghi chú tối đa 100 ký tự.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await _service.quarantineLot(
        widget.lot.lotId,
        widget.lot.id,
        quantity: value,
        reason: _reason,
        note: _noteController.text,
      );
      final what = _reason == QuarantineReason.defective ? '$value đơn vị hàng lỗi' : '$value đơn vị';
      final state = (result['quarantine'] as Map?)?['state']?.toString();
      final stock = (result['quarantine'] as Map?)?['stock'];
      final total = (result['quarantine'] as Map?)?['quantity'];
      if (!mounted) return;
      Navigator.of(context).pop(
        state == 'FULL'
            ? 'Đã cách ly $what lô ${widget.lot.lotNumber}; toàn bộ ${stock ?? value} đơn vị còn lại đã ở khu cách ly.'
            : 'Đã cách ly thêm $what lô ${widget.lot.lotNumber} (tổng ${total ?? '?'}/${stock ?? '?'}).',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.handling;
    final limit = _limit;
    final typed = int.tryParse(_quantityController.text.trim());
    final fromQuarantine =
        _reason == QuarantineReason.defective && typed != null && typed > _onShelf
            ? (typed < limit ? typed : limit) - _onShelf
            : 0;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        'Cách ly lô ${widget.lot.lotNumber} · ${widget.lot.sku}',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Gỡ hàng của lô khỏi kệ bán, để riêng ở khu cách ly, rồi xác nhận số lượng đã gỡ. '
                'Hàng cách ly vì cận date vẫn có thể trả nhà cung cấp nếu lô đủ điều kiện; hàng lỗi '
                'được tính riêng và không trả NCC theo chính sách cận date.',
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  _Tile(label: 'Đã trả NCC', value: h.returnedQuantity),
                  _Tile(label: 'Còn lại', value: h.stock),
                  _Tile(label: 'Đã cách ly', value: h.quarantined, note: h.defective > 0 ? '${h.defective} lỗi' : null),
                  _Tile(label: 'Trên kệ', value: _onShelf),
                  _Tile(label: 'Trả được', value: h.returnInfo.returnableQty),
                ],
              ),
              if (h.canReturnNow) ...[
                const SizedBox(height: 10),
                MessageBanner(
                  message: 'Lô đang đủ điều kiện trả NCC, còn trả được ${h.returnInfo.returnableQty} đơn vị. '
                      'Hàng còn tốt nên tạo phiếu trả nhà cung cấp; chỉ cách ly phần hàng lỗi hoặc phần chưa trả kịp.',
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                MessageBanner(message: _error!, isError: true),
              ],
              const SizedBox(height: 10),
              const Text('Lý do cách ly', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              RadioGroup<QuarantineReason>(
                groupValue: _reason,
                onChanged: (value) {
                  if (_busy || value == null) return;
                  if (value == QuarantineReason.nearExpiry && _onShelf <= 0) return;
                  _chooseReason(value);
                },
                child: Column(children: [
                  RadioListTile<QuarantineReason>(
                    value: QuarantineReason.nearExpiry,
                    enabled: !_busy && _onShelf > 0,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Cận date (vẫn trả NCC được nếu đủ điều kiện)', style: TextStyle(fontSize: 12.5)),
                  ),
                  RadioListTile<QuarantineReason>(
                    value: QuarantineReason.defective,
                    enabled: !_busy,
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Hàng lỗi (không trả NCC)', style: TextStyle(fontSize: 12.5)),
                  ),
                ]),
              ),
              TextField(
                controller: _quantityController,
                enabled: !_busy && limit > 0,
                keyboardType: TextInputType.number,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  labelText: _reason == QuarantineReason.defective
                      ? 'Số lượng hàng lỗi vừa cách ly'
                      : 'Số lượng vừa cách ly',
                  helperText: _reason == QuarantineReason.defective
                      ? 'Tối đa $limit. Lấy từ hàng trên kệ trước. Số lượng này bị trừ khỏi phần dùng được của lô.'
                          '${fromQuarantine > 0 ? ' $fromQuarantine đơn vị sẽ chuyển từ hàng cách ly cận date sang hàng lỗi.' : ''}'
                      : 'Mặc định là toàn bộ phần còn trên kệ. Có thể cách ly dần nhiều lần.',
                  helperMaxLines: 3,
                ),
              ),
              const SizedBox(height: 8),
              if (!_showNote)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => setState(() => _showNote = true),
                  icon: const Icon(Icons.note_add_rounded, size: 18),
                  label: const Text('Thêm ghi chú'),
                )
              else ...[
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Ghi chú (không bắt buộc)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                                _noteController.clear();
                                _showNote = false;
                              }),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
                TextField(
                  controller: _noteController,
                  maxLength: 100,
                  enabled: !_busy,
                  decoration: InputDecoration(
                    hintText: _reason == QuarantineReason.defective
                        ? 'Ví dụ: móp vỏ, rò rỉ'
                        : 'Ví dụ: để ở kệ cách ly số 2',
                  ),
                ),
              ],
              const SizedBox(height: 4),
              const Text('Lịch sử xử lý', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              if (_history == null)
                const Text('Đang tải…', style: TextStyle(fontSize: 11, color: AppTheme.muted))
              else if (_history!.isEmpty)
                const Text('Chưa cách ly hay trả NCC lần nào.', style: TextStyle(fontSize: 11, color: AppTheme.muted))
              else
                for (final event in _history!)
                  Text(
                    event.isReturn
                        ? '${lotDayText(event.createdAt?.toIso8601String())} · ${event.createdBy} trả NCC ${event.quantity}'
                            '${event.returnCode == null ? '' : ' · phiếu ${event.returnCode}'}'
                        : '${lotDayText(event.createdAt?.toIso8601String())} · ${event.createdBy} cách ly ${event.quantity}'
                            '${event.reason == 'DEFECTIVE' ? ' hàng lỗi' : ' (cận date)'} · tổng ${event.totalAfter}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Hủy', style: TextStyle(color: AppTheme.muted)),
        ),
        ElevatedButton(
          onPressed: _busy || limit <= 0 ? null : _submit,
          child: Text(_busy ? 'Đang lưu…' : 'Xác nhận đã cách ly'),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, this.note});

  final String label;
  final int value;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.muted)),
          Text('$value', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
          if (note != null) Text(note!, style: const TextStyle(fontSize: 9.5, color: AppTheme.muted)),
        ],
      ),
    );
  }
}
