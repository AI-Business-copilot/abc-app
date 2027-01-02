import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/management/models/report_models.dart';
import 'package:abc_app/features/management/widgets/sales_line_chart.dart';

void main() {
  testWidgets('SalesLineChart reveals the tapped day and its amounts',
      (tester) async {
    final points = [
      SalesPoint(
        date: DateTime(2026, 11, 1),
        revenueCents: 100000000,
        cogsCents: 40000000,
        profitCents: 60000000,
      ),
      SalesPoint(
        date: DateTime(2026, 11, 2),
        revenueCents: 250000000,
        cogsCents: 90000000,
        profitCents: 160000000,
      ),
      SalesPoint(
        date: DateTime(2026, 11, 3),
        revenueCents: 150000000,
        cogsCents: 50000000,
        profitCents: 100000000,
      ),
    ];

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Center(
            child: SizedBox(width: 360, child: SalesLineChart(points: points)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chạm vào một điểm để xem số tiền.'), findsOneWidget);

    final canvas = find.byKey(const ValueKey('sales-line-chart-canvas'));
    await tester.tapAt(tester.getCenter(canvas));
    await tester.pumpAndSettle();

    expect(find.text('02/11/2026'), findsOneWidget);
  });
}
