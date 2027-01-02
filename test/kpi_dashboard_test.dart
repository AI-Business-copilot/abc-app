import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/kpi/screens/kpi_dashboard_screen.dart';
import 'package:abc_app/features/management/models/report_models.dart';
import 'package:abc_app/features/management/services/reports_service.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeReportsService extends ReportsService {
  @override
  Future<SalesReportData> loadSales(InvoiceDateRange range) async {
    return SalesReportData(
      points: [
        SalesPoint(date: DateTime(2026, 12, 1), revenueCents: 3200000000),
      ],
      revenueCents: 3200000000,
      cogsCents: 1800000000,
      profitCents: 1400000000,
      orderCount: 2,
      productQty: 5,
      topEmployees: const [
        TopEmployee(name: 'Thu ngân', revenueCents: 3200000000, orderCount: 2),
      ],
      products: const [
        ProductQty(
          name: 'Sản phẩm thật',
          sku: 'SP-01',
          qty: 5,
          amountCents: 3200000000,
        ),
      ],
    );
  }
}

void main() {
  testWidgets(
    'KPI dashboard renders report data and money axis, not sample values',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: KpiDashboardScreen(reportsService: _FakeReportsService()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Số tiền (VND)'), findsOneWidget);
      expect(find.text('40.0 triệu'), findsOneWidget);
      expect(find.text('Doanh thu'), findsWidgets);
      await tester.scrollUntilVisible(
        find.text('Sản phẩm thật'),
        400,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sản phẩm thật'), findsOneWidget);
      expect(find.text('Top nhân viên'), findsOneWidget);
      expect(find.text('114% chỉ tiêu'), findsNothing);
      expect(find.text('28.450.000 đ'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
