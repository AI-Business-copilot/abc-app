import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/lots/screens/lots_screen.dart';
import 'package:abc_app/features/scrap/screens/scrap_list_screen.dart';

/// F08 — the lots and the scrap orders, in two tabs.
class LotsAndScrapScreen extends StatefulWidget {
  const LotsAndScrapScreen({super.key, this.initialTab = 0, this.focusLotItemId});

  /// The sub-tab to open first: 0 = Lô hàng, 1 = Phiếu hủy. A notification picks it.
  final int initialTab;

  /// The lot a notification points at; the lots tree opens and marks it.
  final String? focusLotItemId;

  @override
  State<LotsAndScrapScreen> createState() => _LotsAndScrapScreenState();
}

class _LotsAndScrapScreenState extends State<LotsAndScrapScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController =
      TabController(length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));

  @override
  void didUpdateWidget(covariant LotsAndScrapScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // A new notice can ask for the other tab while this screen is already mounted.
    if (widget.initialTab != oldWidget.initialTab) {
      _tabController.index = widget.initialTab.clamp(0, 1);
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
            Container(
              color: AppTheme.surface,
              child: TabBar(
                controller: _tabController,
                labelColor: AppTheme.primary,
                unselectedLabelColor: AppTheme.muted,
                indicatorColor: AppTheme.primary,
                indicatorWeight: 2,
                labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                tabs: const [
                  Tab(text: 'Lô hàng'),
                  Tab(text: 'Phiếu hủy'),
                ],
              ),
            ),
            const Divider(height: 1, color: AppTheme.border),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  LotsScreen(focusLotItemId: widget.focusLotItemId),
                  const ScrapListScreen(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
