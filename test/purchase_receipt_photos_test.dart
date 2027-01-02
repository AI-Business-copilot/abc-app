import 'dart:convert';
import 'package:abc_app/core/widgets/image_viewer.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/widgets/shift_panel.dart';
import 'package:abc_app/features/purchases/models/receipt_evidence_photo.dart';
import 'package:abc_app/features/purchases/screens/receive_order_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:abc_app/features/purchases/services/receipt_photo_source.dart';
import 'package:abc_app/features/purchases/widgets/receipt_photos.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'commerce_test.dart' as fixtures;

Uint8List pngBytes() => base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGP4z8AAAAMBAQDJ/pLvAAAAAElFTkSuQmCC',
);
ReceiptEvidencePhoto photo() =>
    ReceiptEvidencePhoto.fromBytes('phieu-giao.png', pngBytes());

class FakePicker extends ImagePicker {
  List<XFile> images = [];
  ImageSource? source;
  CameraDevice? device;
  int? galleryLimit;
  bool denied = false;
  @override
  Future<XFile?> pickImage({
    required ImageSource source,
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    CameraDevice preferredCameraDevice = CameraDevice.rear,
    bool requestFullMetadata = true,
  }) async {
    this.source = source;
    device = preferredCameraDevice;
    if (denied) throw PlatformException(code: 'camera_access_denied');
    return images.isEmpty ? null : images.first;
  }

  @override
  Future<List<XFile>> pickMultiImage({
    double? maxWidth,
    double? maxHeight,
    int? imageQuality,
    int? limit,
    bool requestFullMetadata = true,
  }) async {
    galleryLimit = limit;
    return images;
  }
}

class PhotoApi extends fixtures.FakePurchases {
  List<ReceiptEvidencePhoto>? confirmedPhotos;
  int photoReads = 0;
  Json gallery = {'items': <Json>[]};
  @override
  Future<Json?> shift(String domain) async => {'id': 'shift'};
  @override
  Future<Json> confirmReceipt(
    String id,
    String token, {
    List<ReceiptEvidencePhoto> photos = const [],
  }) async {
    confirmCalls++;
    confirmedPhotos = photos;
    return {'id': 'receipt'};
  }

