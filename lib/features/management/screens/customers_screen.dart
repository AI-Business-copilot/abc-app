import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import '../models/customer_insights.dart';
import '../models/customer_model.dart';
import '../services/customer_insights_service.dart';
import '../services/customer_service.dart';
import '../widgets/management_stat_card.dart';
import '../widgets/time_range_filter.dart';
import 'customer_detail_screen.dart';

/// Danh sách khách hàng: tìm kiếm, thêm mới, sắp xếp và tổng chi tiêu theo kỳ.
/// API /sales/customers chỉ trả id/name/phone nên các thông tin còn lại được
/// lấy từ hóa đơn/phiếu trả tương ứng thay vì bịa dữ liệu.
class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _service = CustomerService();
  final _insights = CustomerInsightsService();
  final _searchController = TextEditingController();
  final _dateFmt = DateFormat('dd/MM');
  Timer? _debounce;

  List<CustomerItem> _customers = const [];
  Map<String, CustomerSpend> _spend = const {};
  InvoiceDateRange _range = InvoiceDateRange.all;
  InvoiceTimeRange _rangeType = InvoiceTimeRange.all;
  CustomerSort _sort = CustomerSort.newest;
  String? _keyword;
  bool _loading = true;
  String? _error;
  bool _truncated = false;

  bool get _canRead =>
      AuthService.hasPermission('orders.read') ||
      AuthService.hasPermission('orders.create');
  bool get _canWrite => AuthService.hasPermission('orders.create');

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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final customers = <CustomerItem>[];
      for (var page = 1; page <= 10; page++) {
        final result = await _service.getCustomers(
          search: _keyword,
          page: page,
          pageSize: 100,
        );
        customers.addAll(result.items);
        if (page >= result.totalPages) break;
      }
      final orders = await _insights.loadOrders(range: _range);
      if (!mounted) return;
      setState(() {
        _customers = customers;
        _spend = aggregateCustomerSpend(orders);
        _truncated = customers.length >= 1000 || orders.length >= 1000;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _service.messageOf(e);
        _loading = false;
      });
    }
  }

  List<CustomerItem> get _sortedCustomers {
    final items = [..._customers];
    int spent(String id) => _spend[id]?.amountCents ?? 0;
    switch (_sort) {
      case CustomerSort.newest:
        items.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case CustomerSort.oldest:
        items.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case CustomerSort.nameAsc:
        items.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      case CustomerSort.nameDesc:
        items.sort((a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()));
      case CustomerSort.spentDesc:
        items.sort((a, b) => spent(b.id).compareTo(spent(a.id)));
      case CustomerSort.spentAsc:
        items.sort((a, b) => spent(a.id).compareTo(spent(b.id)));
    }
    return items;
  }

  int get _totalSpentCents =>
      _spend.values.fold<int>(0, (sum, e) => sum + e.amountCents);

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _keyword = value.trim().isEmpty ? null : value.trim());
      _load();
    });
  }

  Future<void> _pickSort() async {
    final picked = await showManagementOptionSheet<CustomerSort>(
      context: context,
      title: 'Sắp xếp khách hàng',
      options: CustomerSort.values,
      label: (option) => option.label,
      selected: _sort,
    );
    if (picked == null || !mounted) return;
    setState(() => _sort = picked);
  }

  Future<void> _createCustomer() async {
    if (!_canWrite) {
      _message('Bạn cần quyền orders.create để thêm khách hàng.');
      return;
    }
    final name = TextEditingController();
    final phone = TextEditingController();
    final formKey = GlobalKey<FormState>();
    var saving = false;
    String? dialogError;

    final created = await showDialog<CustomerItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Thêm khách hàng'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Tên khách hàng *', isDense: true),
                  validator: (v) =>
                      v != null && v.trim().isNotEmpty ? null : 'Nhập tên khách hàng.',
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Số điện thoại *', isDense: true),
                  validator: (v) =>
                      v != null && v.trim().isNotEmpty ? null : 'Nhập số điện thoại.',
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(dialogError!,
                      style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Hủy')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      try {
                        final item = await _service.createCustomer(
                          name: name.text.trim(),
                          phone: phone.text.trim(),
                        );
                        if (ctx.mounted) Navigator.pop(ctx, item);
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDialogState(() {
                          saving = false;
                          dialogError = _service.messageOf(e);
                        });
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Thêm'),
            ),
          ],
        ),
      ),
    );
    if (created == null || !mounted) return;
    _message('Đã thêm khách hàng "${created.name}".');
    await _load();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));
  }

  void _openDetail(CustomerItem customer) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CustomerDetailScreen(
        customer: customer,
        initialRange: _range,
        initialRangeType: _rangeType,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(title: const Text('Khách hàng')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('Bạn không có quyền xem dữ liệu khách hàng.',
                textAlign: TextAlign.center, style: TextStyle(color: AppTheme.muted)),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Khách hàng'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _load,
          ),
          if (_canWrite)
            IconButton(
              tooltip: 'Thêm khách hàng',
              icon: const Icon(Icons.person_add_alt_1_outlined),
              onPressed: _createCustomer,
            ),
        ],
      ),
      body: Column(
        children: [
          _buildSearch(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TimeRangeFilter(
              initialRange: _rangeType,
              onChanged: (range, type) {
                setState(() {
                  _range = range;
                  _rangeType = type;
                });
                _load();
              },
            ),
          ),
          _buildSummary(),
          _buildSortBar(),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      color: AppTheme.surface,
      child: TextField(
        controller: _searchController,
        textInputAction: TextInputAction.search,
        onChanged: _onSearch,
        decoration: InputDecoration(
          hintText: 'Tìm tên hoặc số điện thoại',
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
                  tooltip: 'Xóa tìm kiếm',
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _keyword = null);
                    _load();
                  },
                ),
          isDense: true,
        ),
      ),
    );
  }

  Widget _buildSummary() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
      child: ManagementStatRow(cards: [
        ManagementStatCard(
          label: 'Số khách hàng',
          value: '${_customers.length}',
          icon: Icons.people_outline,
          note: _truncated ? 'Đã giới hạn 1000 bản ghi' : null,
        ),
        ManagementStatCard(
          label: 'Tổng tiền bán được',
          value: formatDecimalMoney(centsToDecimalMoney(_totalSpentCents)),
          note: 'Theo kỳ: ${_range.label}',
          icon: Icons.attach_money_rounded,
        ),
      ]),
    );
  }

  Widget _buildSortBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          Text('Sắp xếp: ',
              style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
          const SizedBox(width: 4),
          InkWell(
            onTap: _pickSort,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_sort.label,
                      style: const TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w700, color: AppTheme.accent)),
                  const SizedBox(width: 4),
                  const Icon(Icons.expand_more_rounded, size: 15, color: AppTheme.accent),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _customers.isEmpty) {
      return const Center(
          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent));
    }
    if (_error != null && _customers.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 38, color: AppTheme.subtle),
              const SizedBox(height: 10),
              Text(_error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    final items = _sortedCustomers;
    if (items.isEmpty) {
      return const Center(
          child: Text('Chưa có khách hàng', style: TextStyle(color: AppTheme.muted)));
    }

    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          final item = items[index];
          final spent = _spend[item.id]?.amountCents ?? 0;
          return Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.border),
            ),
            child: ListTile(
              onTap: () => _openDetail(item),
              leading: CircleAvatar(
                backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
                child: Text(
                  item.name.isEmpty ? '?' : item.name.characters.first.toUpperCase(),
                  style: const TextStyle(
                      color: AppTheme.accent, fontWeight: FontWeight.w800),
                ),
              ),
              title: Text(item.name,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
              subtitle: Text(
                item.phone.isNotEmpty
                    ? '${item.phone}${item.createdAt.isNotEmpty ? ' · ${_formatCreated(item.createdAt)}' : ''}'
                    : (item.createdAt.isNotEmpty ? _formatCreated(item.createdAt) : '—'),
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatDecimalMoney(centsToDecimalMoney(spent)),
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent),
                  ),
                  const Text('đã mua',
                      style: TextStyle(fontSize: 10, color: AppTheme.subtle)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _formatCreated(String raw) {
    final parsed = DateTime.tryParse(raw);
    return parsed == null ? raw : 'Từ ${_dateFmt.format(parsed.toLocal())}';
  }
}
