import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../models/receipt_evidence_photo.dart';

class ReceiptPhotoSource {
  ReceiptPhotoSource({ImagePicker? picker}) : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  Future<List<ReceiptEvidencePhoto>> pick({
    required bool camera,
    required int limit,
  }) async {
    if (limit < 1) {
      throw const FormatException(
        'Mỗi phiếu nhận được đính kèm tối đa 10 ảnh.',
      );
    }
    try {
      final List<XFile> files;
      if (camera) {
        final file = await _picker.pickImage(
          source: ImageSource.camera,
          preferredCameraDevice: CameraDevice.rear,
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 90,
          requestFullMetadata: false,
        );
        files = [?file];
      } else {
        files = await _picker.pickMultiImage(
          limit: limit,
          maxWidth: 2400,
          maxHeight: 2400,
          imageQuality: 90,
          requestFullMetadata: false,
        );
      }
      if (files.length > limit) {
        throw const FormatException(
          'Mỗi phiếu nhận được đính kèm tối đa 10 ảnh.',
        );
      }
      final photos = <ReceiptEvidencePhoto>[];
      for (final file in files) {
        if (await file.length() > maxReceiptPhotoBytes) {
          throw const FormatException(
            'Ảnh vượt 5 MB. Hãy chụp hoặc chọn ảnh nhỏ hơn.',
          );
        }
        photos.add(
          ReceiptEvidencePhoto.fromBytes(file.name, await file.readAsBytes()),
        );
      }
      return photos;
    } on PlatformException catch (error) {
      final denied =
          error.code.contains('denied') || error.code.contains('restricted');
      throw FormatException(
        denied
            ? 'Chưa có quyền máy ảnh hoặc thư viện ảnh. Hãy cấp quyền cho ABC trong cài đặt điện thoại.'
            : 'Không mở được máy ảnh hoặc thư viện ảnh. Vui lòng thử lại.',
      );
    }
  }
}
