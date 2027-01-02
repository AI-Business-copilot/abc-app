import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/features/commerce/support/commerce_permissions.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import '../models/purchase_models.dart';
import '../services/purchase_order_feed.dart';
import '../services/purchases_service.dart';
import 'create_purchase_order_screen.dart';
import 'purchase_order_detail_screen.dart';
import 'purchase_receipts_screen.dart';
import 'receive_order_screen.dart';

/// Đơn đã duyệt và đơn chờ duyệt có phạm vi dữ liệu riêng.
class PurchaseOrdersScreen extends StatefulWidget {
  const PurchaseOrdersScreen({super.key, this.initialStatus});
  final String? initialStatus;

  @override
  State<PurchaseOrdersScreen> createState() => _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends State<PurchaseOrdersScreen> {
  final _service = PurchasesService();
  final _searchController = TextEditingController();
  late PurchaseOrderFeed _feed;
  List<PurchaseOrder> _items = const [];
  Timer? _debounce;
  bool _pendingOnly = false;
  bool _loading = false, _loadingMore = false, _hasMore = false;
  bool _opening = false;
  int _requestId = 0;
  String? _error, _keyword, _status;

  bool get _canRead => canPurchaseRead;
  bool get _canWrite => canPurchaseWrite;

  @override
  void initState() {
    super.initState();
    _pendingOnly = widget.initialStatus == 'DRAFT';
    _status = PurchaseOrderFeed.approvedStatuses.contains(widget.initialStatus)
        ? widget.initialStatus
        : null;
    if (_canRead) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (!_canRead || (append && (_loading || _loadingMore || !_hasMore))) return;
    if (!append) {
      _feed = PurchaseOrderFeed(
        api: _service,
        pendingOnly: _pendingOnly,
        status: _pendingOnly ? null : _status,
        search: _keyword,
      );
    }
    final feed = _feed;
    final requestId = ++_requestId;
    setState(() {
      _error = null;
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _loadingMore = false;
        _items = const [];
        _hasMore = false;
      }
    });
    try {
      final batch = await feed.next();
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _items = append ? [..._items, ...batch.items] : batch.items;
        _hasMore = batch.hasMore;
      });
    } catch (error) {
      if (!mounted || requestId != _requestId) return;
      final message = _service.messageOf(error);
      if (append) {
        _showMessage(message);
      } else {
        setState(() => _error = message);
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() { _loading = false; _loadingMore = false; });
      }
    }
  }

  Future<void> _showBucket(bool pendingOnly) async {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _pendingOnly = pendingOnly;
      _keyword = null;
      _status = null;
    });
    await _load();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    setState(() {});
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      _keyword = value.trim();
      _load();
    });
  }

  Future<void> _openCreate() async {
    if (!_canWrite || _opening) return;
    setState(() => _opening = true);
    try {
      final created = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const CreatePurchaseOrderScreen()),
      );
      if (!mounted || created != true) return;
      _showMessage('Đã tạo đề nghị mua.');
      await _showBucket(true);
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _openHistory() async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final draftCreated = await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => const PurchaseReceiptsScreen()),
      );
      if (!mounted) return;
      if (draftCreated == true) {
        await _showBucket(true);
      } else {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _openDetail(PurchaseOrder order) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      final approved = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (detailContext) => PurchaseOrderDetail(
            api: _service,
            id: order.id,
            onApproved: () => Navigator.of(detailContext).pop(true),
          ),
        ),
      );
      if (!mounted) return;
      if (approved == true) {
        _showMessage('Đã duyệt đơn mua.');
        await _showBucket(false);
      } else {
        await _load();
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _receiveOrder(PurchaseOrder order) async {
    if (!_canWrite || _opening) return;
    setState(() => _opening = true);
    try {
      final detail = await _service.order(order.id);
      if (!mounted) return;
      if (!['ORDERED', 'PARTIALLY_RECEIVED'].contains(detail['status'])) {
        _showMessage('Đơn không còn ở trạng thái nhận hàng.');
        await _load();
        return;
      }
      final receiving = detail['receiving'];
      if (receiving is Map && receiving['limitReached'] == true) {
        throw const FormatException('Đơn đã hết số đợt nhận hàng được duyệt.');
      }
      await Navigator.of(context).push<bool>(
        MaterialPageRoute(builder: (_) => ReceiveOrderScreen(api: _service, order: detail)),
      );
      if (mounted) await _load();
    } catch (error) {
      if (mounted) {
        _showMessage(error is FormatException ? error.message : _service.messageOf(error));
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  void _showMessage(String text) => ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
  );

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return const Scaffold(body: PermissionDeniedView(
        message: 'Bạn cần quyền xem kho và nhận hàng hoặc xem tài chính để xem đơn mua.',
      ));
    }
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Nhập hàng'),
        actions: [
          IconButton(
            tooltip: 'Phiếu nhập',
            icon: const Icon(Icons.inventory_2_outlined),
            onPressed: _opening ? null : _openHistory,
          ),
          IconButton(
            tooltip: 'Làm mới',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading || _loadingMore || _opening ? null : () => _load(),
          ),
        ],
      ),
      floatingActionButton: !_canWrite ? null : FloatingActionButton.extended(
        onPressed: _opening ? null : _openCreate,
        icon: const Icon(Icons.add_shopping_cart_rounded),
        label: const Text('Tạo đơn mua'),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: SizedBox(width: double.infinity, child: SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, icon: Icon(Icons.shopping_cart_outlined), label: Text('Đơn mua')),
              ButtonSegment(value: true, icon: Icon(Icons.fact_check_outlined), label: Text('Chờ duyệt')),
            ],
            selected: {_pendingOnly},
            showSelectedIcon: false,
            onSelectionChanged: _opening ? null : (selection) => _showBucket(selection.single),
          )),
        ),
        _buildSearch(),
        if (!_pendingOnly) _buildStatusFilter(),
        if (_opening) const LinearProgressIndicator(),
        Expanded(child: _buildList()),
      ]),
    );
  }

  Widget _buildSearch() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
    child: TextField(
      controller: _searchController,
      textInputAction: TextInputAction.search,
      onChanged: _onSearchChanged,
      onSubmitted: (value) {
        _debounce?.cancel();
        _keyword = value.trim();
        _load();
      },
      decoration: InputDecoration(
        hintText: 'Tìm đơn mua, nhà cung cấp hoặc SKU',
        prefixIcon: const Icon(Icons.search_rounded, size: 19),
        suffixIcon: _searchController.text.isEmpty ? null : IconButton(
          tooltip: 'Xóa tìm kiếm',
          icon: const Icon(Icons.close_rounded, size: 17),
          onPressed: () {
            _debounce?.cancel();
            _searchController.clear();
            _keyword = null;
            _load();
          },
        ),
        isDense: true,
      ),
    ),
  );

  Widget _buildStatusFilter() {
    final statuses = <String?>[null, ...PurchaseOrderFeed.approvedStatuses];
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        itemCount: statuses.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (context, index) {
          final status = statuses[index];
          final active = _status == status;
          return ChoiceChip(
            selected: active,
            showCheckmark: false,
            label: Text(status == null ? 'Tất cả' : purchaseStatusLabel(status)),
            onSelected: _opening ? null : (_) {
              if (active) return;
              setState(() => _status = status);
              _load();
            },
          );
        },
      ),
    );
  }

  Widget _buildList() {
    if (_loading) return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    if (_error != null) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_rounded, size: 38, color: AppTheme.subtle),
          const SizedBox(height: 10),
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => _load(), child: const Text('Thử lại')),
        ]),
      ));
    }
    if (_items.isEmpty) {
      return Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(_pendingOnly ? Icons.fact_check_outlined : Icons.shopping_cart_outlined,
            size: 42, color: AppTheme.subtle),
          const SizedBox(height: 10),
          Text(
            _pendingOnly ? 'Không có đơn mua chờ duyệt' : 'Không có đơn mua phù hợp',
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
          ),
        ]),
      ));
    }
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        itemCount: _items.length + (_hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          if (index < _items.length) return _buildCard(_items[index]);
          return OutlinedButton(
            onPressed: _loadingMore || _opening ? null : () => _load(append: true),
            child: _loadingMore
                ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Xem thêm'),
          );
        },
      ),
    );
  }

  Widget _buildCard(PurchaseOrder order) {
    final color = purchaseStatusColor(order.status);
    final canReceive = !_pendingOnly && _canWrite &&
        ['ORDERED', 'PARTIALLY_RECEIVED'].contains(order.status) &&
        order.totals.receivedQty < order.totals.orderedQty;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _opening ? null : () => _openDetail(order),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(order.code.isEmpty ? order.id : order.code,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5))),
              const SizedBox(width: 8),
              Flexible(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
                child: Text(order.status == 'DRAFT' ? 'Chờ duyệt' : purchaseStatusLabel(order.status),
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
              )),
            ]),
            const SizedBox(height: 8),
            Text('${order.supplierName} · ${order.itemCount} SKU',
              style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
            const SizedBox(height: 4),
            Text('Đặt ${formatPurchaseDate(order.orderDate)} · Giao ${formatPurchaseDate(order.expectedDeliveryDate)}',
              style: const TextStyle(color: AppTheme.muted, fontSize: 12)),
            const SizedBox(height: 4),
            Text(_pendingOnly ? 'Số lượng: ${order.totals.orderedQty}'
                : 'Đã nhận ${order.totals.receivedQty}/${order.totals.orderedQty}',
              style: const TextStyle(color: AppTheme.accent, fontSize: 12)),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 12,
              runSpacing: 8,
              children: [
                Text(formatDecimalMoney(order.totals.orderedAmount),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
                if (canReceive) OutlinedButton.icon(
                  onPressed: _opening ? null : () => _receiveOrder(order),
                  icon: const Icon(Icons.move_to_inbox_outlined, size: 18),
                  label: const Text('Nhận hàng'),
                ),
              ],
            )),
          ]),
        ),
      ),
    );
  }
}
