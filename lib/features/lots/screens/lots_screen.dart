import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/realtime/realtime_service.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/core/utils/lot_handling_text.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/models/lot_handling.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/screens/assign_scrap_task_screen.dart';
import 'package:abc_app/features/lots/screens/lot_detail_screen.dart';
import 'package:abc_app/features/lots/screens/print_lot_labels_screen.dart';
import 'package:abc_app/features/lots/screens/quarantine_dialog.dart';
import 'package:abc_app/features/lots/screens/vendor_return_screen.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';
import 'package:abc_app/features/scrap/screens/create_scrap_order_screen.dart';

/// F08 — the lots that need attention, read as a product > SKU > lot tree.
class LotsScreen extends StatefulWidget {
  const LotsScreen({super.key, this.focusLotItemId});

  /// A lot a notification points at. The tree asks the server where it sits, opens that tab and
  /// page, expands the branches and marks the row.
  final String? focusLotItemId;

  @override
  State<LotsScreen> createState() => _LotsScreenState();
}

class _LotsScreenState extends State<LotsScreen> {
  final _service = LotsService();

  ExpiringLotsResult _result = const ExpiringLotsResult();
  LotStatus? _status = LotStatus.healthy;
  static const _pageSize = 12;
  int _page = 0;
  bool _isLoading = false;
  String? _error;
  RealtimeHandle? _realtime;

  final _searchController = TextEditingController();
  String _keyword = '';

  /// The lot the last focus pointed at, kept for the row highlight.
  String? _highlightLotId;
  /// True when the last focus could not be found (the lot was handled or left the shop).
  bool _focusMissing = false;
  /// The focus value already asked for. A new id (a second assignment, or the same notice tapped
  /// again) must be asked again, so it is tracked by value.
  String? _lastFocus;
  /// The focus the last request carried, so a plain reload does not repeat it.
  String? _askedFocus;
  /// The focused lot already scrolled into view, so refreshes do not yank the list back.
  String? _scrolledLotId;
  final _highlightLotKey = GlobalKey();
  final _scrollController = ScrollController();

  /// The tree opens closed: the staff sees the products, then opens the one they need. This
  /// records the explicit toggles, per product and per SKU.
  final Map<String, bool> _expanded = {};

  /// The page of the tree, counted from 1.
  int get _pageNumber => _page + 1;

  int get _totalPages {
    if (_result.total <= 0) return 1;
    return (_result.total / _pageSize).ceil();
  }

  void _goToPage(int page) {
    setState(() => _page = page);
    _load();
  }

