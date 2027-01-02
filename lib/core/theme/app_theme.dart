import 'package:material_ui/material_ui.dart';

/// Hệ thống design token theo ngôn ngữ Pastel & Coral Minimalist.
///
/// Toàn bộ màu nền, màu điểm nhấn coral, 4 tông pastel thẻ và độ bo góc/đổ bóng
/// dùng chung trên toàn app (trừ các màn xác thực giữ nguyên thiết kế riêng).
class AppTheme {
  // --- Bảng màu nền & chữ ---
  static const Color primary = Color(0xFF1F242D); // Charcoal ink đậm cho tiêu đề
  static const Color accent = Color(0xFFEA3A2C); // Coral Red chủ đạo (CTA, FAB, dot)
  static const Color accentDark = Color(0xFFD32B1E);
  static const Color accentBg = Color(0xFFFDECEB); // Blush tint nhẹ cho badge/pill

  static const Color surface = Color(0xFFFFFFFF); // Thẻ, bottom bar, nút nổi
  static const Color background = Color(0xFFFAFAFC); // Nền gallery trắng ấm sạch
  static const Color surfaceMuted = Color(0xFFF3F4F8); // Nền pill/track phụ
  static const Color border = Color(0xFFECEEF3); // Viền hairline siêu nhẹ
  static const Color muted = Color(0xFF7A828E); // Phụ đề, label phụ
  static const Color subtle = Color(0xFFA0A7B4); // Gợi ý, placeholder

  // --- 4 tông Pastel chữ ký cho Bento Grid / Category Tile ---
  static const Color pastelMint = Color(0xFFDCF3EC);
  static const Color pastelMintInk = Color(0xFF127559);
  static const Color pastelCream = Color(0xFFFBF1D5);
  static const Color pastelCreamInk = Color(0xFF8F5C00);
  static const Color pastelLavender = Color(0xFFE8E1F7);
  static const Color pastelLavenderInk = Color(0xFF5A3AA4);
  static const Color pastelSky = Color(0xFFD5EEFA);
  static const Color pastelSkyInk = Color(0xFF0E648F);
  static const Color pastelBlush = Color(0xFFFCEAE8);
  static const Color pastelBlushInk = Color(0xFFBA281D);

  // --- Màu trạng thái ngữ nghĩa ---
  static const Color success = Color(0xFF0E8A62);
  static const Color successBg = Color(0xFFDCF3EC);
  static const Color warning = Color(0xFFB86B00);
  static const Color warningBg = Color(0xFFFBF1D5);
  static const Color danger = Color(0xFFEA3A2C);
  static const Color dangerBg = Color(0xFFFDECEB);

  // --- Bo góc & Bóng đổ chuẩn ---
  static const double radiusCard = 20.0;
  static const double radiusBento = 22.0;
  static const double radiusSquircle = 16.0;
  static const double radiusPill = 999.0;

  static const List<BoxShadow> softShadow = [
    BoxShadow(
      color: Color(0x0A1F242D),
      blurRadius: 18,
      offset: Offset(0, 6),
    ),
  ];

  static const List<BoxShadow> barShadow = [
    BoxShadow(
      color: Color(0x0F1F242D),
      blurRadius: 24,
      offset: Offset(0, -4),
    ),
  ];

  static const List<BoxShadow> coralShadow = [
    BoxShadow(
      color: Color(0x45EA3A2C),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
  ];

  /// Trả về cặp `(màu nền pastel, màu nhấn/icon)` xoay vòng 4 tông đặc trưng.
  static ({Color bg, Color ink}) pastelTileAt(int index) {
    switch (index % 4) {
      case 0:
        return (bg: pastelMint, ink: pastelMintInk);
      case 1:
        return (bg: pastelCream, ink: pastelCreamInk);
      case 2:
        return (bg: pastelLavender, ink: pastelLavenderInk);
      default:
        return (bg: pastelSky, ink: pastelSkyInk);
    }
  }

  static ThemeData get lightTheme {
    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: background,
      colorScheme: const ColorScheme.light(
        primary: accent,
        onPrimary: Colors.white,
        secondary: pastelMintInk,
        surface: surface,
        onSurface: primary,
        error: danger,
      ),
      fontFamily: 'Roboto',
      dividerTheme: const DividerThemeData(
        color: border,
        thickness: 1,
        space: 1,
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        titleTextStyle: TextStyle(
          color: primary,
          fontSize: 16.5,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        iconTheme: IconThemeData(color: primary, size: 21),
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radiusCard),
          side: const BorderSide(color: border),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: primary,
        textColor: primary,
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        hintStyle: const TextStyle(color: subtle, fontSize: 13.5),
        labelStyle: const TextStyle(color: muted, fontSize: 13),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSquircle),
          borderSide: const BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSquircle),
          borderSide: const BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSquircle),
          borderSide: const BorderSide(color: accent, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(radiusSquircle),
          borderSide: const BorderSide(color: danger),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 20),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: accent,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          backgroundColor: surface,
          side: const BorderSide(color: border),
          shape: const StadiumBorder(),
          padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 18),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          shape: const StadiumBorder(),
          textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        ),
      ),
      // Không ép CircleBorder ở theme: nó ghi đè StadiumBorder mặc định của
      // FloatingActionButton.extended và làm cụt chữ nhãn (In phiếu, Thêm NCC...).
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: accent,
        foregroundColor: Colors.white,
        elevation: 4,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: accent,
        unselectedLabelColor: muted,
        indicatorColor: accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: border,
        labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
        unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w500, fontSize: 13.5),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        titleTextStyle: const TextStyle(
          color: primary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: primary,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}
