import 'package:flutter/material.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/realtime/realtime_service.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/screens/assign_scrap_task_screen.dart';
import 'package:abc_app/features/lots/screens/lot_detail_screen.dart';
import 'package:abc_app/features/lots/screens/print_lot_labels_screen.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';
import 'package:abc_app/features/scrap/screens/create_scrap_order_screen.dart';

/// F08 — the lots that need attention, read as a product > SKU > lot tree.
class LotsScreen extends StatefulWidget {
  const LotsScreen({super.key});

  @override
  State<LotsScreen> createState() => _LotsScreenState();
}

class _LotsScreenState extends State<LotsScreen> {
  final _service = LotsService();

  ExpiringLotsResult _result = const ExpiringLotsResult();
  LotStatus? _status = LotStatus.healthy;
  static const _pageSize = 20;
  int _page = 0;
  bool _isLoading = false;
  String? _error;
  RealtimeHandle? _realtime;

  final _searchController = TextEditingController();
  String _keyword = '';

  /// The tree opens closed: the staff sees the products, then opens the one they need. This
  /// records the explicit toggles, per product and per SKU.
  final Map<String, bool> _expanded = {};

  @override
  void initState() {
    super.initState();
    _load();
    _watchRealtime();
  }

  @override
  void dispose() {
    _realtime?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  /// Lô hàng bị đổi trạng thái (cách ly, hủy, hết hạn) hoặc có phiếu hủy mới thì danh
  /// sách tự cập nhật.
  Future<void> _watchRealtime() async {
    final businessId = await AuthService.getActiveBusinessId();
    if (!mounted || businessId == null) return;
    _realtime = RealtimeService.instance.subscribe(
      subscriptions: [
        RealtimeSubscription(
          table: 'product_lot_items',
          filterColumn: 'business_id',
          filterValue: businessId,
        ),
        RealtimeSubscription(
          table: 'scrap_orders',
          filterColumn: 'business_id',
          filterValue: businessId,
        ),
      ],
      onChange: () => _load(silent: true),
    );
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final result = await _service.getExpiringProducts(status: _status, skip: _page * _pageSize, take: _pageSize);
      if (!mounted) return;
      setState(() {
        _result = result;
        if (silent) _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  /// The needle of the search, in lower case.
  String get _needle => _keyword.trim().toLowerCase();

  /// Matching drops the products that hold no match; the SKUs inside a match stay whole.
  List<ProductLotGroup> get _visibleProducts {
    final needle = _needle;
    if (needle.isEmpty) return _result.products;
    return _result.products.where((product) => _productMatches(product, needle)).toList();
  }

  /// A product matches when its name, one of its SKUs or one of its lot numbers matches.
  bool _productMatches(ProductLotGroup product, String needle) {
    if (product.name.toLowerCase().contains(needle)) return true;
    return product.skus.any(
      (sku) =>
          sku.sku.toLowerCase().contains(needle) ||
          sku.lots.any((lot) => lot.lotNumber.toLowerCase().contains(needle)),
    );
  }

  /// True when the SKU itself matches the search, by its SKU code or by one of its lot numbers.
  ///
  /// The tree opens closed, so a search that only matches a lot number would find the product
  /// but hide the lot that matched. Such a SKU is opened automatically when the staff searches.
  bool _skuMatches(ProductSkuLots sku, String needle) {
    if (sku.sku.toLowerCase().contains(needle)) return true;
    return sku.lots.any((lot) => lot.lotNumber.toLowerCase().contains(needle));
  }

  /// The SKU key is unique across products, because a SKU belongs to one product.
  String _skuKey(ProductLotGroup product, ProductSkuLots sku) => '${product.id}:${sku.id}';

  /// Whether a product shows its SKUs.
  ///
  /// A search opens the products that match, because the tree is closed by default and the
  /// matching lot would otherwise stay hidden.
  bool _productOpen(ProductLotGroup product) =>
      _expanded[product.id] ??
      (_needle.isNotEmpty && _productMatches(product, _needle));

  /// Whether a SKU shows its lots. Same rule: a search opens the SKU that matched.
  bool _skuOpen(ProductLotGroup product, ProductSkuLots sku) =>
      _expanded[_skuKey(product, sku)] ??
      (_needle.isNotEmpty && _skuMatches(sku, _needle));

  void _toggle(String key, bool open) {
    setState(() => _expanded[key] = !open);
  }

  void _setAllExpanded(bool open) {
    setState(() {
      _expanded.clear();
      for (final product in _visibleProducts) {
        _expanded[product.id] = open;
        for (final sku in product.skus) {
          _expanded[_skuKey(product, sku)] = open;
        }
      }
    });
  }

  /// The lot items whose label can be printed: every lot of the products currently shown.
  ///
  /// A lot item without a code is left out, because a label without a QR would point at nothing.
  List<LotItem> get _printableLots => _visibleProducts
      .expand((product) => product.skus)
      .expand((sku) => sku.lots)
      .where((lot) => (lot.barcode ?? '').isNotEmpty)
      .toList();

  /// The worst status of a list of lots, so a product or a SKU shows the status that matters.
  static LotStatus _worstStatus(List<LotItem> lots) {
    var worst = LotStatus.healthy;
    for (final lot in lots) {
      if (_severity(lot.effectiveStatus) > _severity(worst)) worst = lot.effectiveStatus;
    }
    return worst;
  }

  /// Order of concern for a badge. SCRAPPED is terminal, so it is the least urgent.
  static int _severity(LotStatus status) {
    switch (status) {
      case LotStatus.scrapped:
        return 0;
      case LotStatus.healthy:
        return 1;
      case LotStatus.warning:
        return 2;
      case LotStatus.quarantined:
        return 3;
      case LotStatus.unusable:
        return 4;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.hasPermission(AppPermissions.lotRead)) {
      return const Center(child: MessageBanner(message: 'Bạn không có quyền xem lô hàng.', isError: true));
    }
    final summary = _result.summary;
    final products = _visibleProducts;
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: AppTheme.surface,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
              child: Row(
                children: [
                  _CountCard(
                    label: 'Bình thường',
                    value: summary.healthy,
                    color: AppTheme.success,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Sắp hết hạn',
                    value: summary.warning,
                    color: AppTheme.warning,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Hết hạn',
                    value: summary.unusable,
                    color: AppTheme.danger,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Cách ly',
                    value: summary.quarantined,
                    color: AppTheme.accent,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Đã hủy',
                    value: summary.scrapped,
                    color: AppTheme.muted,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: TextField(
                controller: _searchController,
                onChanged: (value) => setState(() => _keyword = value),
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Tìm theo tên sản phẩm, SKU hoặc số lô',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  suffixIcon: _keyword.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _keyword = '');
                          },
                        ),
                ),
              ),
            ),
            FilterChipBar<LotStatus?>(
              options: const [
                null,
                LotStatus.warning,
                LotStatus.unusable,
                LotStatus.quarantined,
                LotStatus.healthy,
                LotStatus.scrapped,
              ],
              selected: _status,
              labelOf: (value) {
                switch (value) {
                  case LotStatus.warning:
                    return 'Sắp hết hạn';
                  case LotStatus.unusable:
                    return 'Hết hạn';
                  case LotStatus.quarantined:
                    return 'Cách ly';
                  case LotStatus.healthy:
                    return 'Bình thường';
                  case LotStatus.scrapped:
                    return 'Đã hủy';
                  default:
                    return 'Cần xử lý';
                }
              },
              onSelected: (value) {
                setState(() { _status = value; _page = 0; });
                _load();
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _setAllExpanded(true),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      icon: const Icon(Icons.unfold_more_rounded, size: 16),
                      label: const Text('Mở rộng tất cả', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _setAllExpanded(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      icon: const Icon(Icons.unfold_less_rounded, size: 16),
                      label: const Text('Thu gọn tất cả', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _printableLots.isEmpty
                          ? null
                          : () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => PrintLotLabelsScreen(lots: _printableLots),
                                ),
                              ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                      ),
                      icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                      label: const Text('In tem lô', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppTheme.primary,
                onRefresh: _load,
                child: _isLoading && _result.products.isEmpty
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                        ),
                      )
                    : _error != null
                        ? ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const SizedBox(height: 40),
                              MessageBanner(message: _error!, isError: true),
                            ],
                          )
                        : products.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 40),
                                  EmptyStateView(
                                    title: 'Không có lô hàng cần xử lý',
                                    subtitle: 'Mọi lô hàng đều ở ngưỡng ngày an toàn.',
                                    icon: Icons.task_alt_rounded,
                                    iconColor: AppTheme.success,
                                  ),
                                ],
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                                itemCount: products.length,
                                itemBuilder: (context, index) {
                                  final product = products[index];
                                  return _ProductCard(
                                    product: product,
                                    open: _productOpen(product),
                                    skuOpen: (sku) => _skuOpen(product, sku),
                                    onToggleProduct: () => _toggle(product.id, _productOpen(product)),
                                    onToggleSku: (sku) =>
                                        _toggle(_skuKey(product, sku), _skuOpen(product, sku)),
                                    onOpenLot: (lot) async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => LotDetailScreen(lotItem: lot),
                                        ),
                                      );
                                      _load();
                                    },
                                    onCreateScrap: (target) async {
                                      await Navigator.of(context).push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) => CreateScrapOrderScreen(lotItem: target),
                                        ),
                                      );
                                      _load();
                                    },
                                    onAssignTask: (target) async {
                                      await Navigator.of(context).push<bool>(
                                        MaterialPageRoute(
                                          builder: (_) => AssignScrapTaskScreen(lotItem: target),
                                        ),
                                      );
                                      _load();
                                    },
                                  );
                                },
                              ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({required this.label, required this.value, required this.color});

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$value',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color),
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 10.5, color: AppTheme.muted, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// One product of the tree, with its SKUs and their lots.
class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.open,
    required this.skuOpen,
    required this.onToggleProduct,
    required this.onToggleSku,
    required this.onOpenLot,
    required this.onCreateScrap,
    required this.onAssignTask,
  });

  final ProductLotGroup product;
  final bool open;
  final bool Function(ProductSkuLots sku) skuOpen;
  final VoidCallback onToggleProduct;
  final void Function(ProductSkuLots sku) onToggleSku;
  final void Function(LotItem lot) onOpenLot;
  final void Function(LotItem lot) onCreateScrap;
  final void Function(LotItem lot) onAssignTask;

  @override
  Widget build(BuildContext context) {
    final productLots = product.allLots;
    final productQty = productLots.fold<int>(0, (sum, lot) => sum + lot.totalStock);
    final status = _LotsScreenState._worstStatus(productLots);
    final color = _statusColor(status);

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggleProduct,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                children: [
                  Icon(
                    open ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                    size: 20,
                    color: AppTheme.muted,
                  ),
                  Expanded(
                    child: Text(
                      product.name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  StatusBadge(label: status.label, color: color),
                  const SizedBox(width: 8),
                  Text(
                    '${product.skus.length} SKU • ${productLots.length} lô • tồn $productQty',
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
          ),
          if (open)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: product.skus
                    .map(
                      (sku) => _SkuCard(
                        sku: sku,
                        open: skuOpen(sku),
                        onToggle: () => onToggleSku(sku),
                        onOpenLot: onOpenLot,
                        onCreateScrap: onCreateScrap,
                        onAssignTask: onAssignTask,
                      ),
                    )
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }
}

/// One SKU of the tree, with its lots.
class _SkuCard extends StatelessWidget {
  const _SkuCard({
    required this.sku,
    required this.open,
    required this.onToggle,
    required this.onOpenLot,
    required this.onCreateScrap,
    required this.onAssignTask,
  });

  final ProductSkuLots sku;
  final bool open;
  final VoidCallback onToggle;
  final void Function(LotItem lot) onOpenLot;
  final void Function(LotItem lot) onCreateScrap;
  final void Function(LotItem lot) onAssignTask;

  @override
  Widget build(BuildContext context) {
    final status = _LotsScreenState._worstStatus(sku.lots);
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    open ? Icons.expand_more_rounded : Icons.chevron_right_rounded,
                    size: 18,
                    color: AppTheme.muted,
                  ),
                  // A long SKU code would push the row past the edge, so it is clipped.
                  Flexible(
                    child: Text(
                      sku.sku,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        fontFamily: 'monospace',
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${sku.lots.length} lô',
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                  const Spacer(),
                  StatusBadge(label: status.label, color: _statusColor(status)),
                ],
              ),
            ),
          ),
          if (open)
            ...sku.lots.map(
              (lot) => _LotRow(
                lot: lot,
                onTap: () => onOpenLot(lot),
                onCreateScrap: () => onCreateScrap(lot),
                onAssignTask: () => onAssignTask(lot),
              ),
            ),
        ],
      ),
    );
  }
}

