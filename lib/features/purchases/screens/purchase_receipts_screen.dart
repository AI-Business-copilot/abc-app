import 'dart:async';

import 'package:flutter/material.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart'
    show InvoiceSeasonLabel, seasonAnchorYear, seasonRange;
import '../models/purchase_filters.dart';
import '../models/purchase_models.dart' show formatPurchaseDate;
import '../models/purchase_receipt_models.dart';
import '../services/purchases_service.dart';
import 'create_purchase_order_screen.dart';
import 'create_purchase_receipt_screen.dart';
import 'purchase_receipt_detail_screen.dart';

/// Tab "Đặt hàng" — tra cứu phiếu nhập hàng (PurchaseReceipt).
///
/// Lọc thời gian/tình trạng, tìm mã phiếu · NCC · mã PO · SKU, sắp xếp và
/// tổng hợp số phiếu / số lượng hàng / tổng tiền hàng trên toàn bộ tập lọc.
/// Backend /purchases/receipts không trả `summary` và không có `sort`, nên
/// mobile nạp đủ các trang (tối đa 10 trang) rồi tính và sắp xếp tại chỗ.
/// VAT/giảm giá bị ẩn vì backend F03 chưa có cột dữ liệu tương ứng.
class PurchaseReceiptsScreen extends StatefulWidget {
  const PurchaseReceiptsScreen({super.key});

  @override
  State<PurchaseReceiptsScreen> createState() => _PurchaseReceiptsScreenState();
}

class _PurchaseReceiptsScreenState extends State<PurchaseReceiptsScreen> {
  static const _statuses = <String?>[null, 'RECEIVED', 'CANCELLED'];
  static const _pageSize = 100;
  static const _maxPages = 10;
  static const _maxDetailFetches = 30;

  final _service = PurchasesService();
  final _searchController = TextEditingController();

  Timer? _debounce;
  List<PurchaseReceipt> _receipts = const [];
  DateTimeRange? _customRange;
  PurchaseSeason? _season;
  PurchaseTimeRange _range = PurchaseTimeRange.all;
  PurchaseReceiptSort _sort = PurchaseReceiptSort.newest;
  String? _keyword;
  String? _status;
  bool _loading = false;
  bool _loadingDetails = false;
  String? _error;
  int _detailToken = 0;

  bool get _canRead =>
      AuthService.hasPermission('inventory.read') &&
      AuthService.hasPermission('finance.read');

  bool get _canWrite => AuthService.hasPermission('inventory.receive');

  PurchaseDateRange get _dateRange => resolvePurchaseDateRange(
    range: _range,
    customFrom: _customRange?.start,
    customTo: _customRange?.end,
    season: _season,
  );

  PurchaseReceiptSummary get _summary =>
      PurchaseReceiptSummary.fromReceipts(_receipts);

  List<PurchaseReceipt> get _sorted {
    final list = List<PurchaseReceipt>.from(_receipts);
    int byDate(PurchaseReceipt a, PurchaseReceipt b) =>
        DateTime.tryParse(a.receivedAt)?.compareTo(
          DateTime.tryParse(b.receivedAt) ??
              DateTime.fromMillisecondsSinceEpoch(0),
        ) ??
        0;
    int byCode(PurchaseReceipt a, PurchaseReceipt b) =>
        a.code.compareTo(b.code);
    int byAmount(PurchaseReceipt a, PurchaseReceipt b) => decimalMoneyToCents(
      a.totalAmount,
    ).compareTo(decimalMoneyToCents(b.totalAmount));

    switch (_sort) {
      case PurchaseReceiptSort.newest:
        list.sort((a, b) => byDate(b, a));
      case PurchaseReceiptSort.oldest:
        list.sort(byDate);
      case PurchaseReceiptSort.codeAsc:
        list.sort(byCode);
      case PurchaseReceiptSort.codeDesc:
        list.sort((a, b) => byCode(b, a));
      case PurchaseReceiptSort.amountDesc:
        list.sort((a, b) => byAmount(b, a));
      case PurchaseReceiptSort.amountAsc:
        list.sort(byAmount);
    }
    return list;
  }

