import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/home/home_dashboard_tab.dart';
import 'package:abc_app/features/management/screens/management_hub_screen.dart';

void main() {
  testWidgets('HomeDashboardTab renders pastel Bento grid and filters categories',
      (tester) async {
    var tappedTab = -1;
    var openedMenu = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          backgroundColor: AppTheme.background,
          body: HomeDashboardTab(
            businessName: 'Cửa hàng Hoa Hồng',
            onOpenMenu: () => openedMenu = true,
            onSelectTab: (idx) => tappedTab = idx,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Chào mừng trở lại,'), findsOneWidget);
    expect(find.text('Cửa hàng Hoa Hồng'), findsOneWidget);
    expect(find.byType(PastelCategoryTile), findsWidgets);
    expect(find.byType(PastelBentoCard), findsWidgets);

    // Chạm nút menu góc trên phải
    await tester.tap(find.byType(SoftIconButton));
    await tester.pump();
    expect(openedMenu, isTrue);

    // Lọc theo danh mục "Tài chính"
    await tester.tap(find.text('Tài chính'));
    await tester.pumpAndSettle();
    expect(find.text('Sổ quỹ & Ca trực'), findsOneWidget);
    expect(find.text('Báo cáo & KPI'), findsNothing);

    // Quay lại "Tất cả" và chạm thẻ "Sản phẩm & Biến thể" để chuyển tab 1
    await tester.tap(find.text('Tất cả'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sản phẩm & Biến thể'));
    await tester.pump();
    expect(tappedTab, 1);
  });

  testWidgets('ManagementHubScreen renders pastel Bento tiles without overflow',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 892));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: const ManagementHubScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Quản lý'), findsOneWidget);
    expect(find.text('Khách hàng'), findsOneWidget);
    expect(find.text('Nhà cung cấp'), findsOneWidget);
    expect(find.text('Sổ quỹ'), findsOneWidget);
    expect(find.text('Báo cáo'), findsOneWidget);
    expect(find.text('KPI tổng hợp'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
