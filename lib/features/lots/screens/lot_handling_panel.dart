import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/lot_handling_text.dart';
import 'package:abc_app/features/lots/models/lot_handling.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/screens/quarantine_dialog.dart';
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
    final done = await showQuarantineDialog(
      context,
      handling: h,
      lot: (id: widget.lot.id, lotId: widget.lot.lotId, lotNumber: widget.lot.lotNumber, sku: widget.lot.variant.sku),
    );
    if (done != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
      _load();
    }
  }

  @override Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) return Text(error!, style: const TextStyle(color: AppTheme.danger));
    final h = handling; if (h == null) return const Text('Chưa có thông tin xử lý của lô.');
    final cap = capLine(h.returnInfo);
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('Xử lý lô hàng', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary)),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _Tile('Đã trả NCC', '${h.returnedQuantity}', note: h.returned['slips'] == null ? null : '${h.returned['slips']} phiếu'),
        _Tile('Còn lại', '${h.stock}'),
        _Tile('Đã cách ly', '${h.quarantined}', note: h.defective > 0 ? '${h.defective} lỗi' : null),
        _Tile('Trên kệ', '${h.onShelf}'),
        _Tile('Trả được', '${h.returnInfo.returnableQty}'),
      ]),
      const SizedBox(height: 10),
      Text(markLine(h), style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      Text(supplierLine(h.returnInfo), style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
      Text('${lotReturnStatusLabels[h.returnInfo.status] ?? h.returnInfo.status}: ${returnTermsLine(h.returnInfo)}', style: const TextStyle(fontSize: 12)),
      if (cap != null) Text(cap, style: const TextStyle(fontSize: 12)),
      Text(quarantineLine(h), style: const TextStyle(fontSize: 12)),
      if (h.returnInfo.status == 'ELIGIBLE')
        Text(
          'Có thể trả ngay: ${h.returnInfo.returnableQty} đơn vị${h.defective > 0 ? ' (không tính ${h.defective} hàng lỗi đã cách ly)' : ''}.',
          style: const TextStyle(fontSize: 12),
        ),
      Text('Việc tiếp theo: ${lotNextActionLabels[h.nextAction] ?? h.nextAction}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
      if (returnedLine(h) != null) Text(returnedLine(h)!, style: const TextStyle(fontSize: 12)),
      if (h.canQuarantine) Align(alignment: Alignment.centerRight, child: OutlinedButton.icon(onPressed: _quarantine, icon: const Icon(Icons.lock_outline), label: Text(quarantineButtonText(h)))),
      if (widget.onCreateScrap != null) Align(alignment: Alignment.centerRight, child: ElevatedButton.icon(onPressed: widget.onCreateScrap, icon: const Icon(Icons.delete_outline), label: const Text('Tạo phiếu hủy'))),
      const Divider(), const Text('Lịch sử xử lý', style: TextStyle(fontWeight: FontWeight.w700)),
      if (history.isEmpty) const Text('Chưa cách ly hay trả NCC lần nào.', style: TextStyle(fontSize: 12, color: AppTheme.muted)),
      for (final event in history)
        Text(
          event.isReturn
              ? '${lotDayText(event.createdAt?.toIso8601String())} · ${event.createdBy} · trả NCC ${event.quantity}'
                  '${event.supplierName == null ? '' : ' cho ${event.supplierName}'} · phiếu ${event.returnCode ?? '—'}'
                  '${event.status == 'CANCELLED' ? ' (đã hủy)' : ''}'
              : '${lotDayText(event.createdAt?.toIso8601String())} · ${event.createdBy} · cách ly ${event.quantity}'
                  '${event.reason == 'DEFECTIVE' ? ' hàng lỗi' : ' (cận date)'} · tổng sau ${event.totalAfter}'
                  '${event.note == null ? '' : ' · ${event.note}'}',
          style: TextStyle(
            fontSize: 11.5,
            color: event.isReturn && event.status == 'CANCELLED' ? AppTheme.subtle : AppTheme.muted,
          ),
        ),
    ])));
  }
}
class _Tile extends StatelessWidget { const _Tile(this.label, this.value, {this.note}); final String label, value; final String? note; @override Widget build(BuildContext context) => Container(padding: const EdgeInsets.all(8), color: AppTheme.background, child: Column(children: [Text(label, style: const TextStyle(fontSize: 10, color: AppTheme.muted)), Text(value, style: const TextStyle(fontWeight: FontWeight.w800)), if (note != null) Text(note!, style: const TextStyle(fontSize: 10))])); }
