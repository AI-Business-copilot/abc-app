import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';

class CommerceList extends StatefulWidget {
  const CommerceList({
    super.key,
    required this.load,
    required this.tile,
    this.statuses = const [],
    this.activeFilter = false,
    this.dates = true,
    this.extra = const {},
    this.header,
    this.supplierFilter = false,
  });
  final Future<CommercePage> Function(Json query) load;
  final Widget Function(Json item, VoidCallback reload) tile;
  final List<String> statuses;
  final bool activeFilter, dates, supplierFilter;
  final Json extra;
  final Widget? header;
  @override
  State<CommerceList> createState() => _CommerceListState();
}

class _CommerceListState extends State<CommerceList> {
  final _search = TextEditingController(),
      _from = TextEditingController(),
      _to = TextEditingController();
  String _term = '', _status = '', _active = 'all';
  Json? _supplier;
  int _page = 1;
  late Future<CommercePage> _future;
  @override
  void initState() {
    super.initState();
    _future = fetch();
  }

  Future<CommercePage> fetch() => widget.load({
    'page': _page,
    'pageSize': 20,
    'search': _term,
    if (_status.isNotEmpty) 'status': _status,
    if (widget.activeFilter) 'isActive': _active,
    if (_from.text.isNotEmpty) 'from': _from.text,
    if (_to.text.isNotEmpty) 'to': _to.text,
    if (_supplier != null) 'supplierId': _supplier!['id'],
    ...widget.extra,
  });
  void reload() => setState(() {
    _future = fetch();
  });
  void filter() {
    if (_from.text.isNotEmpty &&
        _to.text.isNotEmpty &&
        _from.text.compareTo(_to.text) > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ngày bắt đầu phải trước hoặc bằng ngày kết thúc.'),
        ),
      );
      return;
    }
    _term = _search.text.trim();
    _page = 1;
    reload();
  }

  @override
  void dispose() {
    _search.dispose();
    _from.dispose();
    _to.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (widget.header != null) widget.header!,
      Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            TextField(
              controller: _search,
              maxLength: 255,
              decoration: InputDecoration(
                labelText: 'Tìm kiếm',
                counterText: '',
                suffixIcon: IconButton(
                  tooltip: 'Tìm',
                  onPressed: filter,
                  icon: const Icon(Icons.search),
                ),
              ),
              onSubmitted: (_) => filter(),
            ),
            Row(
              children: [
                if (widget.statuses.isNotEmpty)
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _status,
                      decoration: const InputDecoration(
                        labelText: 'Trạng thái',
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('Tất cả'),
                        ),
                        ...widget.statuses.map(
                          (s) => DropdownMenuItem(
                            value: s,
                            child: Text(statusLabel(s)),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        _status = v!;
                        filter();
                      },
                    ),
                  ),
                if (widget.activeFilter)
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      isExpanded: true,
                      initialValue: _active,
                      decoration: const InputDecoration(labelText: 'Hoạt động'),
                      items: const [
                        DropdownMenuItem(value: 'all', child: Text('Tất cả')),
                        DropdownMenuItem(
                          value: 'true',
                          child: Text('Đang hoạt động'),
                        ),
                        DropdownMenuItem(
                          value: 'false',
                          child: Text('Ngừng hoạt động'),
                        ),
                      ],
                      onChanged: (v) {
                        _active = v!;
                        filter();
                      },
                    ),
                  ),
                IconButton(
                  tooltip: 'Tải lại',
                  onPressed: reload,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            if (widget.supplierFilter)
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () async {
                        final supplier = await openCommerce<Json>(
                          context,
                          RecordPicker(
                            title: 'Lọc nhà cung cấp',
                            load: PurchasesService().suppliers,
                            label: (s) => textOf(s['name']),
                          ),
                        );
                        if (supplier != null && mounted) {
                          _supplier = supplier;
                          filter();
                        }
                      },
                      child: Text(
                        _supplier == null
                            ? 'Tất cả nhà cung cấp'
                            : textOf(_supplier!['name']),
                      ),
                    ),
                  ),
                  if (_supplier != null)
                    IconButton(
                      onPressed: () {
                        _supplier = null;
                        filter();
                      },
                      icon: const Icon(Icons.clear),
                    ),
                ],
              ),
            if (widget.dates)
              ExpansionTile(
                title: const Text('Lọc theo ngày'),
                children: [
                  Row(
                    children: [
                      Expanded(child: DateField(_from, 'Từ ngày')),
                      const SizedBox(width: 8),
                      Expanded(child: DateField(_to, 'Đến ngày')),
                    ],
                  ),
                  TextButton(
                    onPressed: filter,
                    child: const Text('Áp dụng ngày'),
                  ),
                ],
              ),
          ],
        ),
      ),
      Expanded(
        child: FutureBuilder<CommercePage>(
          future: _future,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ErrorNotice(errorLabel(snapshot.error!)),
                    TextButton(onPressed: reload, child: const Text('Thử lại')),
                  ],
                ),
              );
            }
            final result = snapshot.data!;
            return Column(
              children: [
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () async {
                      reload();
                      await _future;
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.all(8),
                      children: [
                        if (result.items.isEmpty)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Text('Chưa có dữ liệu phù hợp.'),
                          ),
                        ...result.items.map(
                          (item) => widget.tile(item, reload),
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      tooltip: 'Trang trước',
                      onPressed: _page > 1
                          ? () {
                              _page--;
                              reload();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Text(
                      '$_page / ${result.totalPages == 0 ? 1 : result.totalPages} · ${result.total} mục',
                    ),
                    IconButton(
                      tooltip: 'Trang sau',
                      onPressed: _page < result.totalPages
                          ? () {
                              _page++;
                              reload();
                            }
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class RecordPicker extends StatelessWidget {
  const RecordPicker({
    super.key,
    required this.title,
    required this.load,
    required this.label,
    this.extra = const {},
    this.enabled,
  });
  final String title;
  final Future<CommercePage> Function(Json query) load;
  final String Function(Json row) label;
  final Json extra;
  final bool Function(Json row)? enabled;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: CommerceList(
      load: load,
      extra: extra,
      dates: false,
      tile: (item, _) => ListTile(
        title: Text(label(item)),
        enabled: enabled?.call(item) ?? true,
        onTap: (enabled?.call(item) ?? true)
            ? () => Navigator.pop(context, item)
            : null,
      ),
    ),
  );
}