  /// The tree body: the loading spinner, an error, the empty state or the product cards.
  Widget _buildList(List<ProductLotGroup> products) {
    if (_isLoading && _result.products.isEmpty) {
      return const Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
        ),
      );
    }
    if (_error != null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const SizedBox(height: 40),
          MessageBanner(message: _error!, isError: true),
        ],
      );
    }
    if (products.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 40),
          EmptyStateView(
            title: 'Không có lô hàng cần xử lý',
            subtitle: 'Mọi lô hàng đều ở ngưỡng ngày an toàn.',
            icon: Icons.task_alt_rounded,
            iconColor: AppTheme.success,
          ),
        ],
      );
    }
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
      itemCount: products.length,
      itemBuilder: (context, index) {
        final product = products[index];
        return _ProductCard(
          product: product,
          open: _productOpen(product),
          skuOpen: (sku) => _skuOpen(product, sku),
          onToggleProduct: () => _toggle(product.id, _productOpen(product)),
          onToggleSku: (sku) => _toggle(_skuKey(product, sku), _skuOpen(product, sku)),
          highlightLotId: _highlightLotId,
          highlightLotKey: _highlightLotKey,
          onOpenLot: (lot) async {
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => LotDetailScreen(lotItem: lot)),
            );
            _load();
          },
          onCreateScrap: (target) async {
            if (target.isLockedForAudit) {
              final lock = target.auditLock;
              final why = lock?.isDraft == true
                  ? 'vì lô này đang trong đợt kiểm kê nháp'
                  : 'vì lô này còn trong kiểm kê';
              await showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Không thể tạo phiếu hủy hàng'),
                  content: Text('Không thể tạo phiếu hủy hàng $why${lock?.auditCode != null && lock!.auditCode.isNotEmpty ? " (kiểm kê: ${lock.auditCode})" : ""}.'),
                  actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Đóng'))],
                ),
              );
              return;
            }
            await Navigator.of(context).push<bool>(
              MaterialPageRoute(builder: (_) => CreateScrapOrderScreen(lotItem: target)),
            );
            _load();
          },
          onAssignTask: (target) async {
            if (target.isLockedForAudit) {
              final lock = target.auditLock;
              final why = lock?.isDraft == true
                  ? 'vì lô này đang trong đợt kiểm kê nháp'
                  : 'vì lô này còn trong kiểm kê';
              await showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Không thể giao việc hủy hàng'),
                  content: Text('Không thể giao việc hủy hàng $why${lock?.auditCode != null && lock!.auditCode.isNotEmpty ? " (kiểm kê: ${lock.auditCode})" : ""}.'),
                  actions: [TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Đóng'))],
                ),
              );
              return;
            }
            await Navigator.of(context).push<bool>(
              MaterialPageRoute(builder: (_) => AssignScrapTaskScreen(lotItem: target)),
            );
            _load();
          },
          onChanged: (message) async {
            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
            await _load(silent: true);
          },
          onPrint: (target) => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => PrintLotLabelsScreen(lots: [target])),
          ),
        );
      },
    );
  }

  /// The pager under the tree, so the staff can walk the pages of the current tab.
  Widget _buildPager() {
    if (_totalPages <= 1) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _page <= 0 ? null : () => _goToPage(_page - 1),
              child: const Text('Trước', style: TextStyle(fontSize: 12.5)),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${_result.total} sản phẩm · trang $_pageNumber/$_totalPages',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: _page + 1 >= _totalPages ? null : () => _goToPage(_page + 1),
              child: const Text('Sau', style: TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _lastFocus = widget.focusLotItemId;
    _load();
    _watchRealtime();
  }

  @override
  void didUpdateWidget(covariant LotsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The page may already be mounted with an older focus: a new value restarts the lookup.
    if (widget.focusLotItemId != oldWidget.focusLotItemId) {
      _lastFocus = widget.focusLotItemId;
      _focusMissing = false;
      _scrolledLotId = null;
      _load();
    }
  }

  @override
  void dispose() {
    _realtime?.dispose();
    _searchController.dispose();
    _scrollController.dispose();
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
    // A focus asks once per value: the server then names the tab and page that hold the lot.
    final asking = !silent && _lastFocus != null && _lastFocus != _askedFocus;
    try {
      final result = await _service.getExpiringProducts(
        status: asking ? null : _status,
        skip: asking ? 0 : _page * _pageSize,
        take: _pageSize,
        focus: asking ? _lastFocus : null,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        if (asking) {
          _askedFocus = _lastFocus;
          final focus = result.focus;
          _highlightLotId = focus != null && focus.found ? focus.lotItemId : null;
          _focusMissing = focus != null && !focus.found;
          if (focus != null && focus.found) {
            _status = focus.lotStatus;
            _page = ((focus.page ?? 1) - 1).clamp(0, 1 << 30);
            final productId = focus.productId;
            final skuId = focus.skuId;
            if (productId != null) _expanded[productId] = true;
            if (productId != null && skuId != null) _expanded['$productId:$skuId'] = true;
          } else {
            // Not found: the server answered with the default "Cần xử lý" list, so show that tab.
            _status = null;
            _page = 0;
          }
        }
        if (silent) _error = null;
      });
      _scrollToHighlightedLot();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  /// Bring the lot a notification pointed at into the middle of the list, once per value.
  /// The expanded row only exists after the load finishes and ListView lays it out, so retry on
  /// post-frame callbacks until the key is attached (bounded to avoid an endless loop).
  void _scrollToHighlightedLot() {
    final lotId = _highlightLotId;
    if (lotId == null || _scrolledLotId == lotId || _isLoading) return;
    var tries = 0;
    void attempt() {
      if (!mounted || _scrolledLotId == lotId || _isLoading) return;
      final context = _highlightLotKey.currentContext;
      if (context == null) {
        if (tries++ < 20) WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
        return;
      }
      _scrolledLotId = lotId;
      Scrollable.ensureVisible(
        context,
        alignment: 0.5,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => attempt());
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
                child: Column(
                  children: [
                    if (_focusMissing)
                      const Padding(
                        padding: EdgeInsets.fromLTRB(12, 8, 12, 0),
                        child: MessageBanner(
                          message: 'Không tìm thấy lô hàng được nhắc trong cảnh báo. '
                              'Lô có thể đã được xử lý hoặc không còn trong cửa hàng.',
                        ),
                      ),
                    Expanded(child: _buildList(products)),
                  ],
                ),
              ),
            ),
            _buildPager(),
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
class _ProductImage extends StatelessWidget {
  const _ProductImage({required this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final image = url == null || url!.isEmpty ? null : url!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: 52,
        height: 52,
        child: image == null
            ? Container(
                color: AppTheme.background,
                alignment: Alignment.center,
                child: const Text(
                  'Chưa có ảnh',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 8.5, color: AppTheme.subtle),
                ),
              )
            : Image.network(
                image,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => Container(
                  color: AppTheme.background,
                  child: const Icon(Icons.broken_image_outlined, size: 16, color: AppTheme.subtle),
                ),
              ),
      ),
    );
  }
}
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
    required this.onChanged,
    required this.onPrint,
    this.highlightLotId,
    this.highlightLotKey,
  });

  final ProductLotGroup product;
  final bool open;
  final bool Function(ProductSkuLots sku) skuOpen;
  final VoidCallback onToggleProduct;
  final void Function(ProductSkuLots sku) onToggleSku;
  final void Function(LotItem lot) onOpenLot;
  final void Function(LotItem lot) onCreateScrap;
  final void Function(LotItem lot) onAssignTask;
  final Future<void> Function(String message) onChanged;
  final void Function(LotItem lot) onPrint;
  /// The lot a notification points at, drawn with an accent so it is easy to spot.
  final String? highlightLotId;
  /// The key of the highlighted lot row, used to scroll it into view.
  final GlobalKey? highlightLotKey;

  @override
  Widget build(BuildContext context) {
    final productLots = product.allLots;
    // The header total is the sellable stock only: broken units are not for sale.
    final productQty = productLots.fold<int>(0, (sum, lot) => sum + lot.onHand);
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
                  _ProductImage(url: product.imageUrl),
                  const SizedBox(width: 10),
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
                  Flexible(
                    child: Text(
                      '${product.skus.length} SKU • ${productLots.length} lô • tồn $productQty',
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                    ),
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
                        onChanged: onChanged,
                        onPrint: onPrint,
                        highlightLotId: highlightLotId,
                        highlightLotKey: highlightLotKey,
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
    required this.onChanged,
    required this.onPrint,
    this.highlightLotId,
    this.highlightLotKey,
  });

  final ProductSkuLots sku;
  final bool open;
  final VoidCallback onToggle;
  final void Function(LotItem lot) onOpenLot;
  final void Function(LotItem lot) onCreateScrap;
  final void Function(LotItem lot) onAssignTask;
  final Future<void> Function(String message) onChanged;
  final void Function(LotItem lot) onPrint;
  final String? highlightLotId;
  final GlobalKey? highlightLotKey;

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
                highlighted: lot.id == highlightLotId,
                highlightKey: lot.id == highlightLotId ? highlightLotKey : null,
                onTap: () => onOpenLot(lot),
                onCreateScrap: () => onCreateScrap(lot),
                onAssignTask: () => onAssignTask(lot),
                onChanged: onChanged,
                onPrint: () => onPrint(lot),
              ),
            ),
        ],
      ),
    );
  }
}

