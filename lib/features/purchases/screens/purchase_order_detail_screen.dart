import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/remote_detail.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipt_detail_screen.dart';
import 'package:abc_app/features/purchases/screens/receive_order_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/purchases/models/purchase_models.dart';
import 'purchase_decision_dialog.dart';

class PurchaseOrderDetail extends StatelessWidget {
  const PurchaseOrderDetail({
    super.key,
    required this.api,
    required this.id,
    this.onApproved,
  });
  final PurchasesService api;
  final String id;
  final VoidCallback? onApproved;
  @override
  Widget build(BuildContext context) => RemoteDetail(
    title: 'Chi tiết đơn đặt mua',
    load: () => api.order(id),
    builder: (order, reload) =>
        _OrderView(api: api, order: order, reload: reload, onApproved: onApproved),
  );
}

class _OrderView extends StatefulWidget {
  const _OrderView({
    required this.api,
    required this.order,
    required this.reload,
    this.onApproved,
  });
  final PurchasesService api;
  final Json order;
  final VoidCallback reload;
  final VoidCallback? onApproved;
  @override
  State<_OrderView> createState() => _OrderViewState();
}

class _OrderViewState extends State<_OrderView> with CommerceActions {
  Future<void> operation(String action, String title, String message) async {
    final payload = await showDialog<Json>(
      context: context,
      builder: (_) =>
          PurchaseDecisionDialog(order: widget.order, action: action),
    );
    if (payload == null) return;
    await act(() async {
      await widget.api.orderAction(textOf(widget.order['id']), action, payload);
      if (!mounted) return;
      if (action == 'confirm' && widget.onApproved != null) {
        widget.onApproved!();
      } else {
        widget.reload();
      }
    });
  }

