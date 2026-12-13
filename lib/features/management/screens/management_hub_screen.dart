import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/kpi/screens/kpi_dashboard_screen.dart';
import 'customers_screen.dart';
import 'suppliers_screen.dart';
import 'cashbook_screen.dart';
import 'reports_screen.dart';
import '../../auth/services/auth_service.dart';
import '../../payments/bank_settings_screen.dart';
import '../../notifications/notifications_screen.dart';

/// Hub "Quản lý" — gom các nghiệp vụ phụ: khách hàng, NCC, sổ quỹ, báo cáo.
class ManagementHubScreen extends StatelessWidget {
  const ManagementHubScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Quản lý'),
        actions: const [NotificationButton()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (AuthService.isOwner) ...[
            _HubCard(
              icon: Icons.account_balance_outlined,
              color: const Color(0xFF0F766E),
              title: 'Ngân hàng nhận tiền',
              subtitle: 'Tài khoản nhận thanh toán chuyển khoản của cửa hàng.',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const BankSettingsScreen()),
              ),
            ),
            const SizedBox(height: 10),
          ],
          _HubCard(
            icon: Icons.people_alt_outlined,
            color: const Color(0xFF2563EB),
            title: 'Khách hàng',
            subtitle: 'Xem danh sách, tìm kiếm và thêm khách hàng.',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const CustomersScreen())),
          ),
          const SizedBox(height: 10),
          _HubCard(
            icon: Icons.storefront_outlined,
            color: const Color(0xFF059669),
            title: 'Nhà cung cấp',
            subtitle: 'Quản lý thông tin NCC, liên hệ và trạng thái hợp tác.',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SuppliersScreen())),
          ),
          const SizedBox(height: 10),
          _HubCard(
            icon: Icons.account_balance_wallet_outlined,
            color: const Color(0xFFD97706),
            title: 'Sổ quỹ',
            subtitle: 'Theo dõi ca tiền mặt, thu chi và đóng ca.',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const CashbookScreen())),
          ),
          const SizedBox(height: 10),
          _HubCard(
            icon: Icons.bar_chart_rounded,
            color: const Color(0xFF7C3AED),
            title: 'Báo cáo',
            subtitle:
                'Cuối ngày và báo cáo bán hàng theo thời gian, lợi nhuận, top nhân viên.',
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const ReportsScreen())),
          ),
          const SizedBox(height: 10),
          _HubCard(
            icon: Icons.insights_outlined,
            color: const Color(0xFF0F766E),
            title: 'KPI tổng hợp',
            subtitle: 'Xem nhanh doanh thu, tồn kho và hiệu quả kinh doanh.',
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const KpiDashboardScreen()),
            ),
          ),
        ],
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _HubCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppTheme.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.muted,
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppTheme.subtle),
            ],
          ),
        ),
      ),
    );
  }
}
