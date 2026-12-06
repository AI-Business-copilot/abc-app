import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/ai_advisor/screens/ai_advisor_screen.dart';
import 'package:abc_app/features/alerts/screens/alerts_screen.dart';
import 'package:abc_app/features/audits/screens/audits_list_screen.dart';
import 'package:abc_app/features/kpi/screens/kpi_dashboard_screen.dart';
import 'package:abc_app/features/lots/screens/lots_and_scrap_screen.dart';
import 'package:abc_app/features/management/screens/cashbook_screen.dart';
import 'package:abc_app/features/management/screens/customers_screen.dart';
import 'package:abc_app/features/management/screens/reports_screen.dart';
import 'package:abc_app/features/management/screens/suppliers_screen.dart';
import 'package:abc_app/features/pos/screens/pos_screen.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipts_screen.dart';

enum _HomeCategory { all, sales, inventory, analytics }

class _BentoModule {
  final String title;
  final String subtitle;
  final String badge;
  final IconData icon;
  final IconData actionIcon;
  final _HomeCategory category;
  final VoidCallback onTap;

  const _BentoModule({
    required this.title,
    required this.subtitle,
    required this.badge,
    required this.icon,
    required this.category,
    required this.onTap,
    this.actionIcon = Icons.arrow_forward_rounded,
  });
}

/// Màn hình chính dạng Bento pastel + thanh danh mục ngang (theo layout chuẩn).
class HomeDashboardTab extends StatefulWidget {
  final String businessName;
  final VoidCallback onOpenMenu;
  final ValueChanged<int> onSelectTab;

  const HomeDashboardTab({
    super.key,
    required this.businessName,
    required this.onOpenMenu,
    required this.onSelectTab,
  });

  @override
  State<HomeDashboardTab> createState() => _HomeDashboardTabState();
}

class _HomeDashboardTabState extends State<HomeDashboardTab> {
  _HomeCategory _selectedCategory = _HomeCategory.all;

