import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/utils/image_url.dart';

/// Product thumbnail that always reserves its box, showing "Chưa có ảnh" when the product
/// has no image or the URL fails to load.
class ProductImageThumb extends StatelessWidget {
  const ProductImageThumb({super.key, this.imageUrl, this.size = 52});

  final String? imageUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final url = primaryImageUrl(imageUrl);
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: SizedBox(
        width: size,
        height: size,
        child: url == null
            ? _placeholder()
            : Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _placeholder(),
              ),
      ),
    );
  }

  Widget _placeholder() => Container(
        color: AppTheme.background,
        alignment: Alignment.center,
        child: Text(
          'Chưa có ảnh',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: size < 44 ? 7.5 : 8.5, color: AppTheme.subtle),
        ),
      );
}
