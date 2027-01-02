import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import '../models/report_models.dart';
import '../services/reports_service.dart';
import '../widgets/management_stat_card.dart';
import '../widgets/sales_line_chart.dart';
import '../widgets/time_range_filter.dart';

/// Báo cáo bán hàng theo kỳ: biểu đồ 3 đường, tổng hợp và top nhân viên.
class SalesReportScreen extends StatefulWidget {
  const SalesReportScreen({super.key});

  @override
  State<SalesReportScreen> createState() => _SalesReportScreenState();
}

class _SalesReportScreenState extends State<SalesReportScreen> {
  final _service = ReportsService();

  InvoiceTimeRange _rangeType = InvoiceTimeRange.month;
  InvoiceDateRange _range = InvoiceDateRange.all;
  SalesReportData? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _range = resolveInvoiceDateRange(range: _rangeType);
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
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = _service.messageOf(e);
        _loading = false;
      });
    }
  }

  static String _money(int cents) => formatDecimalMoney(centsToDecimalMoney(cents));

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      color: AppTheme.accent,
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
        children: [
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
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(fontSize: 12, color: AppTheme.danger)),
          ],
          const SizedBox(height: 12),
          if (_loading && _data == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 60),
              child: Center(
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent)),
            )
          else ...[
            _buildSummary(),
            const SizedBox(height: 12),
            SalesLineChart(points: _data?.points ?? const []),
            const SizedBox(height: 8),
            const Text(
              'Giá vốn lấy trực tiếp từ hóa đơn; lợi nhuận = doanh thu − giá vốn.',
              style: TextStyle(fontSize: 10, color: AppTheme.subtle),
            ),
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Top nhân viên',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 8),
            _buildTopEmployees(),
            const SizedBox(height: 16),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Hàng bán chạy',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(height: 8),
            _buildTopProducts(),
          ],
        ],
      ),
    );
  }

  Widget _buildSummary() {
    final data = _data ?? const SalesReportData();
    return Column(
      children: [
        ManagementStatRow(cards: [
          ManagementStatCard(
              label: 'Doanh thu',
              value: _money(data.revenueCents),
              valueColor: AppTheme.success,
              icon: Icons.trending_up_rounded),
          ManagementStatCard(
              label: 'Lợi nhuận',
              value: _money(data.profitCents),
              valueColor: AppTheme.pastelLavenderInk,
              icon: Icons.savings_outlined),
          ManagementStatCard(
              label: 'Giá vốn',
              value: _money(data.cogsCents),
              valueColor: AppTheme.pastelCreamInk,
              icon: Icons.inventory_2_outlined),
        ]),
        const SizedBox(height: 8),
        ManagementStatRow(cards: [
          ManagementStatCard(label: 'Số hóa đơn', value: '${data.orderCount}'),
          ManagementStatCard(label: 'Số lượng hàng', value: '${data.productQty}'),
        ]),
      ],
    );
  }

  Widget _buildTopEmployees() {
    final employees = _data?.topEmployees ?? const <TopEmployee>[];
    if (employees.isEmpty) return _empty('Không có dữ liệu nhân viên trong kỳ này.');
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        children: [
          for (var i = 0; i < employees.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              dense: true,
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: AppTheme.accent.withValues(alpha: 0.12),
                child: Text('${i + 1}',
                    style: const TextStyle(
                        fontSize: 11.5, fontWeight: FontWeight.w800, color: AppTheme.accent)),
              ),
              title: Text(employees[i].name,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              subtitle: Text('${employees[i].orderCount} hóa đơn',
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted)),
              trailing: Text(_money(employees[i].revenueCents),
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w800, color: AppTheme.accent)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTopProducts() {
    final products = _data?.products ?? const <ProductQty>[];
    if (products.isEmpty) return _empty('Không có dữ liệu sản phẩm trong kỳ này.');
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(AppTheme.radiusCard),
        border: Border.all(color: AppTheme.border),
        boxShadow: AppTheme.softShadow,
      ),
      child: Column(
        children: [
          for (var i = 0; i < products.length; i++) ...[
            if (i > 0) const Divider(height: 1),
            ListTile(
              dense: true,
              title: Text(products[i].name,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              subtitle: Text(
                products[i].sku.isEmpty ? '${products[i].qty} cái' : '${products[i].sku} · ${products[i].qty} cái',
                style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
              ),
              trailing: Text(_money(products[i].amountCents),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _empty(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 22),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Text(text, style: const TextStyle(fontSize: 12, color: AppTheme.muted)),
    );
  }
}