/// One lot of the tree, with the actions the session allows.
class _LotRow extends StatefulWidget {
  const _LotRow({
    required this.lot,
    required this.onTap,
    required this.onCreateScrap,
    required this.onAssignTask,
    required this.onChanged,
    required this.onPrint,
    this.highlighted = false,
    this.highlightKey,
  });

  final LotItem lot;
  final VoidCallback onTap;
  final VoidCallback onCreateScrap;
  final VoidCallback onAssignTask;

  /// Called after an action that changes the lot, so the tree reloads.
  final Future<void> Function(String message) onChanged;
  final VoidCallback onPrint;
  /// True for the lot a notification pointed at.
  final bool highlighted;
  /// The key of the highlighted lot row, used to scroll it into view.
  final GlobalKey? highlightKey;

  @override
  State<_LotRow> createState() => _LotRowState();
}

class _LotRowState extends State<_LotRow> {
  bool _busy = false;
  /// Whether the handling details (terms, history) are open under the row.
  bool _detailsOpen = false;

  LotItem get lot => widget.lot;

  /// Only staff file scrap orders; the Owner reviews them instead.
  bool get _canAct =>
      AuthService.isStaff && AuthService.hasPermission(AppPermissions.scrapCreate);

  /// The Owner hands a lot over to one employee, who then files the order.
  bool get _canAssignTask =>
      AuthService.isOwner && AuthService.hasPermission(AppPermissions.scrapAssign);

