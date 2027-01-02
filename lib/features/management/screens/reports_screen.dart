import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'daily_report_screen.dart';
import 'sales_report_screen.dart';

/// Hub báo cáo trên mobile: cuối ngày và bán hàng.
class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          title: const Text('Báo cáo'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Cuối ngày'),
              Tab(text: 'Bán hàng'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            DailyReportScreen(),
            SalesReportScreen(),
          ],
        ),
      ),
    );
  }
}
