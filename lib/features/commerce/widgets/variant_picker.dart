import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/services/commerce_service.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/remote_detail.dart';
import 'package:material_ui/material_ui.dart';

class VariantPicker extends StatefulWidget {
  const VariantPicker({super.key, required this.service, this.onSelect});
  final CommerceService service;
  final ValueChanged<Json>? onSelect;
  @override
  State<VariantPicker> createState() => _VariantPickerState();
}

class _VariantPickerState extends State<VariantPicker> {
  String _category = '', _search = '';
  bool _inStock = false;
  final _controller = TextEditingController();
  late Future<Json> _future;
  @override
  void initState() {
    super.initState();
    _future = widget.service.variants('');
  }

  void reload() => setState(() {
    _future = widget.service.variants(_search, categoryId: _category);
  });
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!AuthService.hasPermission('inventory.read')) {
      return const Scaffold(body: PermissionDeniedView());
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Chọn SKU')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              controller: _controller,
              decoration: InputDecoration(
                labelText: 'Tên, SKU hoặc mã vạch',
                suffixIcon: IconButton(
                  onPressed: () {
                    _search = _controller.text.trim();
                    reload();
                  },
                  icon: const Icon(Icons.search),
                ),
              ),
              onSubmitted: (v) {
                _search = v.trim();
                reload();
              },
            ),
          ),
          Expanded(
            child: FutureBuilder<Json>(
              future: _future,
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Column(
                    children: [
                      ErrorNotice(errorLabel(snapshot.error!)),
                      TextButton(
                        onPressed: reload,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  );
                }
                final data = snapshot.data!;
                final items = records(data['items'])
                    .where((v) => !_inStock || (v['onHand'] as num? ?? 0) > 0)
                    .toList();
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        key: ValueKey(_category),
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Danh mục',
                        ),
                        items: [
                          const DropdownMenuItem(
                            value: '',
                            child: Text('Tất cả'),
                          ),
                          ...records(data['categories']).map(
                            (c) => DropdownMenuItem(
                              value: textOf(c['id']),
                              child: Text(textOf(c['name'])),
                            ),
                          ),
                        ],
                        onChanged: (v) {
                          _category = v!;
                          reload();
                        },
                      ),
                    ),
                    SwitchListTile(
                      title: const Text('Chỉ hiện hàng còn tồn'),
                      value: _inStock,
                      onChanged: (v) => setState(() => _inStock = v),
                    ),
                    Expanded(
                      child: ListView(
                        children: [
                          if ((data['total'] as num? ?? 0) > 100)
                            const Padding(
                              padding: EdgeInsets.all(12),
                              child: Text(
                                'Hiện 100 SKU đầu tiên. Dùng từ khóa cụ thể để tìm thêm.',
                              ),
                            ),
                          if (items.isEmpty)
                            const ListTile(
                              title: Text('Không có SKU phù hợp.'),
                            ),
                          ...items.map(
                            (v) => ListTile(
                              title: Text('${v['sku']} · ${v['productName']}'),
                              subtitle: Text(
                                'Tồn: ${v['onHand']} · Giá: ${moneyLabel(v['basePrice'])}',
                              ),
                              trailing: v['hasLotTracking'] == true
                                  ? IconButton(
                                      tooltip: 'Xem lô',
                                      icon: const Icon(Icons.layers_outlined),
                                      onPressed: () => openCommerce(
                                        context,
                                        RemoteDetail(
                                          title: 'Lô · ${v['sku']}',
                                          load: () => widget.service.lots(
                                            textOf(v['id']),
                                          ),
                                          builder: (lots, _) => ListView(
                                            children: [
                                              const ListTile(
                                                title: Text(
                                                  'Lô còn hạn gần nhất sẽ được chọn khi thanh toán. Tồn lô chưa loại hàng hỏng.',
                                                ),
                                              ),
                                              ...records(lots['lots']).map(
                                                (lot) => ListTile(
                                                  title: Text(
                                                    textOf(lot['lotNumber']),
                                                  ),
                                                  subtitle: Text(
                                                    '${dayOf(lot['expirationDate'])} · Tồn ${lot['quantityOnHand']}',
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    )
                                  : null,
                              onTap: () {
                                if (widget.onSelect != null) {
                                  widget.onSelect!(v);
                                } else {
                                  Navigator.pop(context, v);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