  /// Pulling goods off the shelf and returning them to the supplier.
  bool get _canQuarantine => AuthService.hasPermission(AppPermissions.scrapCreate);
  bool get _canReturnVendor =>
      AuthService.isOwner || AuthService.hasPermission(AppPermissions.vendorReturnsCreate);

  /// A lot can be handed over when it still holds goods and has no order waiting for review. A
  /// settled order does not block it, and a lot already handed over can be reassigned.
  bool get _canHandOver =>
      _canAssignTask &&
      lot.effectiveStatus != LotStatus.scrapped &&
      (lot.damaged > 0 || lot.onHand > 0) &&
      !lot.scrapOrderBlocksNew;

  Future<void> _run(Future<void> Function() action, String ok) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) await widget.onChanged(ok);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(apiErrorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _quarantine() async {
    final handling = lot.handling;
    if (handling == null) return;
    final done = await showQuarantineDialog(
      context,
      handling: handling,
      lot: (id: lot.id, lotId: lot.lotId, lotNumber: lot.lotNumber, sku: lot.variant.sku),
    );
    if (done != null && mounted) await widget.onChanged(done);
  }

  Future<void> _unassign() async {
    await _run(
      () => LotsService().unassignScrapTask(lot.lotId, lot.id),
      'Đã gỡ giao việc lô ${lot.lotNumber}.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(lot.effectiveStatus);
    // A lot with a task belongs to that employee, so the others cannot file the order for it.
    final assignedToMe = lot.scrapTask?.assignedToUserId == AuthService.userId;
    final assignedToOther = lot.scrapTask != null && !assignedToMe;
    final blocked = lot.effectiveStatus == LotStatus.scrapped;
    // Any lot with stock can be scrapped: an expired lot whole, a lot that still sells in part.
    // Only a pending order blocks a new one.
    final canCreateScrap =
        _canAct &&
        !blocked &&
        !assignedToOther &&
        !lot.scrapOrderBlocksNew &&
        (lot.damaged > 0 || lot.onHand > 0);
    final handling = lot.handling;
    final showReturnSlip =
        _canReturnVendor && !blocked && (handling?.canReturnNow ?? false);
    final showQuarantine =
        _canQuarantine && !blocked && !lot.scrapOrderBlocksNew && (handling?.canQuarantine ?? false);

    return InkWell(
      key: widget.highlightKey,
      onTap: widget.onTap,
      child: Container(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
        decoration: BoxDecoration(
          color: widget.highlighted ? AppTheme.warningBg : null,
          border: widget.highlighted
              ? Border.all(color: AppTheme.warning, width: 1.5)
              : const Border(top: BorderSide(color: AppTheme.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
                    formatDayMedium(lot.expirationDate),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  lot.daysUntilExpiry <= 0
                      ? 'Quá hạn ${-lot.daysUntilExpiry} ngày'
                      : 'Còn ${lot.daysUntilExpiry} ngày',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: lot.daysUntilExpiry <= 0 ? AppTheme.danger : AppTheme.warning,
                  ),
                ),
                Text(
                  'Bán được: ${lot.onHand}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: AppTheme.primary),
                ),
                Text(
                  'Hàng lỗi: ${lot.damaged}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.danger),
                ),
                if (lot.damagedFromAuditAvailable > 0)
                  _Pill(
                    label: 'Hàng lỗi từ kiểm kê: ${lot.damagedFromAuditAvailable}',
                    color: AppTheme.warning,
                  ),
                if (lot.held > 0)
                  _Pill(label: 'Đang chờ hủy: ${lot.held}', color: AppTheme.warning),
                StatusBadge(label: lot.effectiveStatus.label, color: color),
                ..._handlingPills(handling),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Icon(
                  lot.shelfCell == null ? Icons.warning_amber_rounded : Icons.inventory_2_outlined,
                  size: 13,
                  color: lot.shelfCell == null ? AppTheme.warning : AppTheme.muted,
                ),
                const SizedBox(width: 4),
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
            if (lot.scrapOrder != null && lot.scrapOrder!.status == 'PENDING')
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  AuthService.isOwner ||
                          lot.scrapOrder!.createdBy == AuthService.userId ||
                          lot.scrapOrder!.secondCounterUserId == AuthService.userId
                      ? 'Đang có Đơn Hủy ${lot.scrapOrder!.scrapCode}'
                      : 'Đang có Đơn Hủy',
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
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (showReturnSlip)
                  OutlinedButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => VendorReturnScreen(lotItem: lot),
                              ),
                            );
                            if (mounted) await widget.onChanged('Đã trả hàng cho nhà cung cấp.');
                          },
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                    child: const Text('Tạo phiếu trả NCC', style: TextStyle(fontSize: 11.5)),
                  ),
                if (showQuarantine)
                  OutlinedButton(
                    onPressed: _busy ? null : _quarantine,
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6)),
                    child: Text(
                      handling == null ? 'Cách ly' : quarantineButtonText(handling),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                if (handling != null)
                  TextButton(
                    onPressed: () => setState(() => _detailsOpen = !_detailsOpen),
                    child: Text(
                      _detailsOpen ? 'Ẩn xử lý' : 'Xử lý cận date',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                  ),
                if ((lot.barcode ?? '').isNotEmpty)
                  TextButton(
                    onPressed: widget.onPrint,
                    child: const Text('In tem lô', style: TextStyle(fontSize: 11.5)),
                  ),
                if (canCreateScrap)
                  ElevatedButton.icon(
                    onPressed: widget.onCreateScrap,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.danger,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 14),
                    label: const Text('Tạo phiếu hủy hàng', style: TextStyle(fontSize: 11.5)),
                  ),
                if (_canHandOver)
                  OutlinedButton.icon(
                    onPressed: widget.onAssignTask,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      side: const BorderSide(color: AppTheme.primary),
                    ),
                    icon: const Icon(Icons.assignment_ind_outlined, size: 14),
                    label: const Text('Giao việc hủy hàng', style: TextStyle(fontSize: 11.5)),
                  ),
                if (_canAssignTask && lot.scrapTask != null)
                  TextButton(
                    onPressed: _busy ? null : _unassign,
                    child: const Text('Gỡ giao', style: TextStyle(fontSize: 11.5)),
                  ),
              ],
            ),
            if (_detailsOpen && handling != null) _HandlingDetails(handling: handling, lot: lot),
          ],
        ),
      ),
    );
  }

  /// The short pills of the lot's handling: whether it can go back, what was returned, what is off
  /// the shelf, and whether it reached its mark.
  List<Widget> _handlingPills(LotHandling? handling) {
    if (handling == null) return const [];
    final pills = <Widget>[];
    final status = lotReturnStatusLabels[handling.returnInfo.status] ?? handling.returnInfo.status;
    if (handling.stage != 'BEFORE_MARK' || handling.returnInfo.status != 'NOT_STATED') {
      pills.add(_Pill(
        label: handling.returnInfo.status == 'ELIGIBLE' && handling.returnInfo.deadline != null
            ? '$status · đến ${lotDayText(handling.returnInfo.deadline)}'
            : status,
        color: _returnColor(handling.returnInfo.status),
        tooltip: returnTermsLine(handling.returnInfo),
      ));
    }
    if (handling.returnedQuantity > 0) {
      pills.add(_Pill(
        label: 'Đã trả NCC ${handling.returnedQuantity} · còn ${handling.stock}',
        color: AppTheme.success,
        tooltip: returnedLine(handling),
      ));
    }
    if (handling.quarantine != 'NONE') {
      pills.add(_Pill(
        label: quarantineLine(handling),
        color: handling.quarantine == 'FULL' ? AppTheme.muted : AppTheme.warning,
      ));
    }
    if (handling.stage == 'AT_MARK' && handling.nextAction != 'NONE') {
      pills.add(_Pill(label: 'Đến mốc xử lý', color: AppTheme.warning, tooltip: markLine(handling)));
    }
    return pills;
  }

  Color _returnColor(String status) {
    switch (status) {
      case 'ELIGIBLE':
        return AppTheme.success;
      case 'NOT_YET':
      case 'BELOW_MIN_ORDER':
        return AppTheme.warning;
      case 'WINDOW_PASSED':
      case 'CAP_REACHED':
      case 'NOT_RETURNABLE':
        return AppTheme.danger;
      default:
        return AppTheme.muted;
    }
  }
}

