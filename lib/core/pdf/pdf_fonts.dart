import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/widgets.dart' as pw;

/// The bundled Noto Sans faces, used by every PDF the app builds.
///
/// Noto Sans covers the Vietnamese diacritics. Without it they print as empty boxes, and the
/// font is bundled so a document also renders without a network connection.
class PdfFonts {
  static pw.Font? _regular;
  static pw.Font? _bold;

  /// The regular face.
  static pw.Font get regular => _regular!;

  /// The bold face.
  static pw.Font get bold => _bold!;

  /// Loads the faces from the app assets. The PDF is built offline, so the fonts cannot be
  /// fetched from the network.
  static Future<void> load() async {
    if (_regular != null && _bold != null) return;
    final regular = await rootBundle.load('assets/fonts/NotoSans-Regular.ttf');
    final bold = await rootBundle.load('assets/fonts/NotoSans-Bold.ttf');
    _regular = pw.Font.ttf(regular);
    _bold = pw.Font.ttf(bold);
  }

  /// The theme that uses the bundled faces for every weight.
  static pw.ThemeData get theme => pw.ThemeData.withFont(
    base: regular,
    bold: bold,
    // There is no italic cut in the bundled fonts, so the regular face stands in for it.
    // Without this entry an italic cell cannot resolve its font.
    italic: regular,
  );
}
