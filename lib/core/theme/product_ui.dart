import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';

/// Ngôn ngữ thị giác của khối Hàng hóa / POS, đồng bộ với hệ thống Pastel & Coral.
class ProductUi {
  static const Color bg = AppTheme.background;
  static const Color card = AppTheme.surface;
  static const Color cardBorder = AppTheme.border;
  static const Color line = AppTheme.border;
  static const Color ink = AppTheme.primary;
  static const Color sub = AppTheme.muted;
  static const Color primary = AppTheme.accent;
  static const Color warn = AppTheme.warning;
  static const Color danger = AppTheme.danger;
  static const Color button = AppTheme.accent;
  static const Color green = AppTheme.success;
  static const Color outPillBg = AppTheme.accentBg;
  static const Color tile = AppTheme.surfaceMuted;

  static const Color formBg = AppTheme.background;
  static const Color fieldBg = AppTheme.surface;
  static const Color fieldBorder = AppTheme.border;
  static const Color softLine = AppTheme.border;
  static const Color roseTile = AppTheme.pastelBlush;
  static const Color greenTile = AppTheme.pastelMint;
  static const Color peachTile = AppTheme.pastelCream;
  static const Color peachInk = AppTheme.pastelCreamInk;

  static const Color label = AppTheme.primary;

  /// Font sans-serif hiện đại đồng bộ toàn ứng dụng.
  static const String font = 'Roboto';

  static TextStyle t(
    double size,
    FontWeight weight,
    Color color, {
    double? spacing,
    double? height,
  }) =>
      TextStyle(
        fontFamily: font,
        fontSize: size,
        fontWeight: weight,
        color: color,
        letterSpacing: spacing,
        height: height,
      );
}