  void _push(Widget screen, {String? title}) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => title == null
            ? screen
            : Scaffold(
                backgroundColor: AppTheme.background,
                appBar: AppBar(title: Text(title)),
                body: screen,
              ),
      ),
    );
  }

  List<_BentoModule> get _modules => [
        _BentoModule(
          title: 'Sản phẩm & Biến thể',
          subtitle: 'Kho mẫu & tồn SKU',
          badge: 'Catalog',
          icon: Icons.inventory_2_rounded,
          actionIcon: Icons.grid_view_rounded,
          category: _HomeCategory.inventory,
          onTap: () => widget.onSelectTab(1),
        ),
        _BentoModule(
          title: 'Bán hàng POS',
          subtitle: 'Quét mã & tính tiền',
          badge: 'POS',
          icon: Icons.point_of_sale_rounded,
          actionIcon: Icons.bolt_rounded,
          category: _HomeCategory.sales,
          onTap: () => _push(const PosScreen()),
        ),
        _BentoModule(
          title: 'Hóa đơn bán lẻ',
          subtitle: 'Tra cứu & công nợ',
          badge: 'Đơn hàng',
          icon: Icons.receipt_long_rounded,
          category: _HomeCategory.sales,
          onTap: () => widget.onSelectTab(2),
        ),
        _BentoModule(
          title: 'Nhập kho NCC',
          subtitle: 'Phiếu nhập & đơn PO',
          badge: 'Nhập hàng',
          icon: Icons.local_shipping_rounded,
          category: _HomeCategory.inventory,
          onTap: () => _push(const PurchaseReceiptsScreen()),
        ),
        _BentoModule(
          title: 'Kiểm kê kho',
          subtitle: 'Đối soát tồn thực tế',
          badge: 'Audit',
          icon: Icons.fact_check_rounded,
          category: _HomeCategory.inventory,
          onTap: () => _push(
            const AuditsListScreen(),
            title: 'Kiểm kê kho',
          ),
        ),
        _BentoModule(
          title: 'Lô & Hủy hàng',
          subtitle: 'Theo dõi hạn FEFO',
          badge: 'FEFO',
          icon: Icons.qr_code_2_rounded,
          category: _HomeCategory.inventory,
          onTap: () => _push(
            const LotsAndScrapScreen(),
            title: 'Lô & Phiếu hủy',
          ),
        ),
        _BentoModule(
          title: 'Cảnh báo tồn/HSD',
          subtitle: 'Sắp hết & cận date',
          badge: 'Cảnh báo',
          icon: Icons.notifications_active_rounded,
          actionIcon: Icons.priority_high_rounded,
          category: _HomeCategory.inventory,
          onTap: () => _push(
            const AlertsScreen(),
            title: 'Cảnh báo kho',
          ),
        ),
        _BentoModule(
          title: 'AI Copilot',
          subtitle: 'Hỏi đáp số liệu tức thì',
          badge: 'AI',
          icon: Icons.auto_awesome_rounded,
          actionIcon: Icons.chat_bubble_outline_rounded,
          category: _HomeCategory.analytics,
          onTap: () => _push(const AiAdvisorScreen()),
        ),
        _BentoModule(
          title: 'Sổ quỹ & Ca trực',
          subtitle: 'Thu chi tiền mặt/NH',
          badge: 'Tài chính',
          icon: Icons.account_balance_wallet_rounded,
          category: _HomeCategory.analytics,
          onTap: () => _push(const CashbookScreen()),
        ),
        _BentoModule(
          title: 'Báo cáo & KPI',
          subtitle: 'Doanh thu & lợi nhuận',
          badge: 'KPI',
          icon: Icons.insights_rounded,
          category: _HomeCategory.analytics,
          onTap: () => _push(const KpiDashboardScreen()),
        ),
        _BentoModule(
          title: 'Khách hàng',
          subtitle: 'Lịch sử mua & tích lũy',
          badge: 'CRM',
          icon: Icons.people_alt_rounded,
          category: _HomeCategory.sales,
          onTap: () => _push(const CustomersScreen()),
        ),
        _BentoModule(
          title: 'Nhà cung cấp',
          subtitle: 'Đối tác & báo cáo cuối ngày',
          badge: 'NCC',
          icon: Icons.storefront_rounded,
          category: _HomeCategory.sales,
          onTap: () => _push(const SuppliersScreen()),
        ),
      ];

  List<_BentoModule> get _filteredModules {
    if (_selectedCategory == _HomeCategory.all) return _modules;
    return _modules.where((m) => m.category == _selectedCategory).toList();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _filteredModules;
    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Chào mừng trở lại,',
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.primary,
                            letterSpacing: -0.5,
                            height: 1.15,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.businessName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.muted,
                            letterSpacing: -0.3,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  SoftIconButton(
                    icon: Icons.menu_rounded,
                    tooltip: 'Menu nhanh & Tài khoản',
                    onTap: widget.onOpenMenu,
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 112,
              child: ListView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
                children: [
                  PastelCategoryTile(
                    label: 'Tất cả',
                    icon: Icons.apps_rounded,
                    selected: _selectedCategory == _HomeCategory.all,
                    tileColor: AppTheme.surface,
                    iconColor: AppTheme.accent,
                    onTap: () =>
                        setState(() => _selectedCategory = _HomeCategory.all),
                  ),
                  const SizedBox(width: 12),
                  PastelCategoryTile(
                    label: 'Bán hàng',
                    icon: Icons.shopping_bag_rounded,
                    selected: _selectedCategory == _HomeCategory.sales,
                    tileColor: AppTheme.surface,
                    iconColor: AppTheme.pastelCreamInk,
                    onTap: () =>
                        setState(() => _selectedCategory = _HomeCategory.sales),
                  ),
                  const SizedBox(width: 12),
                  PastelCategoryTile(
                    label: 'Kho vận',
                    icon: Icons.inventory_2_rounded,
                    selected: _selectedCategory == _HomeCategory.inventory,
                    tileColor: AppTheme.surface,
                    iconColor: AppTheme.pastelMintInk,
                    onTap: () => setState(
                        () => _selectedCategory = _HomeCategory.inventory),
                  ),
                  const SizedBox(width: 12),
                  PastelCategoryTile(
                    label: 'Tài chính',
                    icon: Icons.insights_rounded,
                    selected: _selectedCategory == _HomeCategory.analytics,
                    tileColor: AppTheme.surface,
                    iconColor: AppTheme.pastelLavenderInk,
                    onTap: () => setState(
                        () => _selectedCategory = _HomeCategory.analytics),
                  ),
                  const SizedBox(width: 12),
                  PastelCategoryTile(
                    label: 'Báo cáo',
                    icon: Icons.bar_chart_rounded,
                    tileColor: AppTheme.surface,
                    iconColor: AppTheme.pastelSkyInk,
                    onTap: () => _push(const ReportsScreen()),
                  ),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 112),
            sliver: SliverGrid(
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.94,
              ),
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  final mod = visible[index];
                  final palette = AppTheme.pastelTileAt(index);
                  return PastelBentoCard(
                    title: mod.title,
                    subtitle: mod.subtitle,
                    badgeText: mod.badge,
                    icon: mod.icon,
                    backgroundColor: palette.bg,
                    inkColor: palette.ink,
                    actionIcon: mod.actionIcon,
                    actionColor: AppTheme.accent,
                    onTap: mod.onTap,
                  );
                },
                childCount: visible.length,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
