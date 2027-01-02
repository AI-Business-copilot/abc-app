import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/management/models/report_models.dart';
import 'package:abc_app/features/management/services/reports_service.dart';
import 'package:abc_app/features/management/widgets/management_stat_card.dart';
import 'package:abc_app/features/management/widgets/sales_line_chart.dart';
import 'package:abc_app/features/management/widgets/time_range_filter.dart';

class KpiDashboardScreen extends StatefulWidget {
  final ReportsService? reportsService;

  const KpiDashboardScreen({super.key, this.reportsService});

  @override
  State<KpiDashboardScreen> createState() => _KpiDashboardScreenState();
}

class _KpiDashboardScreenState extends State<KpiDashboardScreen> {
  late final ReportsService _service;
  InvoiceTimeRange _rangeType = InvoiceTimeRange.month;
  InvoiceDateRange _range = resolveInvoiceDateRange(
    range: InvoiceTimeRange.month,
  );
  SalesReportData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _service = widget.reportsService ?? ReportsService();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _service.loadSales(_range);
      if (!mounted) return;
      setState(() {
        _data = data;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _service.messageOf(error);
        _loading = false;
      });
    }
  }

  static String _money(int cents) =>
      formatDecimalMoney(centsToDecimalMoney(cents));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('KPI tổng hợp'),
        actions: [
          IconButton(
            tooltip: 'Tải lại',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppTheme.accent,
        onRefresh: _load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text(
              'Số liệu bán hàng lấy từ hóa đơn thực tế trong kỳ đã chọn.',
              style: TextStyle(fontSize: 12, color: AppTheme.muted),
            ),
            const SizedBox(height: 12),
            TimeRangeFilter(
              initialRange: _rangeType,
              onChanged: (range, type) {
                setState(() {
                  _range = range;
                  _rangeType = type;
                });
                _load();
              },
            ),
            const SizedBox(height: 12),
            if (_loading && _data == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 60),
                child: Center(
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.accent,
                  ),
                ),
              ),
            if (_error != null) ...[
              _messageCard(_error!, isError: true),
              if (_data == null) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _loading ? null : _load,
                  child: const Text('Thử tải lại'),
                ),
              ],
            ],
            if (_data != null) ...[
              _buildSummary(_data!),
              const SizedBox(height: 12),
              SalesLineChart(points: _data!.points),
              const SizedBox(height: 16),
              _buildRankedSection(
                title: 'Top nhân viên',
                isEmpty: _data!.topEmployees.isEmpty,
                emptyText: 'Không có hóa đơn nhân viên trong kỳ này.',
                children: [
                  for (
                    var index = 0;
                    index < _data!.topEmployees.length;
                    index++
                  )
                    ListTile(
                      dense: true,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: AppTheme.pastelTileAt(index).bg,
                        foregroundColor: AppTheme.pastelTileAt(index).ink,
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                      title: Text(_data!.topEmployees[index].name),
                      subtitle: Text(
                        '${_data!.topEmployees[index].orderCount} hóa đơn',
                      ),
                      trailing: Text(
                        _money(_data!.topEmployees[index].revenueCents),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              _buildRankedSection(
                title: 'Sản phẩm bán chạy',
                isEmpty: _data!.products.isEmpty,
                emptyText: 'Không có sản phẩm bán trong kỳ này.',
                children: [
                  for (final product in _data!.products)
                    ListTile(
                      dense: true,
                      title: Text(product.name),
                      subtitle: Text(
                        product.sku.isEmpty
                            ? '${product.qty} cái'
                            : '${product.sku} · ${product.qty} cái',
                      ),
                      trailing: Text(
                        _money(product.amountCents),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ],
            if (!_loading && _data == null && _error == null)
              _messageCard('Chưa có dữ liệu trong kỳ này.'),
          ],
        ),
      ),
    );
  }

  Widget _buildSummary(SalesReportData data) {
    return Column(
      children: [
        ManagementStatRow(
          cards: [
            ManagementStatCard(
              label: 'Doanh thu',
              value: _money(data.revenueCents),
              valueColor: AppTheme.success,
              icon: Icons.trending_up_rounded,
            ),
            ManagementStatCard(
              label: 'Lợi nhuận',
              value: _money(data.profitCents),
              valueColor: AppTheme.pastelLavenderInk,
              icon: Icons.savings_outlined,
            ),
            ManagementStatCard(
              label: 'Giá vốn',
              value: _money(data.cogsCents),
              valueColor: AppTheme.pastelCreamInk,
              icon: Icons.inventory_2_outlined,
            ),
          ],
        ),
        const SizedBox(height: 8),
        ManagementStatRow(
          cards: [
            ManagementStatCard(
              label: 'Số hóa đơn',
              value: '${data.orderCount}',
            ),
            ManagementStatCard(
              label: 'Số lượng hàng',
              value: '${data.productQty}',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRankedSection({
    required String title,
    required bool isEmpty,
    required String emptyText,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            child: Text(
              title,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
          ),
          if (isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
              child: Text(
                emptyText,
                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
            )
          else
            ...children,
        ],
      ),
    );
  }

  Widget _messageCard(String message, {bool isError = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12,
          color: isError ? AppTheme.danger : AppTheme.muted,
        ),
      ),
    );
  }
}
