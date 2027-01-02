import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/realtime/realtime_service.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';
import 'package:abc_app/features/scrap/screens/scrap_detail_screen.dart';
import 'package:abc_app/features/scrap/services/scrap_service.dart';

/// F08 — the scrap orders, split by status.
class ScrapListScreen extends StatefulWidget {
  const ScrapListScreen({super.key});

  @override
  State<ScrapListScreen> createState() => _ScrapListScreenState();
}

class _ScrapListScreenState extends State<ScrapListScreen> {
  final _service = ScrapService();

  List<ScrapOrder> _orders = [];
  ScrapStatistics _statistics = const ScrapStatistics();
  ScrapStatus _status = ScrapStatus.pending;
  bool _isLoading = false;
  String? _error;
  RealtimeHandle? _realtime;

  /// The keyword the staff types, filtering the orders of the current page.
  final _searchController = TextEditingController();
  String _keyword = '';

  /// The page of the list, counted from 1.
  int _page = 1;
  static const int _pageSize = 20;

  /// The number of orders in the current tab, as the list endpoint reports it. It is the
  /// authoritative total: the statistics can be stale or filtered differently.
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _load();
    _watchRealtime();
  }

  /// Phiếu hủy mới hoặc trạng thái đổi (duyệt, từ chối, huỷ) thì danh sách tự cập nhật.
  Future<void> _watchRealtime() async {
    final businessId = await AuthService.getActiveBusinessId();
    if (!mounted || businessId == null) return;
    _realtime = RealtimeService.instance.subscribe(
      subscriptions: [
        RealtimeSubscription(
          table: 'scrap_orders',
          filterColumn: 'business_id',
          filterValue: businessId,
        ),
      ],
      onChange: () => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _realtime?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final orders = await _service.listScrapOrders(
        status: _status,
        skip: (_page - 1) * _pageSize,
        take: _pageSize,
      );
      ScrapStatistics statistics = const ScrapStatistics();
      try {
        statistics = await _service.getStatistics();
      } catch (_) {
        // The statistics are only a summary: a failure must not hide the list.
      }
      if (!mounted) return;
      setState(() {
        _orders = orders.orders;
        _total = orders.total;
        _statistics = statistics;
        if (silent) _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      // The rows already on screen stay: a failed refresh must not blank the list.
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  /// How many pages the current tab holds, from the list's own total.
  int get _totalPages {
    if (_total <= 0) return 1;
    return (_total / _pageSize).ceil();
  }

  /// The orders of the current page that match the keyword.
  List<ScrapOrder> get _visibleOrders {
    final needle = _keyword.trim().toLowerCase();
    if (needle.isEmpty) return _orders;
    return _orders.where((order) {
      final haystack =
          '${order.scrapCode} ${order.variant.productName} ${order.variant.sku} '
          '${order.lotItem?.lotNumber ?? ''}'.toLowerCase();
      return haystack.contains(needle);
    }).toList();
  }

  /// True when a banner or a loading row must sit above the orders.
  bool get _hasHead => _error != null || _isLoading;

  Widget _buildHead() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) MessageBanner(message: _error!, isError: true),
        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Center(
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
              ),
            ),
          ),
      ],
    );
  }

  /// The pager under the list, so the staff can walk the pages of the current tab.
  Widget _buildPager() {
    final total = _total;
    if (_totalPages <= 1) {
      return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(
          '$total phiếu',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _page <= 1
                  ? null
                  : () {
                      setState(() => _page -= 1);
                      _load();
                    },
              child: const Text('Trước', style: TextStyle(fontSize: 12.5)),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '$total phiếu · trang $_page/$_totalPages',
            style: const TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton(
              onPressed: _page >= _totalPages
                  ? null
                  : () {
                      setState(() => _page += 1);
                      _load();
                    },
              child: const Text('Sau', style: TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // The same gate as web: the list needs the lot-read permission.
    if (!AuthService.hasPermission(AppPermissions.lotRead)) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: SafeArea(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: MessageBanner(
              message: 'Bạn không có quyền xem thông tin lô hàng (inventory.lot.read).',
              isError: true,
            ),
          ),
        ),
      );
    }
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
                    label: 'Chờ duyệt',
                    value: _statistics.pendingCount,
                    color: AppTheme.warning,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Đã duyệt',
                    value: _statistics.completedCount,
                    color: AppTheme.success,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Bị từ chối',
                    value: _statistics.rejectedCount,
                    color: AppTheme.danger,
                  ),
                  const SizedBox(width: 8),
                  _CountCard(
                    label: 'Đã hủy bỏ',
                    value: _statistics.cancelledCount,
                    color: AppTheme.muted,
                  ),
                ],
              ),
            ),
            Container(
              color: AppTheme.surface,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.trending_down_rounded, size: 16, color: AppTheme.muted),
                  const SizedBox(width: 6),
                  const Text(
                    'Tổng giá trị tổn thất:',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    formatMoney(_statistics.totalLossValue),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.primary),
                  ),
                ],
              ),
            ),
            Container(
              color: AppTheme.surface,
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Row(
                children: [
                  const Icon(Icons.inventory_2_outlined, size: 15, color: AppTheme.muted),
                  const SizedBox(width: 6),
                  Text(
                    'Hư hỏng: ${_statistics.damagedStockCount}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.sell_outlined, size: 15, color: AppTheme.muted),
                  const SizedBox(width: 6),
                  Text(
                    'Có thể bán: ${_statistics.sellableStockCount}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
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
                  hintText: 'Tìm theo mã phiếu, tên sản phẩm, SKU hoặc số lô',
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
            FilterChipBar<ScrapStatus>(
              options: ScrapStatus.values,
              selected: _status,
              labelOf: (value) => value.label,
              onSelected: (value) {
                setState(() {
                  _status = value;
                  _page = 1;
                });
                _load();
              },
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppTheme.primary,
                onRefresh: _load,
                child: _isLoading && _orders.isEmpty
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                        ),
                      )
                    : _visibleOrders.isEmpty && _error != null
                        ? ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const SizedBox(height: 40),
                              MessageBanner(message: _error!, isError: true),
                            ],
                          )
                        : _visibleOrders.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 40),
                                  EmptyStateView(
                                    title: 'Chưa có phiếu hủy nào',
                                    subtitle: 'Phiếu hủy do nhân viên tạo sẽ xuất hiện ở đây.',
                                    icon: Icons.receipt_long_outlined,
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                                // A banner and a loading row sit above the rows, which stay
                                // visible while a page or tab loads or after a failed refresh.
                                itemCount: _visibleOrders.length + 1 + (_hasHead ? 1 : 0),
                                separatorBuilder: (_, _) => const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  var row = index;
                                  if (_hasHead) {
                                    if (row == 0) return _buildHead();
                                    row -= 1;
                                  }
                                  // The last row is the pager, so the staff can walk the pages.
                                  if (row == _visibleOrders.length) {
                                    return _buildPager();
                                  }
                                  final order = _visibleOrders[row];
                                  return _ScrapOrderCard(
                                    order: order,
                                    onTap: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => ScrapDetailScreen(scrapOrderId: order.id),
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

class _ScrapOrderCard extends StatelessWidget {
  const _ScrapOrderCard({required this.order, required this.onTap});

  final ScrapOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = switch (order.status) {
      ScrapStatus.pending => AppTheme.warning,
      ScrapStatus.completed => AppTheme.success,
      ScrapStatus.rejected => AppTheme.danger,
      ScrapStatus.cancelled => AppTheme.muted,
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.scrapCode,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: AppTheme.primary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${order.variant.productName} • SKU ${order.variant.sku}',
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                      ),
                    ],
                  ),
                ),
                StatusBadge(label: order.status.label, color: color),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                _MiniStat(label: 'Lô', value: order.lotItem?.lotNumber ?? '—'),
                _MiniStat(label: 'Số lượng', value: order.scrapQty?.toString() ?? '—'),
                _MiniStat(label: 'Ảnh', value: '${order.imageCount}'),
                _MiniStat(label: 'Người tạo', value: order.createdByUser?.fullName ?? '—'),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Ngày tạo: ${formatDateTimeShort(order.createdAt)}',
              style: const TextStyle(fontSize: 11, color: AppTheme.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppTheme.subtle, fontWeight: FontWeight.w600),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
        ),
      ],
    );
  }
}
