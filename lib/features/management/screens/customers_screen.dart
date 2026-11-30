import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import '../models/customer_model.dart';
import '../services/customer_service.dart';

class CustomersScreen extends StatefulWidget {
  const CustomersScreen({super.key});

  @override
  State<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends State<CustomersScreen> {
  final _service = CustomerService();
  final _searchController = TextEditingController();
  Timer? _debounce;

  CustomerPage _page = const CustomerPage(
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
      final result = await _service.getCustomers(
        search: _keyword,
        page: nextPage,
      );
      if (!mounted) return;
      setState(() {
        _page = append
            ? CustomerPage(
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

  Future<void> _createCustomer() async {
    if (!_canWrite) {
      _message('Bạn cần quyền orders.create để thêm khách hàng.');
      return;
    }
    final name = TextEditingController();
    final phone = TextEditingController();
    bool saving = false;
    String? dialogError;

    final created = await showDialog<CustomerItem>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Thêm khách hàng'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Tên khách hàng *',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại *',
                  isDense: true,
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 10),
                Text(dialogError!,
                    style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (name.text.trim().isEmpty) {
                        setDialogState(() => dialogError = 'Nhập tên khách hàng.');
                        return;
                      }
                      if (phone.text.trim().isEmpty) {
                        setDialogState(() => dialogError = 'Nhập số điện thoại.');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final item = await _service.createCustomer(
                          name: name.text,
                          phone: phone.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(item);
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

    if (created != null && mounted) {
      _message('Đã thêm khách hàng ${created.name}.');
      _load();
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  String _fmtDate(String raw) {
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '—';
    return DateFormat('dd/MM/yyyy').format(dt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    if (!_canRead) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(
          message: 'Bạn cần quyền orders.read để xem khách hàng.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Khách hàng'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loading ? null : _load,
          ),
        ],
      ),
      floatingActionButton: _canWrite
          ? FloatingActionButton.extended(
              onPressed: _createCustomer,
              backgroundColor: AppTheme.accent,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Thêm khách'),
            )
          : null,
      body: Column(
        children: [
          _buildSearch(),
          Expanded(child: _buildList()),
        ],
      ),
    );
  }

  Widget _buildSearch() {
    return Container(
      color: AppTheme.surface,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: TextField(
        controller: _searchController,
        onChanged: _onSearch,
        decoration: InputDecoration(
          hintText: 'Tìm tên hoặc số điện thoại',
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

  Widget _buildList() {
    if (_loading && _page.items.isEmpty) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
      );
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
    if (_page.items.isEmpty) {
      return const Center(
        child: Text('Chưa có khách hàng', style: TextStyle(color: AppTheme.muted)),
      );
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
              child: Center(
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: AppTheme.accent),
              ),
            );
          }
          final item = _page.items[index];
          return Card(
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: const BorderSide(color: AppTheme.border),
            ),
            child: ListTile(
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
                '${item.phone}${item.createdAt.isNotEmpty ? ' · ${_fmtDate(item.createdAt)}' : ''}',
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            ),
          );
        },
      ),
    );
  }
}
