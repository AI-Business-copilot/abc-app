import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import '../models/cash_voucher.dart';
import '../services/cashbook_api_service.dart';
import '../services/cashbook_preferences.dart';

Future<CashVoucherDraft?> showCashVoucherDialog(
  BuildContext context, {
  required String direction,
  String fundType = 'CASH',
}) {
  return showDialog<CashVoucherDraft>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CashVoucherForm(direction: direction, fundType: fundType),
  );
}

T? _firstOrNull<T>(Iterable<T> items) => items.isEmpty ? null : items.first;

class _CashVoucherForm extends StatefulWidget {
  final String direction;
  final String fundType;
  const _CashVoucherForm({required this.direction, required this.fundType});

  @override
  State<_CashVoucherForm> createState() => _CashVoucherFormState();
}

class _CashVoucherFormState extends State<_CashVoucherForm> {
  final _prefs = CashbookPreferences();
  final _api = CashbookApiService();
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController();
  final _noteController = TextEditingController();

  List<CashCategoryOption> _categories = const [];
  List<CashRecipientOption> _recipients = const [];
  CashCategoryOption? _category;
  CashRecipientOption? _recipient;
  bool _loading = true;
  bool _usingServer = false;
  String? _error;

  bool get _isIn => widget.direction == 'IN';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    List<CashCategoryOption> categories;
    List<CashRecipientOption> recipients;
    try {
      final meta = await _api.loadMeta();
      categories = meta.categories(widget.direction);
      recipients = meta.recipients;
      _usingServer = true;
    } catch (_) {
      categories = await _prefs.categories(widget.direction);
      recipients = await _prefs.recipients();
      _usingServer = false;
    }
    if (categories.isEmpty) {
      categories = _isIn
          ? CashbookPreferences.defaultInCategories
          : CashbookPreferences.defaultOutCategories;
    }
    if (!mounted) return;
    setState(() {
      _categories = categories;
      _recipients = recipients;
      _category = _firstOrNull(categories.where((e) => e.code == _category?.code)) ??
          _firstOrNull(categories);
      _recipient = _firstOrNull(recipients.where((e) => e.name == _recipient?.name));
      _loading = false;
    });
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _addCategory() async {
    final created = await showDialog<CashCategoryOption>(
      context: context,
      builder: (_) => _AddCategoryDialog(direction: widget.direction),
    );
    if (created == null || !mounted) return;
    try {
      final saved = _usingServer
          ? await _api.addCategory(widget.direction, created.name, created.description)
          : created;
      await _prefs.addCategory(widget.direction, saved);
      await _load();
      if (!mounted) return;
      setState(() => _category =
          _firstOrNull(_categories.where((e) => e.code == saved.code)) ?? saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _api.messageOf(e));
    }
  }

