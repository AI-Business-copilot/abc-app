import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/core/theme/app_theme.dart';

void main() {
  testWidgets('Extended FAB không bị ép CircleBorder làm cụt chữ nhãn',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {},
            icon: const Icon(Icons.print_rounded),
            label: const Text('In phiếu'),
          ),
        ),
      ),
    );

    final fab = tester.widget<FloatingActionButton>(
      find.byType(FloatingActionButton),
    );
    // Để null thì extended FAB tự lấy StadiumBorder; nếu theme ép CircleBorder
    // thì nhãn bị cắt mất chữ (lỗi từng gặp ở nút In phiếu / Thêm nhà cung cấp).
    expect(fab.shape, isNull);
    expect(find.text('In phiếu'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
