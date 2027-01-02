import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';

/// Where the employee gets the code of the lot label.
enum LotLabelSource { camera, gallery }

/// Asks the employee whether to scan the lot label with the camera or pick a photo of it from
/// the gallery. Both paths end in the same barcode check against the lot of the scrap order.
Future<LotLabelSource?> showLotLabelSourceSheet(BuildContext context) {
  return showModalBottomSheet<LotLabelSource>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.qr_code_scanner_rounded),
            title: const Text('Quét tem lot (camera)'),
            onTap: () => Navigator.of(ctx).pop(LotLabelSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: const Text('Chọn ảnh tem từ thư viện'),
            onTap: () => Navigator.of(ctx).pop(LotLabelSource.gallery),
          ),
        ],
      ),
    ),
  );
}

/// Picks one photo from the gallery and decodes the QR/barcode on the lot label.
///
/// Throws a Vietnamese [FormatException] when the photo is invalid or has no readable barcode;
/// the caller shows that message the same way it shows a failed camera scan.
Future<String?> pickLotLabelQrFromGallery() async {
  final picker = ImagePicker();
  final photo = await picker.pickImage(
    source: ImageSource.gallery,
    imageQuality: 85,
    maxWidth: 1600,
  );
  if (photo == null) return null;

  final bytes = await File(photo.path).readAsBytes();
  if (!hasSupportedImageSignature(bytes) || bytes.length > maxScrapImageBytes) {
    throw FormatException('Ảnh không hợp lệ. Chỉ chấp nhận JPEG, PNG hoặc WebP dưới 5 MB.');
  }

  final controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    formats: const [BarcodeFormat.qrCode, BarcodeFormat.code128, BarcodeFormat.code39, BarcodeFormat.ean13],
  );
  try {
    final capture = await controller.analyzeImage(photo.path);
    for (final barcode in capture?.barcodes ?? const <Barcode>[]) {
      final code = barcode.rawValue?.trim();
      if (code != null && code.isNotEmpty) return code;
    }
    throw FormatException('Không đọc được mã tem trong ảnh. Vui lòng chọn ảnh rõ hơn hoặc quét bằng camera.');
  } finally {
    await controller.dispose();
  }
}