  @override
  void initState() {
    super.initState();
    if (_canRead) _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_canRead) return;
    _detailToken++;
    setState(() {
      _loading = true;
      _error = null;
    });
    final range = _dateRange;
    try {
      final first = await _service.getReceipts(
        search: _keyword,
        status: _status,
        from: range.from,
        to: range.to,
        pageSize: _pageSize,
      );
      final all = List<PurchaseReceipt>.from(first.items);
      final pages = first.totalPages < _maxPages ? first.totalPages : _maxPages;
      for (var page = 2; page <= pages; page++) {
        final next = await _service.getReceipts(
          search: _keyword,
          status: _status,
          from: range.from,
          to: range.to,
          page: page,
          pageSize: _pageSize,
        );
        all.addAll(next.items);
      }
      if (!mounted) return;
      setState(() => _receipts = all);
      await _loadItemDetails();
    } catch (e) {
      if (mounted) setState(() => _error = _service.messageOf(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Danh sách phiếu không có dòng hàng. Nạp chi tiết một số phiếu gần đây
  /// để có số lượng hàng chính xác; khi quá nhiều thì ghi rõ giới hạn.
  Future<void> _loadItemDetails() async {
    final token = ++_detailToken;
    final targets = _receipts.take(_maxDetailFetches).toList();
    if (targets.isEmpty) return;
    setState(() => _loadingDetails = true);
    final results = await Future.wait(
      targets.map(
        (r) =>
            _service.getReceipt(r.id).onError<PurchaseReceipt>((error, _) => r),
      ),
    );
    if (!mounted || token != _detailToken) return;
    final byId = {for (final r in results) r.id: r};
    setState(() {
      _receipts = [for (final r in _receipts) byId[r.id] ?? r];
      _loadingDetails = false;
    });
  }

  void _applyFilters(VoidCallback change) {
    change();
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

  Future<void> _pickSeason() async {
    final now = DateTime.now();
    final anchor = seasonAnchorYear(now);
    final picked = await showModalBottomSheet<PurchaseSeason>(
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
                  'Chọn mùa nhập hàng',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            for (final season in PurchaseSeason.values)
              ListTile(
                dense: true,
                leading: const Icon(
                  Icons.eco_outlined,
                  size: 20,
                  color: AppTheme.accent,
                ),
                title: Text(
                  season.label,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${season.monthsLabel} · ${_seasonYears(season, anchor)}',
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                ),
                trailing:
                    _range == PurchaseTimeRange.season && _season == season
                    ? const Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: AppTheme.accent,
                      )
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
      _range = PurchaseTimeRange.season;
    });
  }

  String _seasonYears(PurchaseSeason season, int anchor) {
    final bounds = seasonRange(season, anchor);
    return bounds.from.year == bounds.to.year
        ? '${bounds.from.year}'
        : '${bounds.from.year} – ${bounds.to.year}';
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _customRange,
      helpText: 'Chọn khoảng ngày nhập',
      saveText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    _applyFilters(() {
      _customRange = picked;
      _range = PurchaseTimeRange.custom;
    });
  }

  void _onRange(PurchaseTimeRange range) {
    if (range == PurchaseTimeRange.custom) {
      _pickCustomRange();
      return;
    }
    if (range == PurchaseTimeRange.season) {
      _pickSeason();
      return;
    }
    if (_range == range) return;
    _applyFilters(() => _range = range);
  }

  Future<void> _pickSort() async {
    final picked = await showModalBottomSheet<PurchaseReceiptSort>(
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
                  'Sắp xếp phiếu nhập',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            for (final option in PurchaseReceiptSort.values)
              ListTile(
                dense: true,
                leading: Icon(
                  option == _sort
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  size: 18,
                  color: option == _sort ? AppTheme.accent : AppTheme.subtle,
                ),
                title: Text(
                  option.label,
                  style: const TextStyle(fontSize: 13.5),
                ),
                onTap: () => Navigator.of(ctx).pop(option),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted || picked == _sort) return;
    setState(() => _sort = picked);
  }

  Future<void> _openCreateMenu() async {
    if (!_canWrite) {
      _showMessage('Bạn cần quyền inventory.receive để nhập hàng.');
      return;
    }
    final choice = await showModalBottomSheet<String>(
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
                  'Thêm mới',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                ),
              ),
            ),
            ListTile(
              leading: const Icon(
                Icons.inventory_2_outlined,
                color: AppTheme.accent,
              ),
              title: const Text('Tạo phiếu nhập hàng'),
              subtitle: const Text('Nhận hàng từ đơn đặt hàng có sẵn'),
              onTap: () => Navigator.of(ctx).pop('receipt'),
            ),
            ListTile(
              leading: const Icon(
                Icons.shopping_cart_outlined,
                color: AppTheme.accent,
              ),
              title: const Text('Tạo đơn đặt hàng NCC'),
              subtitle: const Text('Lập PO mới, có thêm NCC và sản phẩm'),
              onTap: () => Navigator.of(ctx).pop('order'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    if (choice == 'receipt') {
      await _openCreateReceipt();
    } else {
      await _openCreateOrder();
    }
  }

  Future<void> _openCreateReceipt() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreatePurchaseReceiptScreen()),
    );
    if (created == true && mounted) {
      _showMessage('Đã tạo phiếu nhập hàng.');
      _load();
    }
  }

  Future<void> _openCreateOrder() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreatePurchaseOrderScreen()),
    );
    if (created == true && mounted) {
      _showMessage(
        'Đã tạo đề nghị mua. Chủ cửa hàng cần duyệt trước khi nhận hàng.',
      );
    }
  }

  Future<void> _openDetail(PurchaseReceipt receipt) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PurchaseReceiptDetail(api: _service, id: receipt.id),
      ),
    );
    if (mounted) _load();
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(
          message:
              'Bạn cần quyền inventory.read + finance.read để xem phiếu nhập.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Đặt hàng'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Làm mới',
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              onPressed: _openCreateMenu,
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Thêm phiếu'),
            )
          : null,
      body: Column(
        children: [
          _buildSearch(),
          _buildFilters(),
          _buildSummary(),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return Container(
      color: AppTheme.background,
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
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
            hintText: 'Tìm mã phiếu, NCC, mã PO hoặc SKU',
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
    final range = _dateRange;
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
              itemCount: PurchaseTimeRange.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, index) {
                final option = PurchaseTimeRange.values[index];
                final active = option == _range;
                return ChoiceChip(
                  label: Text(
                    option.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: active ? Colors.white : AppTheme.muted,
                    ),
                  ),
                  selected: active,
                  onSelected: (_) => _onRange(option),
                  backgroundColor: AppTheme.background,
                  selectedColor: AppTheme.accent,
                  side: BorderSide(
                    color: active ? AppTheme.accent : AppTheme.border,
                  ),
                  showCheckmark: false,
                  visualDensity: VisualDensity.compact,
                );
              },
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: InkWell(
                  onTap: _pickSort,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.swap_vert_rounded,
                          size: 15,
                          color: AppTheme.subtle,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _sort.label,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ),
                        const Icon(
                          Icons.expand_more_rounded,
                          size: 14,
                          color: AppTheme.subtle,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SizedBox(
                  height: 30,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _statuses.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (_, index) {
                      final option = _statuses[index];
                      final active = option == _status;
                      return ChoiceChip(
                        label: Text(
                          option == null
                              ? 'Tất cả'
                              : receiptStatusLabel(option),
                          style: TextStyle(
                            fontSize: 11.5,
                            color: active ? Colors.white : AppTheme.muted,
                          ),
                        ),
                        selected: active,
                        onSelected: (_) =>
                            _applyFilters(() => _status = option),
                        backgroundColor: AppTheme.background,
                        selectedColor: AppTheme.accent,
                        side: BorderSide(
                          color: active ? AppTheme.accent : AppTheme.border,
                        ),
                        showCheckmark: false,
                        visualDensity: VisualDensity.compact,
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(Icons.date_range_rounded, size: 12, color: AppTheme.subtle),
              const SizedBox(width: 4),
              Text(
                range.label,
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
              const SizedBox(width: 6),
              Text(
                '· ${range.rangeText}',
                style: const TextStyle(fontSize: 11, color: AppTheme.subtle),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final summary = _summary;
    final missingDetail = _receipts.length > _maxDetailFetches;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 6, 16, 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: AppTheme.pastelCream,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
      ),
      child: Row(
        children: [
          Expanded(
            child: _statBlock(
              label: 'SỐ PHIẾU',
              value: '${summary.receiptCount}',
              note: summary.cancelledCount > 0
                  ? '${summary.cancelledCount} phiếu hủy'
                  : 'Trong khoảng đã lọc',
            ),
          ),
          Container(width: 1, height: 36, color: AppTheme.border),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _statBlock(
                label: 'SỐ LƯỢNG HÀNG',
                value: '${summary.totalQty}',
                note: _loadingDetails
                    ? 'Đang đếm dòng hàng…'
                    : missingDetail
                    ? '$_maxDetailFetches phiếu đầu'
                    : 'Đã nhận',
              ),
            ),
          ),
          Container(width: 1, height: 36, color: AppTheme.border),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: _statBlock(
                label: 'TỔNG TIỀN HÀNG',
                value: formatDecimalMoney(summary.totalAmount),
                color: AppTheme.accent,
                note: summary.debtAmount == '0.00'
                    ? 'Đã trả ${formatDecimalMoney(summary.paidAmount)}'
                    : 'Công nợ ${formatDecimalMoney(summary.debtAmount)}',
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
    Color? color,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 9.5, color: AppTheme.subtle),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          note ?? '',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 10, color: AppTheme.muted),
        ),
      ],
    );
  }

  Widget _buildList() {
    if (_loading && _receipts.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppTheme.accent,
        ),
      );
    }
    if (_error != null && _receipts.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.cloud_off_rounded,
                size: 38,
                color: AppTheme.subtle,
              ),
              const SizedBox(height: 10),
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppTheme.muted, fontSize: 13),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    final list = _sorted;
    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.inventory_2_outlined,
                size: 42,
                color: AppTheme.subtle,
              ),
              const SizedBox(height: 10),
              const Text(
                'Chưa có phiếu nhập hàng',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Đổi bộ lọc hoặc tạo phiếu nhập từ một đơn đặt hàng.',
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
      onRefresh: _load,
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 90),
        itemCount: list.length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          if (index == list.length) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                '${list.length} phiếu · Tổng tiền không gồm phiếu hủy',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, color: AppTheme.subtle),
              ),
            );
          }
          return _buildCard(list[index]);
        },
      ),
    );
  }

  Widget _buildCard(PurchaseReceipt receipt) {
    final status = receiptStatusColor(receipt.status);
    final cancelled = receipt.status.toUpperCase() == 'CANCELLED';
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
        child: InkWell(
          borderRadius: BorderRadius.circular(AppTheme.radiusCard),
          onTap: () => _openDetail(receipt),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      formatDecimalMoney(receipt.totalAmount),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: cancelled ? AppTheme.subtle : AppTheme.primary,
                        decoration: cancelled
                            ? TextDecoration.lineThrough
                            : null,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: status.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      receiptStatusLabel(receipt.status),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: status,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.confirmation_number_outlined,
                    size: 13,
                    color: AppTheme.subtle,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      receipt.code,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    formatPurchaseDate(receipt.receivedAt, withTime: true),
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Icon(
                    Icons.business_outlined,
                    size: 13,
                    color: AppTheme.subtle,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      receipt.supplierName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: AppTheme.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (receipt.poCode.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  'PO: ${receipt.poCode}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.subtle),
                ),
              ],
              const SizedBox(height: 7),
              const Divider(height: 1, color: AppTheme.border),
              const SizedBox(height: 7),
              Row(
                children: [
                  _cardMeta(
                    Icons.inventory_2_outlined,
                    '${receipt.itemCount} dòng hàng',
                  ),
                  const SizedBox(width: 14),
                  _cardMeta(
                    Icons.numbers_rounded,
                    '${receipt.totalQty} sản phẩm',
                  ),
                  const Spacer(),
                  Text(
                    receipt.debtAmount == '0.00'
                        ? 'Đã trả đủ'
                        : 'Còn nợ ${formatDecimalMoney(receipt.debtAmount)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: receipt.debtAmount == '0.00'
                          ? AppTheme.accent
                          : AppTheme.primary,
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

  Widget _cardMeta(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 12, color: AppTheme.subtle),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11, color: AppTheme.muted)),
      ],
    );
  }
}
