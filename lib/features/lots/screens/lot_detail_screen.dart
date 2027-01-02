import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/screens/assign_scrap_task_screen.dart';
import 'package:abc_app/features/lots/screens/lot_handling_panel.dart';
import 'package:abc_app/features/lots/screens/assign_shelf_screen.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';
import 'package:abc_app/features/scrap/screens/create_scrap_order_screen.dart';
import 'package:abc_app/features/scrap/screens/scrap_detail_screen.dart';

/// F08 — one lot item. Staff raise a scrap order for it when the goods are expired; creating
/// the order quarantines the lot on its own.
class LotDetailScreen extends StatefulWidget {
  const LotDetailScreen({super.key, required this.lotItem});

  final LotItem lotItem;

  @override
  State<LotDetailScreen> createState() => _LotDetailScreenState();
}

class _LotDetailScreenState extends State<LotDetailScreen> {
  final _service = LotsService();

  late LotItem _lot = widget.lotItem;

  Future<void> _refresh() async {
    try {
      final batch = await _service.getLot(_lot.lotId);
      final updated = batch.items.where((item) => item.id == _lot.id).toList();
      if (!mounted) return;
      if (updated.isNotEmpty) {
        setState(() => _lot = updated.first);
      }
    } catch (_) {
      // Keep the copy we already have: the screen still shows the last known state.
    }
  }

