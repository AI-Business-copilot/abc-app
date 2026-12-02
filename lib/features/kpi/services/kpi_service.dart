import '../models/kpi_model.dart';
import '../../products/services/products_service.dart';
import '../../alerts/services/alerts_service.dart';
import '../../alerts/models/alert_models.dart';
import '../../invoices/models/invoice_filters.dart';
import '../../lots/models/lot_models.dart';
import '../../management/models/report_models.dart';
import '../../management/services/reports_service.dart';

class KpiService {
  final _productsService = ProductsService();
  final _alertsService = AlertsService();
  final _reportsService = ReportsService();

  Future<DashboardKpi> getDashboardMetrics() async {
    final today = resolveInvoiceDateRange(range: InvoiceTimeRange.today);
    final results = await Future.wait<Object>([
      _reportsService.loadSales(today),
      _productsService.getProductCount(),
      _alertsService.getExpiringLots(),
      _alertsService.getLowStockItems(),
    ]);

    final sales = results[0] as SalesReportData;
    final productCount = results[1] as int;
    final expiringLots = results[2] as ExpiringLotsResult;
    final lowStock = results[3] as List<LowStockAlertItem>;

    return DashboardKpi(
      todayRevenue: sales.revenueCents / 100,
      todayOrderCount: sales.orderCount,
      totalProducts: productCount,
      totalLowStockCount: lowStock.length,
      totalExpiringLotsCount: expiringLots.total,
    );
  }
}