  @override
  Future<Json> receiptPhotos(String id) async {
    photoReads++;
    return gallery;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(fixtures.session);

  test(
    'photo bytes are immutable and their SHA-256 matches the backend manifest',
    () {
      final input = pngBytes(),
          evidence = ReceiptEvidencePhoto.fromBytes('phieu-giao.png', input);
      input[0] = 0;
      expect(evidence.bytes[0], 137);
      expect(() => evidence.bytes[0] = 0, throwsUnsupportedError);
      expect(evidence.manifest, {
        'name': 'phieu-giao.png',
        'size': 69,
        'sha256':
            'b1ff9c8ea3a780bad09b346c423d2d0e46815926879b18e841d928376a946640',
      });
    },
  );

  test(
    'file validation uses real signatures and rejects empty, oversized or disguised files',
    () {
      for (final bytes in [
        Uint8List(0),
        Uint8List(maxReceiptPhotoBytes + 1),
        Uint8List.fromList(utf8.encode('<svg>not a photo</svg>')),
      ]) {
        expect(
          () => ReceiptEvidencePhoto.fromBytes('fake.jpg', bytes),
          throwsFormatException,
        );
      }
      expect(photo().mimeType, 'image/png');
    },
  );

  test(
    'camera uses the rear camera, cancellation is harmless and gallery respects the remaining count',
    () async {
      final picker = FakePicker(),
          source = ReceiptPhotoSource(picker: FakePicker());
      expect(await source.pick(camera: true, limit: 10), isEmpty);
      picker.images = [XFile.fromData(pngBytes(), name: 'paper.png')];
      final actual = ReceiptPhotoSource(picker: picker);
      expect(
        (await actual.pick(camera: true, limit: 10)).single.mimeType,
        'image/png',
      );
      expect(picker.source, ImageSource.camera);
      expect(picker.device, CameraDevice.rear);
      await actual.pick(camera: false, limit: 1);
      expect(picker.galleryLimit, 1);
      picker.images.add(XFile.fromData(pngBytes(), name: 'box.png'));
      await expectLater(
        actual.pick(camera: false, limit: 1),
        throwsFormatException,
      );
      picker.denied = true;
      await expectLater(
        actual.pick(camera: true, limit: 10),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'permission help',
            contains('cấp quyền'),
          ),
        ),
      );
    },
  );

  test(
    'multipart confirmation overrides the default JSON content type and sends repeated files fields',
    () async {
      final adapter = fixtures.RecordingAdapter();
      final dio = Dio(
        BaseOptions(
          baseUrl: 'http://localhost/api',
          contentType: 'application/json',
        ),
      )..httpClientAdapter = adapter;
      final api = PurchasesService(dio: dio);
      await api.confirmReceipt(
        'po',
        'signed-token',
        photos: [photo(), photo()],
      );
      final request = adapter.requests.single, form = request.data as FormData;
      expect(request.path, '/purchases/orders/po/receipt-drafts/confirm');
      expect(request.contentType, startsWith('multipart/form-data; boundary='));
      expect(form.fields.single.key, 'draftToken');
      expect(form.fields.single.value, 'signed-token');
      expect(form.files.map((entry) => entry.key), ['files', 'files']);
      expect(form.files.first.value.contentType.toString(), 'image/png');
      expect(form.files.first.value.length, pngBytes().length);
      await api.receiptPhotos('receipt');
      expect(adapter.requests.last.path, '/purchases/receipts/receipt/photos');
    },
  );

  testWidgets(
    'photo-only receiving previews the signed manifest, preserves photos on back and sends exact bytes',
    (tester) async {
      final api = PhotoApi(),
          picker = FakePicker()
            ..images = [XFile.fromData(pngBytes(), name: 'paper.png')];
      await fixtures.showScreen(
        tester,
        ReceiveOrderScreen(
          api: api,
          order: fixtures.purchaseOrder(),
          photoSource: ReceiptPhotoSource(picker: picker),
        ),
      );
      await fixtures.tapVisible(tester, find.text('Chụp ảnh'));
      expect(find.text('Ảnh giao nhận (1/10)'), findsOneWidget);
      await fixtures.tapVisible(tester, find.text('Điền đủ phần còn thiếu'));
      await fixtures.tapVisible(tester, find.text('Xem trước phiếu nhận'));
      expect(api.previewPayload!['deliveryReference'], isNull);
      expect(
        records(api.previewPayload!['photoManifest']).single['sha256'],
        photo().digest,
      );
      expect(api.confirmCalls, 0);
      await fixtures.tapVisible(tester, find.text('Quay lại kiểm đếm'));
      expect(find.text('Ảnh giao nhận (1/10)'), findsOneWidget);
      await fixtures.tapVisible(tester, find.text('Xem trước phiếu nhận'));
      await fixtures.tapVisible(tester, find.text('Xác nhận nhập kho'));
      expect(api.confirmCalls, 1);
      expect(api.confirmedPhotos!.single.bytes, orderedEquals(pngBytes()));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('removing the last photo requires another photo or a reference', (
    tester,
  ) async {
    final api = PhotoApi(),
        picker = FakePicker()
          ..images = [XFile.fromData(pngBytes(), name: 'box.png')];
    await fixtures.showScreen(
      tester,
      ReceiveOrderScreen(
        api: api,
        order: fixtures.purchaseOrder(),
        photoSource: ReceiptPhotoSource(picker: picker),
      ),
    );
    await fixtures.tapVisible(tester, find.text('Chọn ảnh'));
    await fixtures.tapVisible(tester, find.byTooltip('Bỏ ảnh 1'));
    await fixtures.tapVisible(tester, find.text('Điền đủ phần còn thiếu'));
    await fixtures.tapVisible(tester, find.text('Xem trước phiếu nhận'));
    expect(api.previewPayload, isNull);
    tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position
        .jumpTo(0);
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Đính kèm ảnh giao nhận hoặc nhập mã phiếu'),
      findsOneWidget,
    );
  });

  testWidgets(
    'unlimited payment policy allows owner and staff to receive before paying',
    (tester) async {
      final api = PhotoApi();
      final order = {
        ...fixtures.purchaseOrder(),
        'paymentPolicy': 'FULL_ON_RECEIPT',
      };
      await fixtures.showScreen(
        tester,
        ReceiveOrderScreen(api: api, order: order),
      );
      expect(find.widgetWithText(TextFormField, 'Trả NCC ngay'), findsOneWidget);
      expect(find.byType(ShiftPanel), findsNothing);
      final delivery = find.widgetWithText(TextFormField, 'Mã phiếu giao hàng / Người giao');
      await tester.ensureVisible(delivery);
      await tester.enterText(
        delivery,
        'PG-1',
      );
      await fixtures.tapVisible(tester, find.text('Điền đủ phần còn thiếu'));
      await fixtures.tapVisible(tester, find.text('Xem trước phiếu nhận'));
      expect(api.previewPayload!['paidAmount'], '0.00');
      expect(api.confirmCalls, 0);
      await fixtures.tapVisible(tester, find.text('Quay lại kiểm đếm'));
      final paid = find.widgetWithText(TextFormField, 'Trả NCC ngay');
      await tester.ensureVisible(paid);
      await tester.enterText(paid, '0.50');
      await tester.pumpAndSettle();
      expect(find.byType(ShiftPanel), findsOneWidget);
      await fixtures.tapVisible(tester, find.text('Xem trước phiếu nhận'));
      expect(api.previewPayload!['paidAmount'], '0.50');
      await tester.pumpWidget(const SizedBox());
      await AuthService.saveActiveBusiness(
        'business-1',
        'Shop',
        role: 'STAFF',
        userId: 'user-1',
        permissions: fixtures.permissions.where((code) => code != 'finance.read').toList(),
      );
      final staffApi = PhotoApi();
      await fixtures.showScreen(
        tester,
        ReceiveOrderScreen(api: staffApi, order: order),
      );
      expect(find.widgetWithText(TextFormField, 'Trả NCC ngay'), findsNothing);
      expect(find.text('Chụp ảnh'), findsOneWidget);
      expect(find.byType(ShiftPanel), findsNothing);
      final staffDelivery = find.widgetWithText(TextFormField, 'Mã phiếu giao hàng / Người giao');
      await tester.ensureVisible(staffDelivery);
      await tester.enterText(staffDelivery, 'PG-STAFF');
      await fixtures.tapVisible(tester, find.text('Điền đủ phần còn thiếu'));
      await fixtures.tapVisible(tester, find.text('Xem trước phiếu nhận'));
      expect(staffApi.previewPayload!['paidAmount'], '0.00');
      expect(records(staffApi.previewPayload!['items']).single['receivedQty'], 5);
      expect(find.text('Trả ngay'), findsNothing);
      expect(find.text('Còn nợ'), findsNothing);
      await fixtures.tapVisible(tester, find.text('Xác nhận số hàng thực nhận'));
      expect(staffApi.confirmCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'saved photos show uploader details, open the zoom viewer and refresh links',
    (tester) async {
      final api = PhotoApi()
        ..gallery = {
          'items': [
            {
              'id': 'p1',
              'name': 'thung-hang.png',
              'url': null,
              'uploadedByName': 'Lan',
              'uploadedAt': '2026-12-13T06:30:00Z',
            },
          ],
        };
      await fixtures.showScreen(
        tester,
        Scaffold(
          body: ListView(
            children: [ReceiptPhotoGallery(api: api, receiptId: 'receipt')],
          ),
        ),
      );
      expect(find.text('thung-hang.png'), findsOneWidget);
      expect(find.textContaining('Lan · Lưu 13/12/2026 13:30'), findsOneWidget);
      await tester.tap(find.text('thung-hang.png'));
      await tester.pumpAndSettle();
      expect(find.byType(ImageViewer), findsOneWidget);
      await tester.tap(find.byTooltip('Đóng'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Tải lại ảnh'));
      await tester.pumpAndSettle();
      expect(api.photoReads, 2);
    },
  );
}