/// A small pill of the lot's handling, with a tooltip holding the long text.
class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.color, this.tooltip});

  final String label;
  final Color color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: color)),
    );
    return tooltip == null ? pill : Tooltip(message: tooltip!, child: pill);
  }
}

/// The handling details under a lot row: the mark, the return terms, the cap, the quarantine and
/// the history of quarantines and return slips.
class _HandlingDetails extends StatefulWidget {
  const _HandlingDetails({required this.handling, required this.lot});

  final LotHandling handling;
  final LotItem lot;

  @override
  State<_HandlingDetails> createState() => _HandlingDetailsState();
}

class _HandlingDetailsState extends State<_HandlingDetails> {
  List<LotHistoryEvent>? _history;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    try {
      final rows = await LotsService().getLotHandlingHistory(widget.lot.lotId, widget.lot.id);
      if (mounted) setState(() => _history = rows);
    } catch (_) {
      if (mounted) setState(() => _history = const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.handling;
    final cap = capLine(h.returnInfo);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(markLine(h), style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
          Text(supplierLine(h.returnInfo), style: const TextStyle(fontSize: 11.5, color: AppTheme.muted)),
          Text(returnTermsLine(h.returnInfo), style: const TextStyle(fontSize: 11.5)),
          if (cap != null) Text(cap, style: const TextStyle(fontSize: 11.5)),
          if (returnedLine(h) != null) Text(returnedLine(h)!, style: const TextStyle(fontSize: 11.5)),
          if (h.returnInfo.status == 'ELIGIBLE')
            Text(
              'Có thể trả ngay: ${h.returnInfo.returnableQty} đơn vị'
              '${h.defective > 0 ? ' (không tính ${h.defective} hàng lỗi đã cách ly)' : ''}.',
              style: const TextStyle(fontSize: 11.5),
            ),
          Text(quarantineLine(h), style: const TextStyle(fontSize: 11.5)),
          Text(
            'Việc tiếp theo: ${lotNextActionLabels[h.nextAction] ?? h.nextAction}.',
            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          const Text('Lịch sử xử lý', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
          if (_history == null)
            const Text('Đang tải…', style: TextStyle(fontSize: 11, color: AppTheme.muted))
          else if (_history!.isEmpty)
            const Text('Chưa cách ly hay trả NCC lần nào.', style: TextStyle(fontSize: 11, color: AppTheme.muted))
          else
            for (final event in _history!)
              Text(
                event.isReturn
                    ? '${lotDayText(event.createdAt?.toIso8601String())} · ${event.createdBy} trả NCC ${event.quantity}'
                        '${event.supplierName == null ? '' : ' cho ${event.supplierName}'} · phiếu ${event.returnCode ?? '—'}'
                        '${event.status == 'CANCELLED' ? ' (đã hủy)' : ''}'
                    : '${lotDayText(event.createdAt?.toIso8601String())} · ${event.createdBy} cách ly ${event.quantity}'
                        '${event.reason == 'DEFECTIVE' ? ' hàng lỗi' : ' (cận date)'} · tổng đã cách ly ${event.totalAfter}'
                        '${event.note == null ? '' : ' · ${event.note}'}',
                style: TextStyle(
                  fontSize: 11,
                  color: event.isReturn && event.status == 'CANCELLED' ? AppTheme.subtle : AppTheme.muted,
                ),
              ),
        ],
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
