import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/alerts/screens/alerts_screen.dart';
import 'package:abc_app/features/audits/screens/audit_create_screen.dart';
import 'package:abc_app/features/audits/screens/audits_list_screen.dart';
import 'package:abc_app/features/auth/screens/login_screen.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/auth/widgets/abc_logo.dart';
import 'package:abc_app/features/home/home_dashboard_tab.dart';
import 'package:abc_app/features/invoices/screens/invoices_screen.dart';
import 'package:abc_app/features/lots/screens/lots_and_scrap_screen.dart';
import 'package:abc_app/features/management/screens/management_hub_screen.dart';
import 'package:abc_app/features/products/screens/add_product_screen.dart';
import 'package:abc_app/features/products/screens/barcode_scanner_screen.dart';
import 'package:abc_app/features/products/screens/product_catalog_tab.dart';
import 'package:abc_app/features/inventory/inventory_navigation.dart';
import 'package:abc_app/features/notifications/notifications_screen.dart';
import 'package:abc_app/features/purchases/screens/create_purchase_order_screen.dart';
import 'package:abc_app/features/purchases/screens/purchase_receipts_screen.dart';
import 'package:abc_app/features/purchases/screens/purchases_screen.dart';
import 'package:abc_app/features/sales/screens/sales_screen.dart';
import 'package:abc_app/features/settings/screens/server_settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;
  String _businessName = 'Cửa hàng';
  final _authService = AuthService();

  /// Lô / tab mà thông báo yêu cầu mở trong Lô & Hủy hàng (từ dev F07/F08).
  String? _lotsFocusId;
  int _lotsTabIndex = 0;

  @override
  void initState() {
    super.initState();
    _loadBusinessInfo();
  }

  Future<void> _loadBusinessInfo() async {
    final name = await AuthService.getActiveBusinessName();
    if (name != null && mounted) {
      setState(() {
        _businessName = name;
      });
    }
  }

  /// Xử lý liên kết kho từ hộp thở thông báo: mở đúng màn hình đếm/hủy/lô.
  Future<void> _openInventoryTarget(InventoryTarget target) async {
    if (target.auditId != null || target.scrapId != null) {
      await target.open(context);
      return;
    }
    setState(() {
      _lotsFocusId = target.lotsFocusId;
      _lotsTabIndex = 0;
    });
    _pushScreen(
      LotsAndScrapScreen(
        initialTab: _lotsTabIndex,
        focusLotItemId: _lotsFocusId,
      ),
      title: 'Lô & Phiếu hủy',
    );
  }

  Future<void> _handleSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đăng xuất'),
        content: const Text(
          'Bạn có chắc chắn muốn đăng xuất khỏi tài khoản này?',
          style: TextStyle(color: AppTheme.muted, fontSize: 13.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy', style: TextStyle(color: AppTheme.muted)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accent,
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            ),
            child: const Text('Đăng xuất'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _authService.signOut();
      if (!mounted) return;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  void _pushScreen(Widget screen, {String? title}) {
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

  void _openQuickMenu() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // Logo ABC đồng bộ 1:1 với màn hình đăng nhập (có tagline, không ép vào ô vuông)
              const Center(child: AbcLogo(size: 34)),
              const SizedBox(height: 14),
              Text(
                _businessName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              const Text(
                'Không gian vận hành ABC Mobile',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: AppTheme.muted),
              ),
              const SizedBox(height: 18),
              _MenuTile(
                icon: Icons.local_shipping_outlined,
                bg: AppTheme.pastelMint,
                ink: AppTheme.pastelMintInk,
                title: 'Đặt hàng & Nhập kho NCC',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(const PurchaseReceiptsScreen());
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.fact_check_outlined,
                bg: AppTheme.pastelCream,
                ink: AppTheme.pastelCreamInk,
                title: 'Kiểm kê kho',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(
                    const AuditsListScreen(),
                    title: 'Kiểm kê kho',
                  );
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.qr_code_2_rounded,
                bg: AppTheme.pastelLavender,
                ink: AppTheme.pastelLavenderInk,
                title: 'Lô hàng & Phiếu hủy (FEFO)',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(
                    const LotsAndScrapScreen(),
                    title: 'Lô & Phiếu hủy',
                  );
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.notifications_none_rounded,
                bg: AppTheme.pastelSky,
                ink: AppTheme.pastelSkyInk,
                title: 'Cảnh báo hạn dùng & tồn thấp',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(
                    const AlertsScreen(),
                    title: 'Cảnh báo kho',
                  );
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.shopping_cart_outlined,
                bg: AppTheme.pastelBlush,
                ink: AppTheme.pastelBlushInk,
                title: 'Mua hàng & Thanh toán NCC',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(const PurchasesScreen(), title: 'Mua hàng');
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.point_of_sale_outlined,
                bg: AppTheme.pastelMint,
                ink: AppTheme.pastelMintInk,
                title: 'Bán hàng tại quầy',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(const SalesScreen(), title: 'Bán hàng');
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.mark_email_unread_outlined,
                bg: AppTheme.pastelSky,
                ink: AppTheme.pastelSkyInk,
                title: 'Hộp thông báo',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(
                    NotificationsScreen(onOpen: _openInventoryTarget),
                    title: 'Thông báo',
                  );
                },
              ),
              const SizedBox(height: 8),
              _MenuTile(
                icon: Icons.settings_outlined,
                bg: AppTheme.surface,
                ink: AppTheme.muted,
                title: 'Cài đặt máy chủ',
                onTap: () {
                  Navigator.pop(ctx);
                  _pushScreen(const ServerSettingsScreen(), title: 'Cài đặt máy chủ');
                },
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _handleSignOut();
                },
                icon: const Icon(Icons.logout_rounded, size: 18, color: AppTheme.accent),
                label: const Text(
                  'Đăng xuất tài khoản',
                  style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w700),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: AppTheme.accent.withValues(alpha: 0.28)),
                  backgroundColor: AppTheme.accentBg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openCenterQuickActions() {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.border,
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Thao tác nhanh',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Chọn nhanh nghiệp vụ kho, quét mã hoặc kiểm kê',
                style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
              ),
              const SizedBox(height: 16),
              GridView.count(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 2.35,
                children: [
                  _QuickActionPill(
                    icon: Icons.qr_code_scanner_rounded,
                    label: 'Quét mã vạch',
                    bg: AppTheme.pastelCream,
                    ink: AppTheme.pastelCreamInk,
                    onTap: () async {
                      Navigator.pop(ctx);
                      final code = await Navigator.of(context).push<String>(
                        MaterialPageRoute(
                          builder: (_) => const BarcodeScannerScreen(),
                        ),
                      );
                      if (!mounted || code == null || code.isEmpty) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Đã quét mã: $code')),
                      );
                    },
                  ),
                  _QuickActionPill(
                    icon: Icons.add_box_outlined,
                    label: 'Thêm sản phẩm',
                    bg: AppTheme.pastelSky,
                    ink: AppTheme.pastelSkyInk,
                    onTap: () {
                      Navigator.pop(ctx);
                      _pushScreen(const AddProductScreen());
                    },
                  ),
                  _QuickActionPill(
                    icon: Icons.local_shipping_outlined,
                    label: 'Tạo đơn đặt NCC',
                    bg: AppTheme.pastelBlush,
                    ink: AppTheme.pastelBlushInk,
                    onTap: () {
                      Navigator.pop(ctx);
                      _pushScreen(const CreatePurchaseOrderScreen());
                    },
                  ),
                  _QuickActionPill(
                    icon: Icons.fact_check_outlined,
                    label: 'Tạo kiểm kê',
                    bg: AppTheme.pastelMint,
                    ink: AppTheme.pastelMintInk,
                    onTap: () {
                      Navigator.pop(ctx);
                      _pushScreen(const AuditCreateScreen());
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_currentIndex) {
      case 0:
        return HomeDashboardTab(
          businessName: _businessName,
          onOpenMenu: _openQuickMenu,
          onSelectTab: (idx) => setState(() => _currentIndex = idx),
        );
      case 1:
        return const ProductCatalogTab();
      case 2:
        return const InvoicesScreen();
      default:
        return const ManagementHubScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      extendBody: true,
      body: _buildBody(),
      floatingActionButton: Container(
        width: 58,
        height: 58,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: AppTheme.coralShadow,
        ),
        child: FloatingActionButton(
          heroTag: 'home_center_fab',
          onPressed: _openCenterQuickActions,
          backgroundColor: AppTheme.accent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const CircleBorder(),
          tooltip: 'Thao tác nhanh',
          child: const Icon(Icons.search_rounded, size: 26),
        ),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,
      bottomNavigationBar: _PastelFloatingBottomBar(
        currentIndex: _currentIndex,
        onTap: (idx) => setState(() => _currentIndex = idx),
      ),
    );
  }
}

class _PastelFloatingBottomBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const _PastelFloatingBottomBar({
    required this.currentIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Container(
      height: 68 + bottomInset,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: AppTheme.barShadow,
      ),
      child: Row(
        children: [
          _NavIconSlot(
            selected: currentIndex == 0,
            icon: Icons.home_outlined,
            activeIcon: Icons.home_rounded,
            tooltip: 'Tổng quan',
            onTap: () => onTap(0),
          ),
          _NavIconSlot(
            selected: currentIndex == 1,
            icon: Icons.inventory_2_outlined,
            activeIcon: Icons.inventory_2_rounded,
            tooltip: 'Sản phẩm',
            onTap: () => onTap(1),
          ),
          const SizedBox(width: 72), // Chừa khoảng trống cho nút Coral ở giữa
          _NavIconSlot(
            selected: currentIndex == 2,
            icon: Icons.receipt_long_outlined,
            activeIcon: Icons.receipt_long_rounded,
            tooltip: 'Hóa đơn',
            onTap: () => onTap(2),
          ),
          _NavIconSlot(
            selected: currentIndex == 3,
            icon: Icons.grid_view_outlined,
            activeIcon: Icons.grid_view_rounded,
            tooltip: 'Quản lý',
            onTap: () => onTap(3),
          ),
        ],
      ),
    );
  }
}

class _NavIconSlot extends StatelessWidget {
  final bool selected;
  final IconData icon;
  final IconData activeIcon;
  final String tooltip;
  final VoidCallback onTap;

  const _NavIconSlot({
    required this.selected,
    required this.icon,
    required this.activeIcon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 44,
              height: 40,
              decoration: BoxDecoration(
                color: selected ? AppTheme.pastelMint : Colors.transparent,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                selected ? activeIcon : icon,
                size: 22,
                color: selected ? AppTheme.pastelMintInk : AppTheme.subtle,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final IconData icon;
  final Color bg;
  final Color ink;
  final String title;
  final VoidCallback onTap;

  const _MenuTile({
    required this.icon,
    required this.bg,
    required this.ink,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SoftSurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      radius: 16,
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: ink),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: AppTheme.primary,
              ),
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppTheme.subtle, size: 20),
        ],
      ),
    );
  }
}

class _QuickActionPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color bg;
  final Color ink;
  final VoidCallback onTap;

  const _QuickActionPill({
    required this.icon,
    required this.label,
    required this.bg,
    required this.ink,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: ink),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primary,
                    height: 1.2,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
