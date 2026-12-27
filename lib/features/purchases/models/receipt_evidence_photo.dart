import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../../commerce/models/commerce_models.dart';

const maxReceiptPhotos = 10;
const maxReceiptPhotoBytes = 5 * 1024 * 1024;

/// Keep the reviewed bytes in memory: a temporary camera file can change or disappear.
class ReceiptEvidencePhoto {
  ReceiptEvidencePhoto._(this.name, this.bytes, this.mimeType, this.digest);

  factory ReceiptEvidencePhoto.fromBytes(String name, Uint8List input) {
    if (input.isEmpty || input.length > maxReceiptPhotoBytes) {
      throw const FormatException(
        'Mỗi ảnh giao nhận phải nhỏ hơn hoặc bằng 5 MB.',
      );
    }
    final bytes = Uint8List.fromList(input).asUnmodifiableView();
    final mimeType = _imageType(bytes);
    if (mimeType == null) {
      throw const FormatException(
        'Chỉ nhận ảnh JPG, PNG hoặc WebP. Hãy chọn ảnh khác.',
      );
    }
    final trimmed = name.trim();
    final filename = trimmed.isEmpty ? 'anh-giao-nhan' : trimmed;
    return ReceiptEvidencePhoto._(
      String.fromCharCodes(filename.runes.take(70)),
      bytes,
      mimeType,
      sha256.convert(bytes).toString(),
    );
  }

  final String name, mimeType, digest;
  final Uint8List bytes;
  Json get manifest => {'name': name, 'size': bytes.length, 'sha256': digest};
}

String? _imageType(Uint8List bytes) {
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff) {
    return 'image/jpeg';
  }
  const png = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
  if (bytes.length >= 8 &&
      Iterable.generate(8).every((i) => bytes[i] == png[i])) {
    return 'image/png';
  }
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP') {
    return 'image/webp';
  }
  return null;
}
