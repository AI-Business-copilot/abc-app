import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import '../models/supplier_insights.dart';
import '../models/supplier_model.dart';
import '../services/supplier_insights_service.dart';
import '../services/supplier_service.dart';
import '../widgets/management_stat_card.dart';
import '../widgets/time_range_filter.dart';
import 'supplier_detail_screen.dart';

/// Danh sách nhà cung cấp: tìm kiếm, thêm/sửa, sắp xếp và tổng đã mua.
/// Tổng tiền được gộp từ phiếu nhập trong kỳ đang chọn.
class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final _service = SupplierService();
  final _insights = SupplierInsightsService();
  final _searchController = TextEditingController();
  Timer? _debounce;

  List<SupplierItem> _suppliers = const [];
  Map<String, SupplierSpend> _spend = const {};
  InvoiceDateRange _range = InvoiceDateRange.all;
  InvoiceTimeRange _rangeType = InvoiceTimeRange.all;
  SupplierSort _sort = SupplierSort.nameAsc;
  String? _keyword;
  bool? _isActive;
  bool _loading = true;
  String? _error;
  bool _truncated = false;

  bool get _canRead =>
      AuthService.hasPermission('inventory.read') &&
      AuthService.hasPermission('finance.read');
  bool get _canWrite => AuthService.hasPermission('inventory.receive');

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
      final suppliers = <SupplierItem>[];
      for (var page = 1; page <= 10; page++) {
        final result = await _service.getSuppliers(
          search: _keyword,
          isActive: _isActive,
          page: page,
          pageSize: 100,
        );
        suppliers.addAll(result.items);
        if (page >= result.totalPages) break;
      }
      final receipts = await _insights.loadReceipts(range: _range);
      if (!mounted) return;
      setState(() {
        _suppliers = suppliers;
        _spend = aggregateSupplierSpend(receipts);
        _truncated = suppliers.length >= 1000 || receipts.length >= 1000;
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

  List<SupplierItem> get _sortedSuppliers {
    final items = [..._suppliers];
    int spent(String id) => _spend[id]?.amountCents ?? 0;
    switch (_sort) {
      case SupplierSort.nameAsc:
        items.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      case SupplierSort.nameDesc:
        items.sort(
          (a, b) => b.name.toLowerCase().compareTo(a.name.toLowerCase()),
        );
      case SupplierSort.codeAsc:
        items.sort(
          (a, b) => a.code.toLowerCase().compareTo(b.code.toLowerCase()),
        );
      case SupplierSort.purchasedDesc:
        items.sort((a, b) => spent(b.id).compareTo(spent(a.id)));
      case SupplierSort.purchasedAsc:
        items.sort((a, b) => spent(a.id).compareTo(spent(b.id)));
    }
    return items;
  }

  int get _totalPurchasedCents =>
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
    final picked = await showManagementOptionSheet<SupplierSort>(
      context: context,
      title: 'Sắp xếp nhà cung cấp',
      options: SupplierSort.values,
      label: (option) => option.label,
      selected: _sort,
    );
    if (picked == null || !mounted) return;
    setState(() => _sort = picked);
  }

  Future<void> _openForm({SupplierItem? item}) async {
    if (!_canWrite) {
      _message('Bạn cần quyền inventory.receive để quản lý NCC.');
      return;
    }
    final name = TextEditingController(text: item?.name ?? '');
    final code = TextEditingController(text: item?.code ?? '');
    final phone = TextEditingController(text: item?.phone ?? '');
    final contact = TextEditingController(text: item?.contactPerson ?? '');
    final email = TextEditingController(text: item?.email ?? '');
    final address = TextEditingController(text: item?.address ?? '');
    final taxCode = TextEditingController(text: item?.taxCode ?? '');
    final note = TextEditingController(text: item?.note ?? '');
    final terms = TextEditingController(text: item?.paymentTerms ?? '');
    final dueDays = TextEditingController(
      text: item?.paymentDueDays?.toString() ?? '',
    );
    final formKey = GlobalKey<FormState>();
    var active = item?.isActive ?? true;
    var saving = false;
    String? dialogError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: Text(item == null ? 'Thêm nhà cung cấp' : 'Sửa nhà cung cấp'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Tên NCC *',
                      isDense: true,
                    ),
                    validator: (v) => v != null && v.trim().isNotEmpty
                        ? null
                        : 'Nhập tên NCC.',
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: code,
                    decoration: const InputDecoration(
                      labelText: 'Mã NCC',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Điện thoại',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: contact,
                    decoration: const InputDecoration(
                      labelText: 'Người liên hệ',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: address,
                    decoration: const InputDecoration(
                      labelText: 'Địa chỉ',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: taxCode,
                    decoration: const InputDecoration(
                      labelText: 'Mã số thuế',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: note,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Ghi chú',
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (AuthService.isOwner) ...[
                    TextFormField(
                      controller: terms,
                      maxLength: 1000,
                      decoration: const InputDecoration(
                        labelText: 'Thỏa thuận thanh toán mặc định',
                      ),
                    ),
                    TextFormField(
                      controller: dueDays,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Số ngày đến hạn thanh toán',
                      ),
                      validator: (v) {
                        if (v == null || v.trim().isEmpty) return null;
                        final n = int.tryParse(v.trim());
                        return n == null || n < 0 || n > 3650
                            ? 'Nhập số ngày từ 0 đến 3650.'
                            : null;
                      },
                    ),
                  ],
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: active,
                    title: const Text(
                      'Đang hợp tác',
                      style: TextStyle(fontSize: 13),
                    ),
                    onChanged: (v) => setDialogState(() => active = v),
                  ),
                  if (dialogError != null)
                    Text(
                      dialogError!,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.danger,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(ctx).pop(false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        saving = true;
                        dialogError = null;
                      });
                      final data = <String, dynamic>{
                        'name': name.text.trim(),
                        'supplierCode': code.text.trim(),
                        'phone': phone.text.trim(),
                        'contactPerson': contact.text.trim(),
                        'email': email.text.trim(),
                        'address': address.text.trim(),
                        'taxCode': taxCode.text.trim(),
                        'note': note.text.trim(),
                        'isActive': active,
                        if (AuthService.isOwner) ...{
                          'paymentTerms': terms.text.trim().isEmpty
                              ? null
                              : terms.text.trim(),
                          'paymentDueDays': dueDays.text.trim().isEmpty
                              ? null
                              : int.parse(dueDays.text.trim()),
                        },
                      };
                      try {
                        if (item == null) {
                          await _service.createSupplier(data);
                        } else {
                          await _service.updateSupplier(item.id, data);
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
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
                  : const Text('Lưu'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      _message(
        item == null ? 'Đã thêm nhà cung cấp.' : 'Đã cập nhật nhà cung cấp.',
      );
      await _load();
    }
  }

  void _message(String text) {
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
          message: 'Bạn cần quyền inventory.read + finance.read để xem NCC.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Nhà cung cấp'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(),
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_business_outlined),
              label: const Text('Thêm nhà cung cấp'),
            )
          : null,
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
          hintText: 'Tìm tên, mã hoặc số điện thoại',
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
      child: ManagementStatRow(
        cards: [
          ManagementStatCard(
            label: 'Số NCC',
            value: '${_suppliers.length}',
            icon: Icons.business_outlined,
            note: _truncated ? 'Đã giới hạn 1000 bản ghi' : null,
          ),
          ManagementStatCard(
            label: 'Tổng đã mua',
            value: formatDecimalMoney(
              centsToDecimalMoney(_totalPurchasedCents),
            ),
            note: 'Theo kỳ: ${_range.label}',
            icon: Icons.shopping_cart_outlined,
          ),
        ],
      ),
    );
  }

  Widget _buildSortBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: [
          const Text(
            'Sắp xếp: ',
            style: TextStyle(fontSize: 12, color: AppTheme.muted),
          ),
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
                  Text(
                    _sort.label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.accent,
                    ),
                  ),
                  const Icon(
                    Icons.expand_more_rounded,
                    size: 15,
                    color: AppTheme.accent,
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          InkWell(
            onTap: () {
              setState(() {
                _isActive = _isActive == null
                    ? true
                    : (_isActive! ? false : null);
              });
              _load();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: _isActive == null ? AppTheme.surface : AppTheme.accentBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: _isActive == null ? AppTheme.border : AppTheme.accent,
                ),
              ),
              child: Text(
                _isActive == null
                    ? 'Tất cả'
                    : (_isActive! ? 'Đang hợp tác' : 'Ngừng'),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: _isActive == null ? AppTheme.muted : AppTheme.accent,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _suppliers.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: AppTheme.accent,
        ),
      );
    }
    if (_error != null && _suppliers.isEmpty) {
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
                style: const TextStyle(color: AppTheme.muted),
              ),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    final items = _sortedSuppliers;
    if (items.isEmpty) {
      return const Center(
        child: Text(
          'Chưa có nhà cung cấp',
          style: TextStyle(color: AppTheme.muted),
        ),
      );
    }

    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 92),
        itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          final item = items[index];
          final purchased = _spend[item.id]?.amountCents ?? 0;
          return Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.border),
            ),
            child: ListTile(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SupplierDetailScreen(
                    supplier: item,
                    range: _range,
                    rangeType: _rangeType,
                    spend:
                        _spend[item.id] ?? SupplierSpend(supplierId: item.id),
                  ),
                ),
              ),
              onLongPress: _canWrite ? () => _openForm(item: item) : null,
              leading: CircleAvatar(
                backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
                child: Text(
                  item.name.isEmpty
                      ? '?'
                      : item.name.characters.first.toUpperCase(),
                  style: const TextStyle(
                    color: AppTheme.accent,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              title: Text(
                item.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13.5,
                ),
              ),
              subtitle: Text(
                [
                  if (item.code.isNotEmpty) item.code,
                  if (item.phone.isNotEmpty) item.phone,
                  if (!item.isActive) 'Ngừng hợp tác',
                ].join(' · '),
                style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatDecimalMoney(centsToDecimalMoney(purchased)),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.accent,
                    ),
                  ),
                  const Text(
                    'đã mua',
                    style: TextStyle(fontSize: 10, color: AppTheme.subtle),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