/// One lot of the tree, with the actions the session allows.
class _LotRow extends StatelessWidget {
  const _LotRow({
    required this.lot,
    required this.onTap,
    required this.onCreateScrap,
    required this.onAssignTask,
  });

  final LotItem lot;
  final VoidCallback onTap;
  final VoidCallback onCreateScrap;
  final VoidCallback onAssignTask;

  /// Only staff file scrap orders; the Owner reviews them instead.
  bool get _canAct =>
      AuthService.isStaff && AuthService.hasPermission(AppPermissions.scrapCreate);

  /// The Owner hands a lot over to one employee, who then files the order.
  bool get _canAssignTask =>
      AuthService.isOwner && AuthService.hasPermission(AppPermissions.scrapAssign);

  /// A settled order (rejected or cancelled) does not block a new one, so the staff can file a
  /// fresh order while the previous one stays as the trail.
  bool get _settledOrder =>
      lot.scrapOrder?.status == 'REJECTED' || lot.scrapOrder?.status == 'CANCELLED';

  /// A lot can only be handed over when it is expired, has no order yet and nobody was given it.
  bool get _canHandOver =>
      _canAssignTask &&
      lot.effectiveStatus != LotStatus.scrapped &&
      lot.calculatedStatus == 'UNUSABLE' &&
      lot.scrapOrder == null &&
      lot.scrapTask == null;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(lot.effectiveStatus);
    // A lot with a task belongs to that employee, so the others cannot file the order for it.
    final assignedToMe = lot.scrapTask?.assignedToUserId == AuthService.userId;
    final assignedToOther = lot.scrapTask != null && !assignedToMe;
    final blocked = lot.effectiveStatus == LotStatus.scrapped;
    // A settled order (rejected or cancelled) does not block a new one, so the staff can file a
    // fresh order while the previous one stays as the trail.
    final canCreateScrap =
        _canAct &&
        !blocked &&
        !assignedToOther &&
        lot.isExpired &&
        (lot.scrapOrder == null || _settledOrder);

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppTheme.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // The lot number and the expiry date sit on the first line, the days left, the
            // stock and the status on the second one. Two short lines fit on a narrow phone,
            // where one long row overflowed.
            Row(
              children: [
                Flexible(
                  child: Text(
                    'Lô ${lot.lotNumber}',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    formatDay(lot.expirationDate),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Row(
              children: [
                Flexible(
                  child: Text(
                    lot.daysUntilExpiry <= 0
                        ? 'Quá hạn ${-lot.daysUntilExpiry} ngày'
                        : 'Còn ${lot.daysUntilExpiry} ngày',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: lot.daysUntilExpiry <= 0 ? AppTheme.danger : AppTheme.warning,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Tồn ${lot.totalStock}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.primary,
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(label: lot.effectiveStatus.label, color: color),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  lot.shelfCell == null
                      ? Icons.warning_amber_rounded
                      : Icons.inventory_2_outlined,
                  size: 13,
                  color: lot.shelfCell == null ? AppTheme.warning : AppTheme.muted,
                ),
                const SizedBox(width: 4),
                // A long shelf code would push the row past the edge, so it is clipped.
                Expanded(
                  child: Text(
                    lot.shelfCell?.label ?? 'Chưa gán ô kệ',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      color: lot.shelfCell == null ? AppTheme.warning : AppTheme.muted,
                    ),
                  ),
                ),
              ],
            ),
            if (lot.scrapOrder != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Phiếu ${lot.scrapOrder!.scrapCode} • ${lot.scrapOrder!.statusLabel}',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.accent),
                ),
              ),
            if (lot.scrapTask != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  assignedToMe
                      ? 'Bạn được giao lô này.'
                      : 'Đã giao cho ${lot.scrapTask!.assignedToUserName}',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: assignedToMe ? AppTheme.success : AppTheme.muted,
                  ),
                ),
              ),
            if (canCreateScrap)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onCreateScrap,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.danger,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 15),
                    label: const Text('Tạo phiếu hủy hàng', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ),
            if (_canHandOver)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: onAssignTask,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      side: const BorderSide(color: AppTheme.primary),
                    ),
                    icon: const Icon(Icons.assignment_ind_outlined, size: 15),
                    label: const Text('Giao việc hủy hàng', style: TextStyle(fontSize: 12)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The colour of a lot status.
Color _statusColor(LotStatus status) {
  switch (status) {
    case LotStatus.healthy:
      return AppTheme.success;
    case LotStatus.warning:
      return AppTheme.warning;
    case LotStatus.unusable:
      return AppTheme.danger;
    case LotStatus.quarantined:
      return AppTheme.accent;
    case LotStatus.scrapped:
      return AppTheme.muted;
  }
}
