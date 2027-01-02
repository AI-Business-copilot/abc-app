import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/alerts/models/alert_models.dart';
import 'package:abc_app/features/alerts/services/alerts_service.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/screens/lot_detail_screen.dart';

class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});

  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _alertsService = AlertsService();

  List<LotItem> _expiringLots = [];
  List<LowStockAlertItem> _lowStockItems = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadAlerts();
  }

  Future<void> _loadAlerts() async {
    setState(() {
      _isLoading = true;
    });

    final result = await _alertsService.getExpiringLots();
    final lowStock = await _alertsService.getLowStockItems();

    if (mounted) {
      setState(() {
        _expiringLots = result.lots;
        _lowStockItems = lowStock;
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            // Header Tabs dạng pill mềm
            PastelSegmentedTabBar(
              controller: _tabController,
              tabs: [
                'Hạn dùng (${_expiringLots.length})',
                'Tồn thấp (${_lowStockItems.length})',
              ],
            ),

            // Tab Views
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.accent),
                      ),
                    )
                  : RefreshIndicator(
                      color: AppTheme.primary,
                      onRefresh: _loadAlerts,
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _buildExpiringLotsTab(),
                          _buildLowStockTab(),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildExpiringLotsTab() {
    if (_expiringLots.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 40),
          EmptyStateView(
            title: 'Không có lô hàng cần xử lý',
            subtitle: 'Mọi lô hàng đều ở ngưỡng ngày an toàn',
            icon: Icons.task_alt_rounded,
            iconColor: AppTheme.success,
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _expiringLots.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final lot = _expiringLots[index];
        final isExpired = lot.daysUntilExpiry <= 0;

        return SoftSurfaceCard(
          elevated: true,
          color: isExpired ? AppTheme.pastelBlush : AppTheme.surface,
          borderColor: isExpired
              ? AppTheme.danger.withValues(alpha: 0.25)
              : AppTheme.border,
          padding: const EdgeInsets.all(14),
          onTap: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => LotDetailScreen(lotItem: lot)),
            );
            _loadAlerts();
          },
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isExpired ? Colors.white.withValues(alpha: 0.85) : AppTheme.pastelCream,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isExpired ? Icons.warning_amber_rounded : Icons.schedule_rounded,
                  size: 20,
                  color: isExpired ? AppTheme.danger : AppTheme.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      lot.variant.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Lô: ${lot.lotNumber} • SKU: ${lot.variant.sku}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 6),
                    StatusBadge(
                      label: 'HSD: ${formatDay(lot.expirationDate)} • '
                          '${isExpired ? "Quá hạn ${-lot.daysUntilExpiry} ngày" : "Còn ${lot.daysUntilExpiry} ngày"}',
                      color: isExpired ? AppTheme.danger : AppTheme.warning,
                      background: isExpired
                          ? Colors.white.withValues(alpha: 0.8)
                          : AppTheme.warningBg,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'SL: ${lot.totalStock}',
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLowStockTab() {
    if (_lowStockItems.isEmpty) {
      return ListView(
        children: const [
          SizedBox(height: 40),
          EmptyStateView(
            title: 'Tồn kho an toàn',
            subtitle: 'Không có sản phẩm nào chạm ngưỡng tối thiểu',
            icon: Icons.task_alt_rounded,
            iconColor: AppTheme.success,
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: _lowStockItems.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final item = _lowStockItems[index];
        final isOut = item.currentStock == 0;

        return SoftSurfaceCard(
          elevated: true,
          color: isOut ? AppTheme.pastelBlush : AppTheme.surface,
          borderColor: isOut ? AppTheme.danger.withValues(alpha: 0.25) : AppTheme.border,
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: isOut ? Colors.white.withValues(alpha: 0.85) : AppTheme.pastelCream,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isOut ? Icons.inventory_2_outlined : Icons.trending_down_rounded,
                  size: 20,
                  color: isOut ? AppTheme.danger : AppTheme.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Biến thể: ${item.variantTitle} • SKU: ${item.sku}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${item.currentStock}',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: isOut ? AppTheme.danger : AppTheme.warning,
                    ),
                  ),
                  StatusBadge(
                    label: isOut ? 'Hết hàng' : 'Tồn thấp',
                    color: isOut ? AppTheme.danger : AppTheme.warning,
                    background: isOut ? Colors.white.withValues(alpha: 0.85) : AppTheme.warningBg,
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