  @override
  Widget build(BuildContext viewContext) {
    final o = widget.order, totals = object(o['totals']);
    final receipts = records(o['purchaseReceipts']);
    final status = o['status'];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        CommerceCard(
          title: textOf(o['poCode']),
          children: [
            InfoRow('Nhà cung cấp', object(o['supplier'])['name']),
            InfoRow('Trạng thái', statusLabel(status)),
            if (o['paymentTerms'] != null)
              InfoRow('Thỏa thuận thanh toán', o['paymentTerms']),
            if (o['paymentDueDate'] != null)
              InfoRow('Hạn thanh toán', dayOf(o['paymentDueDate'])),
            InfoRow(
              'Ngày đặt / giao dự kiến',
              '${dayOf(o['orderDate'])} / ${dayOf(o['expectedDeliveryDate'])}',
            ),
            InfoRow(
              'Số lượng nhận / đặt',
              '${totals['receivedQty']} / ${totals['orderedQty']}',
            ),
            for (final e in {
              'orderedAmount': 'Giá trị đặt',
              'receivedAmount': 'Đã nhận',
              if (canPurchaseFinance) 'paidAmount': 'Đã trả',
              if (canPurchaseFinance) 'debtAmount': 'Còn nợ',
            }.entries)
              InfoRow(e.value, moneyLabel(totals[e.key])),
          ],
        ),
        if (canPurchaseWrite) ...[
          if (status == 'DRAFT' && !AuthService.isOwner)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text(
                'Đề nghị mua đang chờ chủ cửa hàng duyệt. Chỉ nhận hàng sau khi được duyệt.',
              ),
            ),
          if (status == 'DRAFT' && AuthService.isOwner)
            FilledButton(
              onPressed: busy
                  ? null
                  : () => operation(
                      'confirm',
                      'Xác nhận đặt mua?',
                      'Chuyển đơn nháp thành đơn đặt mua chính thức sau khi đã kiểm tra SKU, số lượng và giá.',
                    ),
              child: const Text('Duyệt đặt hàng'),
            ),
          if (['ORDERED', 'PARTIALLY_RECEIVED'].contains(status))
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      await openCommerce(
                        context,
                        ReceiveOrderScreen(api: widget.api, order: o),
                      );
                      if (mounted) widget.reload();
                    },
              child: const Text('Nhận hàng'),
            ),
          if (['DRAFT', 'ORDERED'].contains(status) &&
              receipts.isEmpty &&
              (status == 'DRAFT' || AuthService.isOwner))
            TextButton(
              onPressed: busy
                  ? null
                  : () => operation(
                      'cancel',
                      'Hủy đơn đặt mua?',
                      'Đơn sẽ không thể nhận hàng sau khi hủy.',
                    ),
              child: const Text('Hủy đơn'),
            ),
          if (status == 'PARTIALLY_RECEIVED' && AuthService.isOwner)
            TextButton(
              onPressed: busy
                  ? null
                  : () => operation(
                      'close',
                      'Đóng phần thiếu?',
                      'Giữ nguyên hàng đã nhận.',
                    ),
              child: const Text('Đóng phần chưa nhận'),
            ),
        ],
        ErrorNotice(actionError),
        if (records(o['lifecycleHistory']).isNotEmpty)
          ExpansionTile(
            title: const Text('Lịch sử xử lý'),
            children: [
              for (final event in records(o['lifecycleHistory']))
                ListTile(
                  title: Text(textOf(event['action'])),
                  subtitle: Text(
                    '${event['at'] ?? ''} · ${event['userName'] ?? ''}\n${[event['reason'], event['supplierReference'], event['paymentTerms'], event['paymentDueDate']].where((v) => v != null).join(' · ')}',
                  ),
                ),
            ],
          ),
        CommerceCard(
          title: 'Hàng đặt mua',
          children: records(o['purchaseOrderItems'])
              .map(
                (l) => ListTile(
                  title: Text(variantLabel(l)),
                  subtitle: Text(
                    'Đặt ${l['orderedQty']} · Nhận ${l['receivedQty']} · Còn ${l['remainingQty']} ${purchaseBaseUnit(l)}\n'
                    '${l['purchaseQty'] == null ? 'Mua lẻ' : purchaseQuantityLabel(l, qtyKey: 'orderedQty')}\n'
                    '${moneyLabel(l['purchasePrice'] ?? l['unitPrice'])} / ${l['purchaseUnit'] ?? purchaseBaseUnit(l)}'
                    '${((l['extraQty'] as num?) ?? 0) > 0 ? '\nGiá lẻ: ${moneyLabel(l['extraPrice'])} / ${purchaseBaseUnit(l)}' : ''}',
                  ),
                ),
              )
              .toList(),
        ),
        CommerceCard(
          title: canPurchaseFinance ? 'Các đợt nhận & thanh toán' : 'Các đợt nhận hàng',
          children: [
            if (receipts.isEmpty) const Text('Chưa có phiếu nhận.'),
            ...receipts.map(
              (r) => ListTile(
                title: Text(
                  '${r['receiptCode']} · ${statusLabel(r['status'])}',
                ),
                subtitle: Text(
                  'Tiền hàng ${moneyLabel(r['totalAmount'])}'
                  '${canPurchaseFinance ? '\nĐã trả ${moneyLabel(r['paidAmount'])} · Nợ ${moneyLabel(r['debtAmount'])}' : ''}',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await openCommerce(
                    context,
                    PurchaseReceiptDetail(api: widget.api, id: textOf(r['id'])),
                  );
                  if (mounted) widget.reload();
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Chi tiết đơn đặt hàng NCC: SKU, số lượng đã nhận/còn lại, tổng tiền.
class PurchaseOrderDetailScreen extends StatefulWidget {
  final String id;
  final String code;

  const PurchaseOrderDetailScreen({
    super.key,
    required this.id,
    required this.code,
  });

  @override
  State<PurchaseOrderDetailScreen> createState() =>
      _PurchaseOrderDetailScreenState();
}

class _PurchaseOrderDetailScreenState extends State<PurchaseOrderDetailScreen> {
  final _service = PurchasesService();
  PurchaseOrder? _order;
  String? _error;
  bool _loading = true;

  bool get _canRead => canPurchaseRead;

  @override
  void initState() {
    super.initState();
    if (_canRead) {
      _load();
    } else {
      _loading = false;
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final order = await _service.getOrder(widget.id);
      if (mounted) setState(() => _order = order);
    } catch (e) {
      if (mounted) setState(() => _error = _service.messageOf(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(
          message: 'Bạn cần quyền xem kho và nhận hàng hoặc xem tài chính để xem đơn mua.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text('PO ${widget.code}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.accent,
              ),
            )
          : _error != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      size: 38,
                      color: AppTheme.danger,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppTheme.muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _load,
                      child: const Text('Thử lại'),
                    ),
                  ],
                ),
              ),
            )
          : RefreshIndicator(
              color: AppTheme.accent,
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                children: [
                  _buildHeader(_order!),
                  const SizedBox(height: 12),
                  _buildItems(_order!.items),
                  const SizedBox(height: 12),
                  _buildTotals(_order!.totals),
                ],
              ),
            ),
    );
  }

  Widget _buildHeader(PurchaseOrder order) {
    final color = purchaseStatusColor(order.status);
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    order.code.isNotEmpty ? order.code : order.id,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    purchaseStatusLabel(order.status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _row(
              'Nhà cung cấp',
              order.supplierName.isEmpty ? '—' : order.supplierName,
            ),
            if (order.supplierPhone.isNotEmpty)
              _row('Điện thoại', order.supplierPhone),
            _row('Ngày đặt', formatPurchaseDate(order.orderDate)),
            _row(
              'Dự kiến giao',
              formatPurchaseDate(order.expectedDeliveryDate),
            ),
            if (order.note.isNotEmpty) _row('Ghi chú', order.note),
          ],
        ),
      ),
    );
  }

  Widget _buildItems(List<PurchaseOrderItem> items) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Hàng hóa',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 10),
            if (items.isEmpty)
              const Text(
                'Đơn chưa có dòng hàng.',
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ...items.map(
              (item) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.productName,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${item.sku} • Đơn giá ${formatDecimalMoney(item.unitPrice)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.muted,
                            ),
                          ),
                          Text(
                            'Đặt ${item.orderedQty} • Đã nhận ${item.receivedQty} '
                            '• Còn ${item.remainingQty} ${item.unitOfMeasure}',
                            style: TextStyle(
                              fontSize: 11,
                              color: item.remainingQty > 0
                                  ? AppTheme.warning
                                  : AppTheme.success,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      formatDecimalMoney(item.subtotal),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotals(PurchaseOrderTotals totals) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Tổng hợp',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
            ),
            const SizedBox(height: 8),
            _row('Số lượng đặt', '${totals.orderedQty}'),
            _row('Đã nhận', '${totals.receivedQty}'),
            _row('Giá trị đơn', formatDecimalMoney(totals.orderedAmount)),
            _row('Giá trị đã nhận', formatDecimalMoney(totals.receivedAmount)),
            if (canPurchaseFinance)
              _row('Đã thanh toán', formatDecimalMoney(totals.paidAmount)),
            if (canPurchaseFinance) _row(
              'Công nợ',
              formatDecimalMoney(totals.debtAmount),
              bold: true,
              color: AppTheme.danger,
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(String label, String value, {bool bold = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: color ?? AppTheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
