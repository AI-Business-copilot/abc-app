import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/products/services/products_service.dart';
import '../models/purchase_models.dart'
    show
        PurchaseOrder,
        PurchaseOrderItem,
        Supplier,
        formatPurchaseDate,
        purchaseStatusLabel;
import '../models/purchase_receipt_models.dart' show generateReceiptCode;
import '../services/purchases_service.dart';
import 'create_purchase_order_screen.dart';

class _ReceiveLine {
  final PurchaseOrderItem item;
  final TextEditingController qty;
  final TextEditingController cost;
  final TextEditingController lot;
  final TextEditingController manufacturing;
  final TextEditingController expiration;

  _ReceiveLine(this.item)
      : qty = TextEditingController(text: '${item.remainingQty}'),
        cost = TextEditingController(text: item.unitPrice),
        lot = TextEditingController(),
        manufacturing = TextEditingController(),
        expiration = TextEditingController();

  void dispose() {
    qty.dispose();
    cost.dispose();
    lot.dispose();
    manufacturing.dispose();
    expiration.dispose();
  }

  int get receivedQty => int.tryParse(qty.text.trim()) ?? 0;
  int get cents => decimalMoneyToCents(cost.text.trim());
}

/// Tạo phiếu nhập hàng từ đơn đặt hàng NCC hiện có.
/// Backend receiptInput không có giảm giá/VAT/ghi chú nên form cũng không có.
class CreatePurchaseReceiptScreen extends StatefulWidget {
  const CreatePurchaseReceiptScreen({super.key});

  @override
  State<CreatePurchaseReceiptScreen> createState() =>
      _CreatePurchaseReceiptScreenState();
}

class _CreatePurchaseReceiptScreenState extends State<CreatePurchaseReceiptScreen> {
  final _service = PurchasesService();
  final _productsService = ProductsService();
  final _codeController = TextEditingController(text: generateReceiptCode());
  final _paidController = TextEditingController(text: '0.00');

  List<PurchaseOrder> _orders = const [];
  PurchaseOrder? _selectedOrder;
  final List<_ReceiveLine> _lines = [];
  bool _loading = true;
  bool _submitting = false;
  String? _error;

  bool get _canWrite => AuthService.hasPermission('inventory.receive');

  int get _totalCents => _lines.fold<int>(
        0,
        (sum, line) => sum + line.cents * line.receivedQty,
      );

  int get _paidCents => decimalMoneyToCents(_paidController.text.trim());

  @override
  void initState() {
    super.initState();
    if (_canWrite) _loadOrders();
  }

  @override
  void dispose() {
    for (final line in _lines) {
      line.dispose();
    }
    _codeController.dispose();
    _paidController.dispose();
    super.dispose();
  }