  Future<void> _addRecipient() async {
    final created = await showDialog<CashRecipientOption>(
      context: context,
      builder: (_) => const _AddRecipientDialog(),
    );
    if (created == null || !mounted) return;
    try {
      final saved = _usingServer
          ? await _api.addRecipient(created.name, created.phone)
          : created;
      await _prefs.addRecipient(saved);
      await _load();
      if (!mounted) return;
      setState(() => _recipient =
          _firstOrNull(_recipients.where((e) => e.name == saved.name)) ?? saved);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = _api.messageOf(e));
    }
  }

  void _submit() {
    if (_category == null) return;
    if (!_formKey.currentState!.validate()) return;
    final cents = decimalMoneyToCents(_amountController.text.trim());
    if (cents <= 0) {
      setState(() => _error = 'Số tiền phải lớn hơn 0.');
      return;
    }
    Navigator.of(context).pop(CashVoucherDraft(
      direction: widget.direction,
      fundType: widget.fundType,
      categoryCode: _category!.code,
      categoryName: _category!.name,
      categoryDescription: _category!.description,
      counterparty: _recipient?.name ?? '',
      phone: _recipient?.phone ?? '',
      amount: centsToDecimalMoney(cents),
      note: _noteController.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        '${_isIn ? 'Tạo phiếu thu' : 'Tạo phiếu chi'}${widget.fundType == 'BANK' ? ' · ngân hàng' : ''}',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: _loading
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            : Form(
                key: _formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: _amountController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Số tiền',
                          prefixText: '₫ ',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        validator: (value) =>
                            decimalMoneyToCents(value) > 0 ? null : 'Nhập số tiền hợp lệ.',
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<CashCategoryOption>(
                              initialValue: _category,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: _isIn ? 'Loại thu' : 'Loại chi',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                for (final category in _categories)
                                  DropdownMenuItem(
                                    value: category,
                                    child: Text(category.name, overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: (value) => setState(() => _category = value),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Thêm loại mới',
                            icon: const Icon(Icons.add_circle_outline, size: 20, color: AppTheme.accent),
                            onPressed: _addCategory,
                          ),
                        ],
                      ),
                      if (_category != null && _category!.description.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          _category!.description,
                          style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<CashRecipientOption>(
                              initialValue: _recipient,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: _isIn ? 'Người nộp' : 'Người nhận',
                                border: const OutlineInputBorder(),
                                isDense: true,
                              ),
                              items: [
                                const DropdownMenuItem<CashRecipientOption>(
                                  value: null,
                                  child: Text('Không chọn'),
                                ),
                                for (final recipient in _recipients)
                                  DropdownMenuItem(
                                    value: recipient,
                                    child: Text(recipient.display, overflow: TextOverflow.ellipsis),
                                  ),
                              ],
                              onChanged: (value) => setState(() => _recipient = value),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Thêm người mới',
                            icon: const Icon(Icons.person_add_alt_1_outlined,
                                size: 20, color: AppTheme.accent),
                            onPressed: _addRecipient,
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _noteController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Ghi chú',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _usingServer
                            ? 'Loại và người nhận tùy biến được lưu chung cho toàn cửa hàng.'
                            : 'Máy chủ chưa sẵn sàng; loại và người nhận tạm lưu trên thiết bị.',
                        style: const TextStyle(fontSize: 10.5, color: AppTheme.subtle),
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        Text(_error!, style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
                      ],
                    ],
                  ),
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
          child: const Text('Lưu phiếu'),
        ),
      ],
    );
  }
}

class _AddCategoryDialog extends StatefulWidget {
  final String direction;
  const _AddCategoryDialog({required this.direction});

  @override
  State<_AddCategoryDialog> createState() => _AddCategoryDialogState();
}

class _AddCategoryDialogState extends State<_AddCategoryDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _description = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final direction = widget.direction;
    return AlertDialog(
      title: const Text('Thêm loại mới'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tên loại', border: OutlineInputBorder(), isDense: true),
              validator: (v) => v != null && v.trim().isNotEmpty ? null : 'Nhập tên loại.',
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _description,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Mô tả', border: OutlineInputBorder(), isDense: true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            final name = _name.text.trim();
            Navigator.pop(
              context,
              CashCategoryOption(
                code: 'CUSTOM-${DateTime.now().microsecondsSinceEpoch}',
                name: name,
                description: _description.text.trim(),
                backendCategory: direction == 'IN' ? 'OTHER_IN' : 'CASH_EXPENSE',
              ),
            );
          },
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
          child: const Text('Thêm'),
        ),
      ],
    );
  }
}

class _AddRecipientDialog extends StatefulWidget {
  const _AddRecipientDialog();

  @override
  State<_AddRecipientDialog> createState() => _AddRecipientDialogState();
}

class _AddRecipientDialogState extends State<_AddRecipientDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Thêm người nhận'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Tên', border: OutlineInputBorder(), isDense: true),
              validator: (v) => v != null && v.trim().isNotEmpty ? null : 'Nhập tên.',
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Số điện thoại', border: OutlineInputBorder(), isDense: true),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              CashRecipientOption(name: _name.text.trim(), phone: _phone.text.trim()),
            );
          },
          style: ElevatedButton.styleFrom(backgroundColor: AppTheme.accent),
          child: const Text('Thêm'),
        ),
      ],
    );
  }
}
