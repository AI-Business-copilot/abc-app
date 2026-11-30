import 'dart:async';

import 'package:flutter/material.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import '../models/supplier_model.dart';
import '../services/supplier_service.dart';

class SuppliersScreen extends StatefulWidget {
  const SuppliersScreen({super.key});

  @override
  State<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends State<SuppliersScreen> {
  final _service = SupplierService();
  final _searchController = TextEditingController();
  Timer? _debounce;

  SupplierPage _page = const SupplierPage(
    items: [],
    page: 1,
    pageSize: 20,
    total: 0,
    totalPages: 1,
  );
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  String? _keyword;
  bool? _isActive;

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

  Future<void> _load({bool append = false}) async {
    if (!_canRead) return;
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    final nextPage = append ? _page.page + 1 : 1;
    try {
      final result = await _service.getSuppliers(
        search: _keyword,
        isActive: _isActive,
        page: nextPage,
      );
      if (!mounted) return;
      setState(() {
        _page = append
            ? SupplierPage(
                items: [..._page.items, ...result.items],
                page: result.page,
                pageSize: result.pageSize,
                total: result.total,
                totalPages: result.totalPages,
              )
            : result;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _service.messageOf(e));
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  void _onSearch(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      setState(() => _keyword = value.trim());
      _load();
    });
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
    bool active = item?.isActive ?? true;
    bool saving = false;
    String? dialogError;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: Text(item == null ? 'Thêm nhà cung cấp' : 'Sửa nhà cung cấp'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: name, decoration: const InputDecoration(labelText: 'Tên NCC *', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: code, decoration: const InputDecoration(labelText: 'Mã NCC', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Điện thoại', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: contact, decoration: const InputDecoration(labelText: 'Người liên hệ', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: address, decoration: const InputDecoration(labelText: 'Địa chỉ', isDense: true)),
                const SizedBox(height: 10),
                TextField(controller: taxCode, decoration: const InputDecoration(labelText: 'Mã số thuế', isDense: true)),
                const SizedBox(height: 8),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  value: active,
                  title: const Text('Đang hợp tác', style: TextStyle(fontSize: 13)),
                  onChanged: (v) => setDialogState(() => active = v),
                ),
                if (dialogError != null)
                  Text(dialogError!, style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Hủy')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        setDialogState(() => dialogError = 'Nhập tên NCC.');
                        return;
                      }
                      setDialogState(() => saving = true);
                      final data = <String, dynamic>{
                        'name': name.text.trim(),
                        'supplierCode': code.text.trim(),
                        'phone': phone.text.trim(),
                        'contactPerson': contact.text.trim(),
                        'email': email.text.trim(),
                        'address': address.text.trim(),
                        'taxCode': taxCode.text.trim(),
                        'isActive': active,
                      };
                      try {
                        if (item == null) {
                          await _service.createSupplier(data);
                        } else {
                          await _service.updateSupplier(item.id, data);
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop(true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            saving = false;
                            dialogError = _service.messageOf(e);
                          });
                        }
                      }
                    },
              child: Text(saving ? 'Đang lưu…' : 'Lưu'),
            ),
          ],
        ),
      ),
    );

    if (ok == true && mounted) {
      _message(item == null ? 'Đã thêm nhà cung cấp.' : 'Đã cập nhật nhà cung cấp.');
      _load();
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
          IconButton(icon: const Icon(Icons.refresh_rounded), onPressed: _loading ? null : _load),
        ],
      ),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              onPressed: () => _openForm(),
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_business_outlined),
              label: const Text('Thêm NCC'),
            )
          : null,
      body: Column(
        children: [
          _buildSearch(),
          _buildFilter(),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return Container(
      color: AppTheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearch,
        decoration: InputDecoration(
          hintText: 'Tìm tên, mã, SĐT, email NCC',
          prefixIcon: const Icon(Icons.search_rounded, size: 19),
          suffixIcon: _searchController.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, size: 17),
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

  Widget _buildFilter() {
    Widget chip(String label, bool? value) {
      final active = _isActive == value;
      return ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 11.5, color: active ? Colors.white : AppTheme.muted)),
        selected: active,
        onSelected: (_) {
          setState(() => _isActive = value);
          _load();
        },
        selectedColor: AppTheme.accent,
        backgroundColor: AppTheme.surface,
        side: BorderSide(color: active ? AppTheme.accent : AppTheme.border),
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
      );
    }

    return Container(
      color: AppTheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Row(
        children: [
          chip('Tất cả', null),
          const SizedBox(width: 8),
          chip('Đang hợp tác', true),
          const SizedBox(width: 8),
          chip('Ngừng hợp tác', false),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading && _page.items.isEmpty) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent));
    }
    if (_error != null && _page.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 38, color: AppTheme.subtle),
              const SizedBox(height: 10),
              Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppTheme.muted)),
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _load, child: const Text('Thử lại')),
            ],
          ),
        ),
      );
    }
    if (_page.items.isEmpty) {
      return const Center(child: Text('Chưa có nhà cung cấp', style: TextStyle(color: AppTheme.muted)));
    }

    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 90),
        itemCount: _page.items.length + (_page.hasMore ? 1 : 0),
        separatorBuilder: (_, _) => const SizedBox(height: 8),
        itemBuilder: (_, index) {
          if (index >= _page.items.length) {
            if (!_loadingMore) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && !_loadingMore) _load(append: true);
              });
            }
            return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent)),
            );
          }
          final item = _page.items[index];
          final statusColor = item.isActive ? const Color(0xFF047857) : AppTheme.subtle;
          return Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => _openForm(item: item),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.code.isEmpty ? item.name : '${item.code} · ${item.name}',
                            style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: statusColor.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            item.isActive ? 'Đang hợp tác' : 'Ngừng',
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: statusColor),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (item.phone.isNotEmpty || item.contactPerson.isNotEmpty)
                      Text(
                        [if (item.contactPerson.isNotEmpty) item.contactPerson, if (item.phone.isNotEmpty) item.phone].join(' · '),
                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Công nợ: ${formatDecimalMoney(item.debtAmount)}',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.subtle),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