  Future<void> _loadOrders() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final ordered = await _service.getOrders(status: 'ORDERED', pageSize: 100);
      final partial = await _service.getOrders(
          status: 'PARTIALLY_RECEIVED', pageSize: 100);
      if (!mounted) return;
      setState(() {
        _orders = [...ordered.items, ...partial.items];
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = _service.messageOf(e);
          _loading = false;
        });
      }
    }
  }

  Future<void> _selectOrder(PurchaseOrder? order) async {
    for (final line in _lines) {
      line.dispose();
    }
    setState(() {
      _selectedOrder = order;
      _lines.clear();
      _paidController.text = '0.00';
    });
    if (order == null) return;
    setState(() {
      _lines.addAll(
        order.items
            .where((item) => item.remainingQty > 0)
            .map((item) => _ReceiveLine(item)),
      );
      _paidController.text = centsToDecimalMoney(
        decimalMoneyToCents(order.totals.debtAmount),
      );
    });
  }

  Future<void> _submit() async {
    final order = _selectedOrder;
    if (order == null) {
      _showMessage('Chọn đơn đặt hàng cần nhập.');
      return;
    }
    if (_codeController.text.trim().isEmpty) {
      _showMessage('Nhập mã phiếu nhập.');
      return;
    }
    final selected = _lines.where((line) => line.receivedQty > 0).toList();
    if (selected.isEmpty) {
      _showMessage('Cần nhập số lượng lớn hơn 0.');
      return;
    }
    for (final line in selected) {
      if (line.receivedQty > line.item.remainingQty) {
        _showMessage(
            '${line.item.sku} chỉ còn ${line.item.remainingQty} chưa nhận.');
        return;
      }
      if (line.cents < 0) {
        _showMessage('Đơn giá ${line.item.sku} không được âm.');
        return;
      }
    }
    if (_paidCents < 0 || _paidCents > _totalCents) {
      _showMessage('Số tiền đã trả phải nằm trong tổng tiền phiếu.');
      return;
    }

    final day = DateFormat('yyyy-MM-dd');
    final items = <Map<String, dynamic>>[
      for (final line in selected)
        {
          'poItemId': line.item.id,
          'receivedQty': line.receivedQty,
          'actualCost': centsToDecimalMoney(line.cents),
          if (line.lot.text.trim().isNotEmpty) 'lotNumber': line.lot.text.trim(),
          if (line.manufacturing.text.trim().isNotEmpty)
            'manufacturingDate': day.format(
              DateTime.parse(line.manufacturing.text.trim()),
            ),
          if (line.expiration.text.trim().isNotEmpty)
            'expirationDate': day.format(
              DateTime.parse(line.expiration.text.trim()),
            ),
        },
    ];

    setState(() => _submitting = true);
    try {
      await _service.createReceipt(
        orderId: order.id,
        code: _codeController.text,
        paidAmount: centsToDecimalMoney(_paidCents),
        items: items,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) _showMessage(_service.messageOf(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<DateTime?> _pickDate(BuildContext context, DateTime? initial) async {
    final now = DateTime.now();
    return showDatePicker(
      context: context,
      initialDate: initial ?? now,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year + 2, 12, 31),
      helpText: 'Chọn ngày',
    );
  }

  Future<void> _pickDateFor(_ReceiveLine line, bool manufacturing) async {
    final initial = DateTime.tryParse(
      (manufacturing ? line.manufacturing : line.expiration).text.trim(),
    );
    final picked = await _pickDate(context, initial);
    if (picked == null) return;
    final formatted = DateFormat('yyyy-MM-dd').format(picked);
    setState(() {
      if (manufacturing) {
        line.manufacturing.text = formatted;
      } else {
        line.expiration.text = formatted;
      }
    });
  }

  Future<void> _addSupplier() async {
    final name = TextEditingController();
    final code = TextEditingController();
    final phone = TextEditingController();
    final contact = TextEditingController();
    bool saving = false;
    String? dialogError;

    final created = await showDialog<Supplier>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Thêm nhà cung cấp'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Tên NCC *', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: code,
                  decoration: const InputDecoration(
                      labelText: 'Mã NCC', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: phone,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                      labelText: 'Điện thoại', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: contact,
                  decoration: const InputDecoration(
                      labelText: 'Người liên hệ', isDense: true),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(dialogError!,
                      style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
                ],
              ],
            ),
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
                        setDialogState(() => dialogError = 'Nhập tên NCC.');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final supplier = await _service.createSupplier(
                          name: name.text,
                          code: code.text,
                          phone: phone.text,
                          contactPerson: contact.text,
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(supplier);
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
    if (created == null || !mounted) return;
    _showMessage('Đã tạo NCC ${created.name}. Tiếp tục lập PO cho NCC này.');
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreatePurchaseOrderScreen(
          initialSupplierId: created.id,
        ),
      ),
    );
  }

  Future<void> _addProduct() async {
    final supplierId = _selectedOrder?.supplierId;
    if (supplierId == null || supplierId.isEmpty) {
      _showMessage('Chọn đơn đặt hàng trước khi thêm sản phẩm.');
      return;
    }
    final name = TextEditingController();
    final sku = TextEditingController();
    final price = TextEditingController(text: '0.00');
    final unit = TextEditingController(text: 'cái');
    bool saving = false;
    String? dialogError;

    final variantId = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Text('Thêm sản phẩm mới'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  autofocus: true,
                  decoration: const InputDecoration(
                      labelText: 'Tên hàng hóa *', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: sku,
                  decoration:
                      const InputDecoration(labelText: 'Mã SKU', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: price,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Đơn giá nhập', isDense: true),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: unit,
                  decoration: const InputDecoration(
                      labelText: 'Đơn vị tính', isDense: true),
                ),
                if (dialogError != null) ...[
                  const SizedBox(height: 10),
                  Text(dialogError!,
                      style: const TextStyle(fontSize: 12, color: Colors.redAccent)),
                ],
              ],
            ),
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
                        setDialogState(() => dialogError = 'Nhập tên hàng hóa.');
                        return;
                      }
                      final cost = centsToDecimalMoney(
                        decimalMoneyToCents(price.text.trim()),
                      );
                      if (cost == '0.00') {
                        setDialogState(
                            () => dialogError = 'Đơn giá nhập phải lớn hơn 0.');
                        return;
                      }
                      setDialogState(() => saving = true);
                      try {
                        final template = await _productsService.createTemplate(
                          name: name.text,
                          unitOfMeasure: unit.text.trim().isEmpty
                              ? 'cái'
                              : unit.text.trim(),
                        );
                        final templateId = template['id']?.toString() ?? '';
                        if (templateId.isEmpty) {
                          throw const FormatException(
                              'Máy chủ không trả mã mẫu hàng hóa.');
                        }
                        final variants = await _productsService.generateVariants(
                          templateId,
                          basePrice: cost,
                          costPrice: cost,
                        );
                        if (variants.isEmpty) {
                          throw const FormatException(
                              'Không sinh được biến thể cho hàng hóa.');
                        }
                        final variantIdValue = variants.first['id']?.toString() ?? '';
                        final wantedSku = sku.text.trim().toUpperCase();
                        await _productsService.bulkUpdateVariants(
                          templateId,
                          [
                            {
                              'id': variantIdValue,
                              'basePrice': cost,
                              'costPrice': cost,
                              if (wantedSku.isNotEmpty) 'sku': wantedSku,
                            },
                          ],
                        );
                        await _service.saveSupplierProduct(
                          supplierId: supplierId,
                          variantId: variantIdValue,
                          supplyPrice: cost,
                          supplierProductName: name.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop(variantIdValue);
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
    if (variantId == null || !mounted) return;
    _showMessage('Đã tạo sản phẩm và thêm vào danh mục NCC.');
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreatePurchaseOrderScreen(
          initialSupplierId: supplierId,
          initialVariantId: variantId,
        ),
      ),
    );
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(text), behavior: SnackBarBehavior.floating),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_canWrite) {
      return const Scaffold(
        backgroundColor: AppTheme.background,
        body: PermissionDeniedView(
          message: 'Bạn cần quyền inventory.receive để nhập hàng.',
        ),
      );
    }

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Tạo phiếu nhập hàng'),
      ),
      body: _loading
          ? const Center(
              child:
                  CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
            )
          : _error != null && _orders.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.cloud_off_rounded,
                            size: 38, color: AppTheme.subtle),
                        const SizedBox(height: 10),
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                color: AppTheme.muted, fontSize: 13)),
                        const SizedBox(height: 12),
                        OutlinedButton(
                            onPressed: _loadOrders, child: const Text('Thử lại')),
                      ],
                    ),
                  ),
                )
              : _buildForm(),
    );
  }

  Widget _buildForm() {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            children: [
              _buildOrderCard(),
              const SizedBox(height: 12),
              _buildQuickAdd(),
              const SizedBox(height: 12),
              if (_selectedOrder != null) ...[
                _buildHeaderFields(),
                const SizedBox(height: 12),
                _buildLines(),
              ],
            ],
          ),
        ),
        if (_selectedOrder != null) _buildSubmitBar(),
      ],
    );
  }

  Widget _buildOrderCard() {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Đơn đặt hàng cần nhập',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            if (_orders.isEmpty)
              const Text('Chưa có PO ở trạng thái Đã đặt / Nhận một phần.',
                  style: TextStyle(fontSize: 12, color: AppTheme.muted))
            else
              DropdownButtonFormField<PurchaseOrder>(
                initialValue: _selectedOrder,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Chọn PO',
                  isDense: true,
                ),
                items: [
                  for (final order in _orders)
                    DropdownMenuItem<PurchaseOrder>(
                      value: order,
                      child: Text(
                        '${order.code} • ${order.supplierName}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ),
                ],
                onChanged: _submitting ? null : _selectOrder,
              ),
            if (_selectedOrder != null) ...[
              const SizedBox(height: 8),
              Text(
                '${purchaseStatusLabel(_selectedOrder!.status)} · '
                '${formatPurchaseDate(_selectedOrder!.orderDate)} · '
                '${_selectedOrder!.itemCount} dòng hàng',
                style: const TextStyle(fontSize: 11, color: AppTheme.muted),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQuickAdd() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _submitting ? null : _addSupplier,
            icon: const Icon(Icons.person_add_alt_1_outlined, size: 17),
            label: const Text('Thêm NCC'),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppTheme.border),
              foregroundColor: AppTheme.primary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _submitting ? null : _addProduct,
            icon: const Icon(Icons.add_card_outlined, size: 17),
            label: const Text('Thêm sản phẩm'),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AppTheme.border),
              foregroundColor: AppTheme.primary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderFields() {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
        child: Column(
          children: [
            TextField(
              controller: _codeController,
              textCapitalization: TextCapitalization.characters,
              decoration: InputDecoration(
                labelText: 'Mã phiếu nhập',
                isDense: true,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.autorenew_rounded, size: 18),
                  tooltip: 'Đổi mã gợi ý',
                  onPressed: () => setState(
                      () => _codeController.text = generateReceiptCode()),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _paidController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Đã trả NCC',
                prefixText: '₫ ',
                isDense: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLines() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 7),
          child: Text('Hàng nhập (${_lines.length})',
              style:
                  const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
        ),
        if (_lines.isEmpty)
          const Text('PO này đã nhận đủ hàng.',
              style: TextStyle(fontSize: 12, color: AppTheme.muted)),
        for (final line in _lines) _buildLineCard(line),
      ],
    );
  }

  Widget _buildLineCard(_ReceiveLine line) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${line.item.productName} · ${line.item.sku}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w700),
                  ),
                ),
                Text('Còn ${line.item.remainingQty}',
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.muted)),
              ],
            ),
            const SizedBox(height: 9),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: line.qty,
                    keyboardType: TextInputType.number,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Số lượng nhận', isDense: true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: line.cost,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                        labelText: 'Đơn giá nhập', isDense: true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: line.lot,
              decoration: const InputDecoration(
                  labelText: 'Số lô (nếu có)', isDense: true),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: _dateField(
                    'NSX',
                    line.manufacturing.text,
                    () => _pickDateFor(line, true),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _dateField(
                    'HSD',
                    line.expiration.text,
                    () => _pickDateFor(line, false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Thành tiền ${formatDecimalMoney(centsToDecimalMoney(line.cents * line.receivedQty))}',
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateField(String label, String value, Future<void> Function() onTap) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(labelText: label, isDense: true),
        child: Text(
          value.isEmpty ? '—' : value,
          style: const TextStyle(fontSize: 12.5),
        ),
      ),
    );
  }

  Widget _buildSubmitBar() {
    final debt = _totalCents - _paidCents;
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        border: Border(top: BorderSide(color: AppTheme.border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Tổng ${formatDecimalMoney(centsToDecimalMoney(_totalCents))}',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text('Công nợ ${formatDecimalMoney(centsToDecimalMoney(debt))}',
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.muted)),
              ],
            ),
          ),
          FilledButton.icon(
            onPressed: _submitting ? null : _submit,
            icon: _submitting
                ? const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check_rounded),
            label: const Text('Lưu phiếu'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.accent),
          ),
        ],
      ),
    );
  }
}
