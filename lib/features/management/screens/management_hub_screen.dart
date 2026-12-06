import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/ai_advisor/screens/ai_advisor_screen.dart';
import 'package:abc_app/features/alerts/screens/alerts_screen.dart';
import 'package:abc_app/features/audits/screens/audits_list_screen.dart';
import 'package:abc_app/features/kpi/screens/kpi_dashboard_screen.dart';
import 'package:abc_app/features/lots/screens/lots_and_scrap_screen.dart';
import 'package:abc_app/features/pos/screens/pos_screen.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipts_screen.dart';
import 'customers_screen.dart';
import 'suppliers_screen.dart';
import 'cashbook_screen.dart';
import 'reports_screen.dart';

/// Hub "Quản lý" — lưới Bento pastel gom toàn bộ nghiệp vụ phụ & vận hành.
class ManagementHubScreen extends StatelessWidget {
  const ManagementHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final items = <_HubDestination>[
      _HubDestination(
        icon: Icons.people_alt_rounded,
        title: 'Khách hàng',
        subtitle: 'Danh sách & chi tiêu',
        badge: 'CRM',
        onTap: () => _open(context, const CustomersScreen()),
      ),
      _HubDestination(
        icon: Icons.storefront_rounded,
        title: 'Nhà cung cấp',
        subtitle: 'Đối tác & nhập hàng',
        badge: 'NCC',
        onTap: () => _open(context, const SuppliersScreen()),
      ),
      _HubDestination(
        icon: Icons.account_balance_wallet_rounded,
        title: 'Sổ quỹ',
        subtitle: 'Ca tiền mặt & ngân hàng',
        badge: 'Quỹ',
        onTap: () => _open(context, const CashbookScreen()),
      ),
      _HubDestination(
        icon: Icons.bar_chart_rounded,
        title: 'Báo cáo',
        subtitle: 'Cuối ngày & bán hàng',
        badge: 'Report',
        onTap: () => _open(context, const ReportsScreen()),
      ),
      _HubDestination(
        icon: Icons.insights_rounded,
        title: 'KPI tổng hợp',
        subtitle: 'Doanh thu & top nhân viên',
        badge: 'KPI',
        onTap: () => _open(context, const KpiDashboardScreen()),
      ),
      _HubDestination(
        icon: Icons.local_shipping_rounded,
        title: 'Phiếu nhập NCC',
        subtitle: 'Nhận hàng & công nợ',
        badge: 'Nhập',
        onTap: () => _open(context, const PurchaseReceiptsScreen()),
      ),
      _HubDestination(
        icon: Icons.fact_check_rounded,
        title: 'Kiểm kê kho',
        subtitle: 'Đợt kiểm đếm thực tế',
        badge: 'Audit',
        onTap: () => _open(
          context,
          Scaffold(
            backgroundColor: AppTheme.background,
            appBar: AppBar(title: const Text('Kiểm kê kho')),
            body: const AuditsListScreen(),
          ),
        ),
      ),
      _HubDestination(
        icon: Icons.qr_code_2_rounded,
        title: 'Lô & Phiếu hủy',
        subtitle: 'Hạn sử dụng FEFO',
        badge: 'FEFO',
        onTap: () => _open(
          context,
          Scaffold(
            backgroundColor: AppTheme.background,
            appBar: AppBar(title: const Text('Lô & Phiếu hủy')),
            body: const LotsAndScrapScreen(),
          ),
        ),
      ),
      _HubDestination(
        icon: Icons.notifications_active_rounded,
        title: 'Cảnh báo kho',
        subtitle: 'Cận date & sắp hết hàng',
        badge: 'Alert',
        onTap: () => _open(
          context,
          Scaffold(
            backgroundColor: AppTheme.background,
            appBar: AppBar(title: const Text('Cảnh báo kho')),
            body: const AlertsScreen(),
          ),
        ),
      ),
      _HubDestination(
        icon: Icons.point_of_sale_rounded,
        title: 'Bán hàng POS',
        subtitle: 'Tạo đơn nhanh tại quầy',
        badge: 'POS',
        onTap: () => _open(context, const PosScreen()),
      ),
      _HubDestination(
        icon: Icons.auto_awesome_rounded,
        title: 'AI Business Advisor',
        subtitle: 'Trợ lý phân tích số liệu',
        badge: 'AI',
        onTap: () => _open(context, const AiAdvisorScreen()),
      ),
    ];

    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        bottom: false,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Quản lý',
                      style: TextStyle(
                        fontSize: 23,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                        letterSpacing: -0.4,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Khách hàng, nhà cung cấp, kho vận & báo cáo tài chính',
                      style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
                    ),
                  ],
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 112),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.96,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final item = items[index];
                    final palette = AppTheme.pastelTileAt(index);
                    return PastelBentoCard(
                      title: item.title,
                      subtitle: item.subtitle,
                      badgeText: item.badge,
                      icon: item.icon,
                      backgroundColor: palette.bg,
                      inkColor: palette.ink,
                      actionIcon: Icons.arrow_forward_rounded,
                      actionColor: AppTheme.accent,
                      onTap: item.onTap,
                    );
                  },
                  childCount: items.length,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _open(BuildContext context, Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}

class _HubDestination {
  final IconData icon;
  final String title;
  final String subtitle;
  final String badge;
  final VoidCallback onTap;

  const _HubDestination({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.onTap,
  });
}
