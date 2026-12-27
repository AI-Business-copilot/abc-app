import 'package:flutter/material.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/models/audit_scope_models.dart';
import 'package:abc_app/features/audits/screens/audit_detail_screen.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';
import 'package:abc_app/features/audits/services/categories_service.dart';
import 'package:abc_app/features/audits/services/shelves_service.dart';
import 'package:abc_app/features/audits/widgets/audit_manual_scope_picker.dart';

/// F07 — the owner creates a stock audit. The scope decides which rows the audit gets.
class AuditCreateScreen extends StatefulWidget {
  const AuditCreateScreen({super.key});

  @override
  State<AuditCreateScreen> createState() => _AuditCreateScreenState();
}

class _AuditCreateScreenState extends State<AuditCreateScreen> {
  final _service = AuditsService();
  final _shelvesService = ShelvesService();
  final _categoriesService = CategoriesService();

  final _noteController = TextEditingController();
  bool _isSaving = false;
  String? _error;

  AuditScopeType _scopeType = AuditScopeType.fullStore;
  String? _categoryId;
  String? _shelfCellId;
  List<({String id, String name})> _categories = [];
  List<({ShelfCell cell, Shelf shelf})> _positions = [];
  bool _isLoadingScope = false;
  bool _manualBusy = false;
  AuditManualSelection _manualSelection = (productIds: const [], variantIds: const [], lotItemIds: const []);

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  /// The pickers are only needed for their scope, so they load when that scope is chosen.
  Future<void> _changeScope(AuditScopeType value) async {
    setState(() {
      _scopeType = value;
      _error = null;
      _categoryId = null;
      _shelfCellId = null;
      _categories = [];
      _positions = [];
    });
    if (value == AuditScopeType.category) {
      await _loadCategories();
    } else if (value == AuditScopeType.shelf) {
      await _loadPositions();
    }
  }

  Future<void> _loadCategories() async {
    setState(() => _isLoadingScope = true);
    try {
      final rows = await _categoriesService.flatten();
      if (!mounted) return;
      setState(() => _categories = rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoadingScope = false);
    }
  }

  Future<void> _loadPositions() async {
    setState(() => _isLoadingScope = true);
    try {
      final rows = await _shelvesService.listStockedPositions();
      if (!mounted) return;
      setState(() => _positions = rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoadingScope = false);
    }
  }

  Future<void> _create() async {
    if (_scopeType == AuditScopeType.category && (_categoryId == null || _categoryId!.isEmpty)) {
      setState(() => _error = 'Hãy chọn danh mục cần kiểm kê.');
      return;
    }
    if (_scopeType == AuditScopeType.manual && _manualSelection.productIds.isEmpty && _manualSelection.variantIds.isEmpty && _manualSelection.lotItemIds.isEmpty) {
      setState(() => _error = 'Hãy chọn ít nhất một mặt hàng cần kiểm kê.');
      return;
    }
    if (_scopeType == AuditScopeType.manual && _manualBusy) {
      setState(() => _error = 'Đang tải SKU và lô, vui lòng chờ.');
      return;
    }
    if (_scopeType == AuditScopeType.shelf && (_shelfCellId == null || _shelfCellId!.isEmpty)) {
      setState(() => _error = 'Hãy chọn ô kệ cần kiểm kê.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final audit = await _service.createAudit(
        note: _noteController.text,
        scopeType: _scopeType,
        categoryId: _categoryId,
        shelfCellId: _shelfCellId,
        productIds: _manualSelection.productIds,
        variantIds: _manualSelection.variantIds,
        lotItemIds: _manualSelection.lotItemIds,
      );
      if (!mounted) return;
      // The owner lands on the audit itself, not back on the list: the rows are already there,
      // and the counters are assigned from the button on the detail page. The snackbar is shown
      // on the new route, because this one is replaced.
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => AuditDetailScreen(auditId: audit.id),
        ),
      );
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã tạo đợt kiểm kê ${audit.auditCode}')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Tạo đợt kiểm kê'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_error != null) MessageBanner(message: _error!, isError: true),
              const Text(
                'Phạm vi kiểm kê',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<AuditScopeType>(
                initialValue: _scopeType,
                isExpanded: true,
                decoration: const InputDecoration(),
                items: AuditScopeType.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(
                          value.label,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) _changeScope(value);
                },
              ),
              const SizedBox(height: 6),
              Text(
                _scopeType.hint,
                style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
              if (_scopeType == AuditScopeType.category) ...[
                const SizedBox(height: 16),
                const Text(
                  'Danh mục',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
                ),
                const SizedBox(height: 6),
                if (_isLoadingScope)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (_categories.isEmpty)
                  const Text(
                    'Cửa hàng chưa có danh mục nào.',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: _categoryId,
                    isExpanded: true,
                    decoration: const InputDecoration(),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('-- Chọn danh mục --', style: TextStyle(fontSize: 14)),
                      ),
                      ..._categories
                          .map(
                            (row) => DropdownMenuItem(
                              value: row.id,
                              child: Text(
                                row.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                          ),
                    ],
                    onChanged: (value) => setState(() => _categoryId = value),
                  ),
              ],
              if (_scopeType == AuditScopeType.manual) ...[
                const SizedBox(height: 16),
                AuditManualScopePicker(onChanged: (value) => setState(() => _manualSelection = value), onBusyChanged: (busy) => setState(() => _manualBusy = busy), disabled: _isSaving),
              ],
              if (_scopeType == AuditScopeType.shelf) ...[
                const SizedBox(height: 16),
                const Text(
                  'Ô kệ',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
                ),
                const SizedBox(height: 6),
                if (_isLoadingScope)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                else if (_positions.isEmpty)
                  const Text(
                    'Chưa có ô kệ nào đang chứa lô hàng. Ô kệ được tạo tự động khi bạn gán hàng vào kệ.',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted),
                  )
                else
                  DropdownButtonFormField<String>(
                    initialValue: _shelfCellId,
                    isExpanded: true,
                    decoration: const InputDecoration(),
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('-- Chọn ô kệ --', style: TextStyle(fontSize: 14)),
                      ),
                      ..._positions
                          .map(
                            (row) => DropdownMenuItem(
                              value: row.cell.id,
                              child: Text(
                                'Kệ ${row.shelf.code} - Tầng ${row.cell.level} - Ô ${row.cell.slot} (${row.cell.itemCount} lô)',
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                          ),
                    ],
                    onChanged: (value) => setState(() => _shelfCellId = value),
                  ),
              ],
              const SizedBox(height: 20),
              const Text(
                'Ghi chú (không bắt buộc)',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _noteController,
                maxLines: 3,
                maxLength: 1000,
                style: const TextStyle(fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'Ví dụ: kiểm kê kho trước giờ đóng cửa',
                ),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _isSaving || _manualBusy ? null : _create,
                child: _isSaving
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Tạo đợt kiểm kê'),
              ),
              const SizedBox(height: 10),
              const Text(
                'Sau khi tạo, dòng kiểm kê được sinh tự động theo phạm vi. Chủ cửa hàng gán 2 người kiểm kê cho từng dòng ở trang chi tiết.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
