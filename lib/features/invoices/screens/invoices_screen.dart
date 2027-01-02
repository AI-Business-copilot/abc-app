import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import '../../sales/screens/sales_screen.dart';
import '../models/invoice_filters.dart';
import '../models/invoice_models.dart';
import '../services/invoice_service.dart';
import '../widgets/invoice_status_badge.dart';
import 'invoice_detail_screen.dart';

/// Tab "Hóa đơn" — tra cứu đơn bán hàng trên mobile.
///
/// Lọc theo thời gian (hôm nay, tuần, tháng, quý, năm, mùa, tùy chọn),
/// trạng thái, tìm theo mã/tên khách/số điện thoại và sắp xếp.
/// Số hóa đơn + tổng doanh thu lấy từ `summary` của API để đúng trên toàn bộ
/// tập kết quả, không chỉ trang đang tải.
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final _service = InvoiceService();
  final _searchController = TextEditingController();

  InvoicePage _page = InvoicePage(
    items: const [],
    page: 1,
    pageSize: 20,
    total: 0,
    totalPages: 1,
  );
  Timer? _debounce;

  /// Đổi bộ lọc liên tục có thể làm phản hồi cũ về sau phản hồi mới.
  /// Mỗi lần gọi API tăng số này và bỏ qua phản hồi không còn là mới nhất.
  int _requestId = 0;

  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  String? _keyword;
  String? _status;
  InvoiceTimeRange _range = InvoiceTimeRange.all;
  InvoiceSeason _season = currentSeason(DateTime.now());
  DateTimeRange? _customRange;
  InvoiceSort _sort = InvoiceSort.newest;

  @override
  void initState() {
    super.initState();
    if (_canRead()) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  bool _canRead() => AuthService.hasPermission('orders.read');

  InvoiceDateRange get _dateRange => resolveInvoiceDateRange(
        range: _range,
        customFrom: _customRange?.start,
        customTo: _customRange?.end,
        season: _season,
      );

  Future<void> _load({bool append = false}) async {
    if (!_canRead()) return;
    final requestId = ++_requestId;
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });

    final range = _dateRange;
    final nextPage = append ? _page.page + 1 : 1;
    try {
      final result = await _service.getInvoices(
        search: _keyword,
        status: _status,
        from: range.from,
        to: range.to,
        sort: _sort,
        page: nextPage,
        pageSize: 20,
      );
      if (!mounted || requestId != _requestId) return;
      setState(() {
        _page = append
            ? InvoicePage(
                items: [..._page.items, ...result.items],
                page: result.page,
                pageSize: result.pageSize,
                total: result.total,
                totalPages: result.totalPages,
                summary: result.summary,
              )
            : result;
      });
    } catch (e) {
      if (!mounted || requestId != _requestId) return;
      if (append) {
        // Đã có danh sách trên màn hình: báo lỗi bằng snackbar thay vì xóa danh sách.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(_message(e))),
        );
      } else {
        setState(() => _error = _message(e));
      }
    } finally {
      if (mounted && requestId == _requestId) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  /// Đổi bộ lọc rồi tải lại từ trang đầu.
  void _applyFilters(VoidCallback change) {
    setState(change);
    _load();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _keyword = value.trim());
      _load();
    });
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() => _keyword = null);
    _load();
  }

  String _message(Object error) {
    final text = error.toString();
    if (text.contains('403')) return 'Bạn không có quyền truy xuất hóa đơn.';
    if (text.contains('404')) return 'Không tìm thấy hóa đơn.';
    if (text.contains('400')) return 'Bộ lọc không hợp lệ. Thử lại với khoảng ngày khác.';
    return 'Không tải được hóa đơn. Kiểm tra kết nối máy chủ.';
  }

  void _openDetail(InvoiceOrder invoice) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoiceDetailScreen(id: invoice.id, code: invoice.code),
      ),
    );
  }

  Future<void> _openSales() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Bán hàng')),
          body: const SalesScreen(),
        ),
      ),
    );
    if (mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead()) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(
          message: 'Bạn không có quyền orders.read để truy xuất hóa đơn.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Hóa đơn'),
        actions: [
          if (AuthService.hasPermission('orders.create') &&
              AuthService.hasPermission('inventory.read'))
            IconButton(
              icon: const Icon(Icons.point_of_sale_rounded),
              tooltip: 'Bán hàng tại quầy',
              onPressed: _openSales,
            ),
          IconButton(
            icon: const Icon(Icons.swap_vert_rounded),
            tooltip: 'Sắp xếp',
            onPressed: _loading ? null : _pickSort,
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _loading ? null : () => _load(),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildSearch(),
          _buildFilters(),
          _buildSummaryBar(),
          _buildListHeader(),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      color: AppTheme.background,
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
          boxShadow: AppTheme.softShadow,
        ),
        child: TextField(
          controller: _searchController,
          textInputAction: TextInputAction.search,
          onChanged: _onSearchChanged,
          onSubmitted: (value) {
            _debounce?.cancel();
            setState(() => _keyword = value.trim());
            _load();
          },
          decoration: InputDecoration(
            hintText: 'Tìm mã hóa đơn, tên khách hoặc số điện thoại',
            prefixIcon: const Icon(Icons.search_rounded, size: 19, color: AppTheme.muted),
            suffixIcon: _searchController.text.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.close_rounded, size: 17),
                    tooltip: 'Xóa tìm kiếm',
                    onPressed: _clearSearch,
                  ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              borderSide: const BorderSide(color: AppTheme.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              borderSide: const BorderSide(color: AppTheme.accent, width: 1.5),
            ),
            isDense: true,
          ),
        ),
      ),
    );
  }

  Widget _buildFilters() {
    return Container(
      color: AppTheme.background,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: InvoiceTimeRange.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 7),
              itemBuilder: (context, index) {
                final range = InvoiceTimeRange.values[index];
                return _filterChip(
                  label: _rangeLabel(range),
                  active: _range == range,
                  onTap: () => _selectRange(range),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 30,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: 4,
              separatorBuilder: (_, _) => const SizedBox(width: 7),
              itemBuilder: (context, index) {
                final status = switch (index) {
                  0 => null,
                  1 => 'COMPLETED',
                  2 => 'DRAFT',
                  _ => 'CANCELLED',
                };
                final label = switch (status) {
                  null => 'Mọi trạng thái',
                  'COMPLETED' => 'Hoàn tất',
                  'DRAFT' => 'Nháp',
                  _ => 'Đã hủy',
                };
                return _filterChip(
                  label: label,
                  active: _status == status,
                  onTap: () {
                    if (_status == status) return;
                    _applyFilters(() => _status = status);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  String _rangeLabel(InvoiceTimeRange range) {
    switch (range) {
      case InvoiceTimeRange.all:
        return 'Tất cả';
      case InvoiceTimeRange.today:
        return 'Hôm nay';
      case InvoiceTimeRange.week:
        return 'Tuần này';
      case InvoiceTimeRange.month:
        return 'Tháng này';
      case InvoiceTimeRange.quarter:
        return 'Quý này';
      case InvoiceTimeRange.year:
        return 'Năm nay';
      case InvoiceTimeRange.season:
        return _range == InvoiceTimeRange.season ? _season.label : 'Mùa';
      case InvoiceTimeRange.custom:
        if (_range != InvoiceTimeRange.custom || _customRange == null) return 'Tùy chọn';
        final start = _customRange!.start;
        final end = _customRange!.end;
        return '${_shortDay(start)} – ${_shortDay(end)}';
    }
  }

  static String _shortDay(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}';

  void _selectRange(InvoiceTimeRange range) {
    if (range == InvoiceTimeRange.season) {
      _pickSeason();
      return;
    }
    if (range == InvoiceTimeRange.custom) {
      _pickCustomRange();
      return;
    }
    if (_range == range) return;
    _applyFilters(() => _range = range);
  }

  Future<void> _pickSeason() async {
    final now = DateTime.now();
    final anchor = seasonAnchorYear(now);
    final picked = await showModalBottomSheet<InvoiceSeason>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Chọn mùa',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            for (final season in InvoiceSeason.values)
              ListTile(
                dense: true,
                leading: const Icon(Icons.eco_outlined, size: 20, color: AppTheme.accent),
                title: Text(
                  season.label,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
                ),
                subtitle: Text(
                  _seasonSubtitle(season, anchor),
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                ),
                trailing: _range == InvoiceTimeRange.season && _season == season
                    ? const Icon(Icons.check_circle_rounded, size: 18, color: AppTheme.accent)
                    : null,
                onTap: () => Navigator.of(ctx).pop(season),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    _applyFilters(() {
      _season = picked;
      _range = InvoiceTimeRange.season;
    });
  }

  String _seasonSubtitle(InvoiceSeason season, int anchor) {
    final bounds = seasonRange(season, anchor);
    final years = bounds.from.year == bounds.to.year
        ? '${bounds.from.year}'
        : '${bounds.from.year} – ${bounds.to.year}';
    return '${season.monthsLabel} · $years';
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: today,
      initialDateRange: _customRange,
      helpText: 'Chọn khoảng ngày',
      saveText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    _applyFilters(() {
      _customRange = picked;
      _range = InvoiceTimeRange.custom;
    });
  }

  Future<void> _pickSort() async {
    final picked = await showModalBottomSheet<InvoiceSort>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Sắp xếp hóa đơn',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            for (final option in InvoiceSort.values)
              ListTile(
                dense: true,
                leading: Icon(
                  option == _sort ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                  size: 18,
                  color: option == _sort ? AppTheme.accent : AppTheme.subtle,
                ),
                title: Text(
                  option.label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: option == _sort ? FontWeight.w800 : FontWeight.w600,
                  ),
                ),
                onTap: () => Navigator.of(ctx).pop(option),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || picked == _sort || !mounted) return;
    _applyFilters(() => _sort = picked);
  }

  Widget _filterChip({
    required String label,
    required bool active,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : AppTheme.surface,
          borderRadius: BorderRadius.circular(AppTheme.radiusPill),
          border: Border.all(color: active ? AppTheme.primary : AppTheme.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.w700 : FontWeight.w600,
            color: active ? Colors.white : AppTheme.muted,
          ),
        ),
      ),
    );
  }

  /// Số hóa đơn + tổng doanh thu của toàn bộ tập khớp bộ lọc.
  Widget _buildSummaryBar() {
    final summary = _page.summary;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 0),
      padding: const EdgeInsets.fromLTRB(16, 13, 16, 13),
      decoration: BoxDecoration(
        color: AppTheme.pastelMint,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      ),
      child: Row(
        children: [
          Expanded(
            child: _statBlock(
              label: 'SỐ HÓA ĐƠN',
              value: '${summary.orderCount}',
              note: summary.hasCancelled
                  ? '${summary.revenueOrderCount} đơn tính doanh thu'
                  : 'Trong khoảng đã lọc',
            ),
          ),
          Container(width: 1, height: 36, color: AppTheme.border),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 14),
              child: _statBlock(
                label: 'TỔNG DOANH THU',
                value: formatInvoiceMoney(summary.totalNetAmount),
                color: AppTheme.accent,
                note: summary.hasCancelled
                    ? 'Không gồm ${summary.orderCount - summary.revenueOrderCount} đơn hủy'
                    : 'Đã trừ giảm giá',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statBlock({
    required String label,
    required String value,
    String? note,
    Color color = AppTheme.primary,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w800,
            color: AppTheme.muted,
            letterSpacing: 0.4,
          ),
        ),
        const SizedBox(height: 3),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color),
          ),
        ),
        if (note != null)
          Text(
            note,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 9.5, color: AppTheme.subtle),
          ),
      ],
    );
  }

  Widget _buildListHeader() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 10, 2),
      child: Row(
        children: [
          Expanded(
            child: Text(
              _dateRange.rangeText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
          ),
          TextButton.icon(
            onPressed: _loading ? null : _pickSort,
            icon: const Icon(Icons.swap_vert_rounded, size: 15),
            label: Text(_sort.label),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.accent,
              textStyle: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
      );
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 38, color: AppTheme.subtle),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed: () => _load(),
                child: const Text('Thử lại'),
              ),
            ],
          ),
        ),
      );
    }
    if (_page.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.receipt_long_outlined, size: 42, color: AppTheme.subtle),
              SizedBox(height: 10),
              Text(
                'Không có hóa đơn nào',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: AppTheme.primary),
              ),
              SizedBox(height: 4),
              Text(
                'Thử đổi khoảng thời gian, trạng thái hoặc từ khóa tìm kiếm.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: () => _load(),
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 112),
        itemCount: _page.items.length + (_page.hasMore ? 1 : 0),
        separatorBuilder: (context, index) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          if (index == _page.items.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: OutlinedButton(
                onPressed: _loadingMore ? null : () => _load(append: true),
                child: _loadingMore
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Xem thêm hóa đơn'),
              ),
            );
          }
          return _buildCard(_page.items[index]);
        },
      ),
    );
  }

  Widget _buildCard(InvoiceOrder invoice) {
    const maxItemLines = 3;
    final items = invoice.items;
    final hidden = items.length - maxItemLines;
    final customer = invoice.customerPhone.isEmpty
        ? invoice.customerDisplayName
        : '${invoice.customerDisplayName} · ${invoice.customerPhone}';

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _openDetail(invoice),
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'HĐ ${invoice.code.isNotEmpty ? invoice.code : invoice.id.substring(0, invoice.id.length.clamp(0, 8))}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  InvoiceStatusBadge(status: invoice.status),
                ],
              ),
              const SizedBox(height: 5),
              _metaRow(
                Icons.schedule_rounded,
                '${formatInvoiceDate(invoice.createdAt)}  •  ${invoice.itemCount} món · ${invoice.totalQuantity} SP',
              ),
              const SizedBox(height: 3),
              _metaRow(Icons.person_outline_rounded, customer),
              const Divider(height: 15, color: AppTheme.border),
              ...items.take(maxItemLines).map(_itemLine),
              if (hidden > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Text(
                    '+ $hidden món khác',
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accent,
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Row(
                children: [
                  const Text(
                    'Khách cần trả',
                    style: TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                  const Spacer(),
                  Text(
                    formatInvoiceMoney(invoice.totalNetAmount),
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.accent,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _metaRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 12, color: AppTheme.subtle),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: AppTheme.muted),
          ),
        ),
      ],
    );
  }

  Widget _itemLine(InvoiceItem item) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${formatInvoiceQuantity(item.quantity)} × ${item.productName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, color: AppTheme.primary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatInvoiceMoney(item.subtotal),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.muted),
          ),
        ],
      ),
    );
  }
}
