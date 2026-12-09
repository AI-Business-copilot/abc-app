import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/lot_handling_text.dart';
import 'package:abc_app/features/lots/models/lot_handling.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';

class LotHandlingPanel extends StatefulWidget {
  const LotHandlingPanel({super.key, required this.lot, this.onCreateScrap});
  final LotItem lot;
  final VoidCallback? onCreateScrap;
  @override State<LotHandlingPanel> createState() => _LotHandlingPanelState();
}

class _LotHandlingPanelState extends State<LotHandlingPanel> {
  final service = LotsService();
  LotHandling? handling;
  List<LotHistoryEvent> history = const [];
  bool loading = true;
  String? error;

  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final value = await service.getLotHandling(widget.lot.lotId, widget.lot.id);
      final rows = await service.getLotHandlingHistory(widget.lot.lotId, widget.lot.id);
      if (mounted) setState(() { handling = value; history = rows; loading = false; });
    } catch (e) { if (mounted) setState(() { error = 'Không tải được tình hình xử lý lô.'; loading = false; }); }
  }

  Future<void> _quarantine() async {
    final h = handling; if (h == null) return;
    var reason = h.onShelf > 0 ? QuarantineReason.nearExpiry : QuarantineReason.defective;
    var quantity = h.limitFor(reason);
    final note = TextEditingController();
    final result = await showDialog<bool>(context: context, builder: (context) => StatefulBuilder(builder: (context, setDialog) {
      final limit = h.limitFor(reason);
      if (quantity > limit) quantity = limit;
      return AlertDialog(
        title: Text('Cách ly lô ${widget.lot.lotNumber}'),
        content: SingleChildScrollView(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Gỡ hàng khỏi kệ bán, để riêng ở khu cách ly, rồi xác nhận số lượng.'),
          const SizedBox(height: 12),
          DropdownButtonFormField<QuarantineReason>(value: reason, decoration: const InputDecoration(labelText: 'Lý do'), items: QuarantineReason.values.map((r) => DropdownMenuItem(value: r, child: Text(r.label))).toList(), onChanged: (v) { if (v != null) setDialog(() { reason = v; quantity = h.limitFor(v); }); }),
          Text('Tối đa $limit đơn vị', style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          TextFormField(initialValue: '$quantity', keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Số lượng'), onChanged: (v) => quantity = int.tryParse(v) ?? 0),
          TextField(controller: note, maxLength: 500, decoration: const InputDecoration(labelText: 'Ghi chú (không bắt buộc)')),
        ])),
        actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Hủy')), ElevatedButton(onPressed: limit <= 0 ? null : () async { if (quantity <= 0 || quantity > limit) return; await service.quarantineLot(widget.lot.lotId, widget.lot.id, quantity: quantity, reason: reason, note: note.text); if (context.mounted) Navigator.pop(context, true); }, child: const Text('Xác nhận'))],
      );
    }));
    note.dispose();
    if (result == true) _load();
  }

  @override Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Text(error!, style: const TextStyle(color: AppTheme.danger));
    final h = handling; if (h == null) return const Text('Chưa có thông tin xử lý của lô.');
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Xử lý lô hàng', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _Tile('Đã trả NCC', '${h.returnedQuantity}'), _Tile('Còn lại', '${h.stock}'), _Tile('Đã cách ly', '${h.quarantined}', note: h.defective > 0 ? '${h.defective} lỗi' : null), _Tile('Trên kệ', '${h.onShelf}'), _Tile('Trả được', '${h.returnInfo.returnableQty}'),
      ]),
      const SizedBox(height: 10),
      Text(markLine(h), style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      Text('${lotReturnStatusLabels[h.returnInfo.status] ?? h.returnInfo.status}: ${returnTermsLine(h.returnInfo)}', style: const TextStyle(fontSize: 12)),
      Text(quarantineLine(h), style: const TextStyle(fontSize: 12)),
      if (returnedLine(h) != null) Text(returnedLine(h)!, style: const TextStyle(fontSize: 12)),
      if (h.canQuarantine) Align(alignment: Alignment.centerRight, child: OutlinedButton.icon(onPressed: _quarantine, icon: const Icon(Icons.lock_outline), label: Text(quarantineButtonText(h)))),
      if (h.stage == 'EXPIRED' && widget.onCreateScrap != null) Align(alignment: Alignment.centerRight, child: ElevatedButton.icon(onPressed: widget.onCreateScrap, icon: const Icon(Icons.delete_outline), label: const Text('Tạo phiếu hủy'))),
      const Divider(), const Text('Lịch sử xử lý', style: TextStyle(fontWeight: FontWeight.w700)),
      if (history.isEmpty) const Text('Chưa cách ly hay trả NCC lần nào.', style: TextStyle(fontSize: 12, color: AppTheme.muted)),
      for (final event in history) Text('${event.createdAt ?? ''} · ${event.createdBy} · ${event.isReturn ? 'trả NCC' : 'cách ly'} ${event.quantity}${event.note == null ? '' : ' · ${event.note}'}', style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
    ])));
  }
}
class _Tile extends StatelessWidget { const _Tile(this.label, this.value, {this.note}); final String label, value; final String? note; @override Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(8), color: AppTheme.background, child: Column(children: [Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.muted)), Text(value, style: const TextStyle(fontWeight: FontWeight.w800)), if (note != null) Text(note!, style: const TextStyle(fontSize: 10))])); }
