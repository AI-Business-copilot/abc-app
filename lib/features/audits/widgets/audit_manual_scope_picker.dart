import 'package:flutter/material.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/utils/image_url.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';

typedef AuditManualSelection = ({List<String> productIds, List<String> variantIds, List<String> lotItemIds});

class AuditManualScopePicker extends StatefulWidget {
  const AuditManualScopePicker({super.key, required this.onChanged, required this.onBusyChanged, this.disabled = false});
  final ValueChanged<AuditManualSelection> onChanged;
  final ValueChanged<bool> onBusyChanged;
  final bool disabled;

  @override
  State<AuditManualScopePicker> createState() => _AuditManualScopePickerState();
}

class _AuditManualScopePickerState extends State<AuditManualScopePicker> {
  final _service = AuditsService();
  List<AuditProductOption> _results = [];
  final Map<String, AuditProductOption> _products = {};
  final Map<String, List<VariantOption>> _variants = {};
  final Map<String, List<VariantLot>> _lots = {};
  final Map<String, Set<String>> _pickedVariants = {};
  final Map<String, Set<String>> _pickedLots = {};
  bool _busy = false;
  bool _searching = false;
  int _searchVersion = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  Future<void> _search(String query) async {
    final version = ++_searchVersion;
    setState(() => _searching = true);
    try {
      final results = await _service.getAuditProducts(search: query);
      if (!mounted || version != _searchVersion) return;
      setState(() { _results = results; _error = null; });
    } catch (e) {
      if (!mounted || version != _searchVersion) return;
      setState(() { _results = []; _error = apiErrorMessage(e); });
    } finally {
      if (mounted && version == _searchVersion) setState(() => _searching = false);
    }
  }

  String? _blocked(VariantLot lot) {
    if (lot.isScrapped) return 'đã bị hủy hàng';
    if (lot.isQuarantined) return 'đang cách ly';
    if (lot.hasOpenScrapOrder) {
      final order = lot.scrapOrder;
      return 'đang có phiếu hủy ${order?.scrapCode ?? ''}'
          '${order == null ? '' : ' (${order.statusLabel})'}';
    }
    if (lot.onHand <= 0) return 'không còn tồn kho';
    return null;
  }

  void _publish() {
    final productIds = <String>[];
    final variantIds = <String>[];
    final lotItemIds = <String>[];
    for (final id in _products.keys) {
      final variants = _variants[id] ?? [];
      final picked = variants.where((v) => _pickedVariants[id]!.contains(v.id)).toList();
      if (picked.isNotEmpty && picked.length == variants.length && picked.every((v) => !_pickedLots.containsKey(v.id))) {
        productIds.add(id);
      } else {
        for (final variant in picked) {
          final lots = _pickedLots[variant.id];
          if (lots != null && lots.isEmpty) continue;
          variantIds.add(variant.id);
          if (lots != null) lotItemIds.addAll(lots);
        }
      }
    }
    widget.onChanged((productIds: productIds, variantIds: variantIds, lotItemIds: lotItemIds));
  }

  Future<void> _toggleProduct(AuditProductOption product) async {
    if (_products.containsKey(product.id)) {
      setState(() {
        for (final variant in _variants[product.id] ?? <VariantOption>[]) { _pickedLots.remove(variant.id); }
        _products.remove(product.id);
        _variants.remove(product.id);
        _pickedVariants.remove(product.id);
      });
      _publish();
      return;
    }
    setState(() { _busy = true; _error = null; });
    widget.onBusyChanged(true);
    try {
      final variants = await _service.getProductVariants(product.id);
      final lots = <String, List<VariantLot>>{};
      for (final variant in variants) { lots[variant.id] = await _service.getLots(variant.id); }
      if (!mounted) return;
      setState(() {
        _products[product.id] = product;
        _variants[product.id] = variants;
        _pickedVariants[product.id] = variants.map((v) => v.id).toSet();
        _lots.addAll(lots);
      });
      _publish();
    } catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) { setState(() => _busy = false); widget.onBusyChanged(false); }
    }
  }

  @override
  Widget build(BuildContext context) {
    final disabled = widget.disabled || _busy;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Mặt hàng cần kiểm kê', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      TextField(enabled: !disabled, decoration: const InputDecoration(hintText: 'Tìm theo tên hoặc mã sản phẩm'), onChanged: _search),
      if (_error != null) MessageBanner(message: _error!, isError: true),
      if (_searching || _busy) const LinearProgressIndicator(),
      if (!_searching && _results.isEmpty) const Text('Không tìm thấy sản phẩm'),
      ConstrainedBox(constraints: const BoxConstraints(maxHeight: 240), child: ListView(shrinkWrap: true, children: [
        for (final product in _results) CheckboxListTile(
          value: _products.containsKey(product.id),
          onChanged: disabled ? null : (_) => _toggleProduct(product),
          title: Text(product.name), subtitle: Text('${product.skuCount} SKU'),
          secondary: primaryImageUrl(product.imageUrl) == null ? null : Image.network(primaryImageUrl(product.imageUrl)!, width: 36, height: 36, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.inventory_2_outlined)),
        ),
      ])),
      if (_products.isNotEmpty) const Text('Dòng sẽ kiểm kê', style: TextStyle(fontWeight: FontWeight.w700)),
      for (final product in _products.values) Card(child: ExpansionTile(
        initiallyExpanded: true,
        title: Text(product.name),
        trailing: IconButton(onPressed: disabled ? null : () => _toggleProduct(product), icon: const Icon(Icons.close)),
        children: [
          if (_variants[product.id]!.isEmpty) const ListTile(title: Text('Sản phẩm này chưa có SKU nào.')),
          for (final variant in _variants[product.id]!) ExpansionTile(
            leading: Checkbox(value: _pickedVariants[product.id]!.contains(variant.id), onChanged: disabled ? null : (value) {
              setState(() {
                if (value == true) { _pickedVariants[product.id]!.add(variant.id); } else { _pickedVariants[product.id]!.remove(variant.id); }
                _pickedLots.remove(variant.id);
              });
              _publish();
            }),
            title: Text('${variant.sku}${variant.attributeText.isEmpty ? '' : ' • ${variant.attributeText}'}'),
            subtitle: Text('tồn ${variant.onHand} • Chọn lô'),
            children: [
              if (_lots[variant.id]!.isEmpty) const ListTile(title: Text('SKU này chưa có lô nào.')),
              for (final lot in _lots[variant.id]!) CheckboxListTile(
                title: Text('${lot.lotNumber} • HSD ${formatDay(lot.expirationDate)} • tồn ${lot.onHand}'),
                subtitle: _blocked(lot) == null ? null : Text(_blocked(lot)!),
                value: _pickedVariants[product.id]!.contains(variant.id) && _blocked(lot) == null && (_pickedLots[variant.id]?.contains(lot.id) ?? true),
                onChanged: disabled || !_pickedVariants[product.id]!.contains(variant.id) || _blocked(lot) != null ? null : (value) {
                  setState(() {
                    final selected = _pickedLots.putIfAbsent(variant.id, () => _lots[variant.id]!.where((l) => _blocked(l) == null).map((l) => l.id).toSet());
                    if (value == true) { selected.add(lot.id); } else { selected.remove(lot.id); }
                  });
                  _publish();
                },
              ),
            ],
          ),
        ],
      )),
    ]);
  }
}