  Future<void> _createScrapOrder() async {
    final locked = await _confirmNotAuditLocked('tạo phiếu hủy hàng');
    if (!mounted) return;
    if (locked) return;
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreateScrapOrderScreen(lotItem: _lot),
      ),
    );
    if (!mounted) return;
    if (created == true) {
      await _refresh();
    }
  }

  /// The buttons stay visible while an audit runs, so tapping one explains which audit holds the
  /// lot instead of leaving the staff to guess why nothing happens.
  Future<bool> _confirmNotAuditLocked(String action) async {
    final lot = _lot;
    if (!lot.isLockedForAudit) return true;
    final code = lot.auditLock?.auditCode;
    final why = lot.auditLock?.isDraft == true
        ? 'vì lô này đang trong đợt kiểm kê nháp'
        : 'vì lô này còn trong kiểm kê';
    if (!mounted) return false;
    final ctx = context;
    await showDialog<void>(
      context: ctx,
      builder: (ctx) => AlertDialog(
        title: Text('Không thể $action'),
        content: Text('Không thể $action $why${code != null && code.isNotEmpty ? " (kiểm kê: $code)" : ""}.'),
        actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Đóng'))],
      ),
    );
    return false;
  }

  Future<void> _assignShelf() async {
    final assigned = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AssignShelfScreen(lotItem: _lot),
      ),
    );
    if (assigned == true) {
      await _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lot = _lot;
    final color = switch (lot.effectiveStatus) {
      LotStatus.healthy => AppTheme.success,
      LotStatus.warning => AppTheme.warning,
      LotStatus.unusable => AppTheme.danger,
      LotStatus.quarantined => AppTheme.accent,
      LotStatus.scrapped => AppTheme.muted,
    };
    // Only staff file scrap orders; the Owner reviews them instead. The evidence photos have to
    // come from the person standing in front of the goods.
    // The Owner may have handed this lot to one employee. A lot with a task belongs to that
    // employee, so the others cannot file the order for it.
    final assignedToMe = lot.scrapTask?.assignedToUserId == AuthService.userId;
    final assignedToOther = lot.scrapTask != null && !assignedToMe;
    final canCreateScrap = AuthService.isStaff &&
        AuthService.hasPermission(AppPermissions.scrapCreate) &&
        !assignedToOther &&
        !lot.isLockedForAudit &&
        !lot.scrapOrderBlocksNew &&
        (lot.damaged > 0 || lot.onHand > 0);
    // The Owner hands the lot over to one employee, who then files the scrap order.
    final canAssignTask =
        AuthService.isOwner && AuthService.hasPermission(AppPermissions.scrapAssign);
    // Putting goods on a shelf is a floor job, so the Owner can do it too. It is a separate
    // permission from the scrap order: putting a lot on a shelf never touches the stock.
    final canPlaceOnShelf = AuthService.hasPermission(AppPermissions.shelfManage) ||
        AuthService.hasPermission(AppPermissions.scrapCreate);

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text('Lô ${lot.lotNumber}'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lot.variant.productName,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'SKU: ${lot.variant.sku} • Lô ${lot.lotNumber}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 10),
                  StatusBadge(label: lot.effectiveStatus.label, color: color),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.border),
              ),
              child: Column(
                children: [
                  _DetailRow(
                    label: 'Hạn sử dụng',
                    value: formatDayMedium(lot.expirationDate),
                  ),
                  _DetailRow(
                    label: 'Ngày sản xuất',
                    value: formatDayMedium(lot.manufacturingDate),
                  ),
                  _DetailRow(label: 'Tồn có thể bán', value: '${lot.onHand}'),
                  _DetailRow(label: 'Hàng hư hỏng', value: '${lot.damaged}'),
                  // Where the goods sit, so anyone reading the lot knows which shelf to walk to.
                  _DetailRow(
                    label: 'Ô kệ',
                    value: lot.shelfCell?.label ?? 'Chưa gán ô kệ',
                  ),
                  _DetailRow(
                    label: 'Còn lại ngày',
                    value: lot.daysUntilExpiry <= 0
                        ? 'Quá hạn ${-lot.daysUntilExpiry} ngày'
                        : '${lot.daysUntilExpiry} ngày',
                  ),
                  if (lot.barcode != null && lot.barcode!.isNotEmpty)
                    _DetailRow(label: 'Mã tem', value: lot.barcode!),
                  if (lot.quarantineQty != null)
                    _DetailRow(label: 'Đang cách ly', value: '${lot.quarantineQty}'),
                  if (lot.quarantinedAt != null)
                    _DetailRow(
                      label: 'Cách ly lúc',
                      value: formatDateTimeShort(lot.quarantinedAt),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            LotHandlingPanel(lot: lot, onCreateScrap: canCreateScrap ? _createScrapOrder : null),
            if (lot.scrapOrder != null && lot.scrapOrder!.status == 'PENDING') ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lô này đã có phiếu hủy ${lot.scrapOrder!.scrapCode}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lot.scrapOrderBlocksNew
                          ? 'Phiếu đang chờ duyệt, nên chưa thể tạo phiếu hủy mới.'
                          : 'Trạng thái: ${lot.scrapOrder!.statusLabel}. Lô hàng vẫn đang được cách ly, và bạn có thể tạo một phiếu hủy mới.',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 10),
                    // The order belongs to the shop, but only the Owner, the person who filed it
                    // and the second counter see its contents.
                    if (AuthService.isOwner ||
                        lot.scrapOrder!.createdBy == AuthService.userId ||
                        lot.scrapOrder!.secondCounterUserId == AuthService.userId)
                      OutlinedButton(
                        onPressed: () async {
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => ScrapDetailScreen(scrapOrderId: lot.scrapOrder!.id),
                            ),
                          );
                        },
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                        child: const Text('Xem phiếu hủy', style: TextStyle(fontSize: 13)),
                      ),
                  ],
                ),
              ),
            ],
            if (canAssignTask) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lot.scrapTask == null
                          ? 'Giao việc hủy hàng'
                          : 'Việc hủy hàng đã được giao',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.accent,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lot.scrapTask == null
                          ? 'Giao lô này cho một nhân viên, người sẽ chụp ảnh và quét tem rồi lập phiếu hủy. Bạn vẫn duyệt phiếu sau đó.'
                          : 'Đã giao cho ${lot.scrapTask!.assignedToUserName}.',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () async {
                        final buildContext = context;
                        final locked = await _confirmNotAuditLocked('giao việc hủy hàng');
                        if (locked || !buildContext.mounted) return;
                        await Navigator.of(buildContext).push(
                          MaterialPageRoute(
                            builder: (_) => AssignScrapTaskScreen(lotItem: lot),
                          ),
                        );
                        if (!mounted) return;
                        await _refresh();
                      },
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      child: Text(
                        lot.scrapTask == null ? 'Giao cho nhân viên' : 'Đổi / gỡ giao',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (canPlaceOnShelf)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _assignShelf,
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: const BorderSide(color: AppTheme.primary),
                  ),
                  icon: const Icon(Icons.shelves, size: 18, color: AppTheme.primary),
                  label: Text(
                    lot.shelfCell == null ? 'Gán ô kệ' : 'Đổi ô kệ',
                    style: const TextStyle(fontSize: 13, color: AppTheme.primary),
                  ),
                ),
              ),
            if (canPlaceOnShelf) const SizedBox(height: 10),
            // The lot was handed to another employee, so the button is gone. Say why, so the
            // staff is not left wondering.
            if (assignedToOther) ...[
              const SizedBox(height: 10),
              MessageBanner(
                message: 'Lô này đã được giao cho ${lot.scrapTask!.assignedToUserName} lập phiếu hủy hàng.',
              ),
            ],
            if (canCreateScrap)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _createScrapOrder,
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Tạo phiếu hủy hàng'),
                ),
              ),
            if (!canCreateScrap &&
                !assignedToOther &&
                !canPlaceOnShelf &&
                lot.scrapOrder == null)
              const MessageBanner(
                message: 'Lô này không còn tồn kho để lập phiếu hủy.',
              ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            flex: 2,
            child: Text(label, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
            ),
          ),
        ],
      ),
    );
  }
}

