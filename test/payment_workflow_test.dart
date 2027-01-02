import 'dart:async';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/services/commerce_service.dart';
import 'package:abc_app/features/notifications/notifications_screen.dart';
import 'package:abc_app/features/payments/bank_settings_screen.dart';
import 'package:abc_app/features/purchases/screens/receive_order_screen.dart';
import 'package:abc_app/features/purchases/screens/purchase_order_detail_screen.dart';
import 'package:abc_app/features/purchases/screens/supplier_payment_screen.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:abc_app/features/sales/screens/bank_transfer_screen.dart';
import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'commerce_test.dart' as fixtures;

class SettingsApi extends CommerceService {
  SettingsApi() : super(dio: Dio());
  int reads = 0;
  Json? saved;
  @override
  Future<Json> read(String path, [Json query = const {}]) async {
    reads++;
    return {
      'banks': [
        {'bin': '970422', 'name': 'MB'},
      ],
      'account': {
        'bankBin': '970422',
        'accountNumber': '123456',
        'accountName': 'NGUYEN VAN A',
      },
    };
  }

  @override
  Future<Json> write(
    String path, [
    Object? body,
    String method = 'POST',
  ]) async {
    saved = object(body);
    return {'saved': true};
  }
}

class TransferApi extends fixtures.FakeSales {
  final calls = <bool>[];
  Completer<Json>? gate;
  @override
  Future<Json> bankTransfer(String id, {bool check = false}) async {
    calls.add(check);
    return gate == null ? transfer : gate!.future;
  }
}

class NotificationApi extends CommerceService {
  NotificationApi() : super(dio: Dio());
  bool fail = true;
  @override
  Future<Json> read(String path, [Json query = const {}]) async => {
    'total': 1,
    'unreadCount': 1,
    'items': [
      {
        'id': 'bank:1',
        'title': 'Thiếu ngân hàng',
        'message': 'Cần cấu hình ngân hàng.',
        'href': '',
        'readAt': null,
      },
    ],
  };
  @override
  Future<Json> write(
    String path, [
    Object? body,
    String method = 'POST',
  ]) async {
    if (fail) throw const FormatException('Không thể đánh dấu đã đọc');
    return {};
  }
}

class PaymentApi extends PurchasesService {
  PaymentApi() : super(dio: Dio());
  final attempts = <Json>[];
  @override
  Future<Json?> shift(String domain) async => {'id': 's1', 'status': 'OPEN'};
  @override
  Future<Json> pay(
    String id,
    String cumulativeTotal, {
    required String expectedPaidAmount,
    required String paymentRequestId,
    required String paidAt,
    String paymentReference = '',
  }) async {
    attempts.add({
      'paidAmount': cumulativeTotal,
      'expectedPaidAmount': expectedPaidAmount,
      'paymentRequestId': paymentRequestId,
      'paidAt': paidAt,
      'paymentReference': paymentReference,
    });
    throw const FormatException('Mất kết nối');
  }
}

class ApprovalApi extends fixtures.FakePurchases {
  Json? decision;
  @override
  Future<Json> order(String id) async => {
    ...fixtures.purchaseOrder(),
    'status': 'DRAFT',
    'approvalFingerprint': 'reviewed-snapshot',
    'supplier': {
      'name': 'NCC A',
      'paymentPolicy': 'INSTALLMENTS',
      'maxPayments': 3,
    },
  };
  @override
  Future<Json> orderAction(
    String id,
    String action, [
    Json payload = const {},
  ]) async {
    decision = payload;
    return {};
  }
}

Future<void> staff() => AuthService.saveActiveBusiness(
  'business-1',
  'Shop',
  role: 'STAFF',
  userId: 'user-1',
  permissions: fixtures.permissions.where((code) => code != 'finance.read').toList(),
);

void main() {
  setUp(fixtures.session);
  testWidgets('staff never requests or sees bank settings', (tester) async {
    await staff();
    final api = SettingsApi();
    await fixtures.showScreen(tester, BankSettingsScreen(api: api));
    expect(api.reads, 0);
    expect(find.byType(TextFormField), findsNothing);
  });
  testWidgets('owner saves only bank identity, without provider credentials', (
    tester,
  ) async {
    final api = SettingsApi();
    await fixtures.showScreen(
      tester,
      Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => BankSettingsScreen(api: api)),
            ),
            child: const Text('Mở ngân hàng'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Mở ngân hàng'));
    await tester.pumpAndSettle();
    expect(find.text('Client ID'), findsNothing);
    expect(find.text('API Key'), findsNothing);
    expect(find.text('Checksum Key'), findsNothing);
    await fixtures.tapVisible(tester, find.text('Lưu tài khoản nhận tiền'));
    expect(api.saved, {
      'bankBin': '970422',
      'accountNumber': '123456',
      'accountName': 'NGUYEN VAN A',
    });
  });
  testWidgets('partial payment hides the full amount QR', (tester) async {
    final api = TransferApi()
      ..transfer = {
        'configured': true,
        'status': 'PROCESSING',
        'payment': {
          'qrCode': 'qr',
          'amountPaid': 100000,
          'amountRemaining': 50000,
        },
      };
    await fixtures.showScreen(
      tester,
      BankTransferScreen(api: api, order: fixtures.saleOrder()),
    );
    expect(find.byType(QrImageView), findsNothing);
    expect(find.text('100.000 đ'), findsOneWidget);
    expect(find.text('50.000 đ'), findsOneWidget);
    expect(api.payCalls, 0);
  });
  testWidgets('expired QR stops polling and is never displayed again', (
    tester,
  ) async {
    final api = TransferApi()
      ..transfer = {
        'configured': true,
        'status': 'EXPIRED',
        'payment': {'qrCode': 'expired-qr'},
      };
    await fixtures.showScreen(
      tester,
      BankTransferScreen(api: api, order: fixtures.saleOrder()),
    );
    await tester.pump(const Duration(seconds: 15));
    expect(api.calls.length, 1);
    expect(find.byType(QrImageView), findsNothing);
  });
  testWidgets('staff cannot approve a purchase proposal', (tester) async {
    await staff();
    await fixtures.showScreen(
      tester,
      PurchaseOrderDetail(api: ApprovalApi(), id: 'po-1'),
    );
    expect(find.text('Duyệt đặt hàng'), findsNothing);
    expect(find.textContaining('đang chờ chủ cửa hàng duyệt'), findsOneWidget);
  });
  testWidgets(
    'owner approval submits reviewed fingerprint and structured supplier policy',
    (tester) async {
      final api = ApprovalApi();
      await fixtures.showScreen(
        tester,
        PurchaseOrderDetail(api: api, id: 'po-1'),
      );
      await fixtures.tapVisible(tester, find.text('Duyệt đặt hàng'));
      await tester.tap(
        find.widgetWithText(FilledButton, 'Duyệt đặt hàng').last,
      );
      await tester.pumpAndSettle();
      expect(api.decision?['expectedOrderFingerprint'], 'reviewed-snapshot');
      expect(api.decision?['paymentPolicy'], 'INSTALLMENTS');
      expect(api.decision?['maxPayments'], 3);
      expect(api.decision!.containsKey('paymentTerms'), isFalse);
    },
  );
  testWidgets('paid status alone cannot complete or print an order', (
    tester,
  ) async {
    final api = TransferApi()
      ..transfer = {
        'configured': true,
        'status': 'PAID',
        'completed': false,
        'payment': {'qrCode': 'qr'},
      };
    await fixtures.showScreen(
      tester,
      BankTransferScreen(api: api, order: fixtures.saleOrder()),
    );
    expect(find.byType(BankTransferScreen), findsOneWidget);
    expect(find.byType(QrImageView), findsNothing);
    expect(find.textContaining('Hệ thống đang hoàn tất đơn'), findsOneWidget);
    expect(api.payCalls, 0);
  });
  testWidgets('reconciliation and legacy QR never ask for another transfer', (
    tester,
  ) async {
    for (final state in [
      {'configured': true, 'status': 'PAID', 'reconciliationRequired': true},
      {'configured': false, 'reason': 'LEGACY_QR'},
    ]) {
      final api = TransferApi()
        ..transfer = {
          ...state,
          'payment': {'qrCode': 'old-qr'},
        };
      await fixtures.showScreen(
        tester,
        BankTransferScreen(
          key: UniqueKey(),
          api: api,
          order: fixtures.saleOrder(),
        ),
      );
      expect(find.byType(QrImageView), findsNothing);
      expect(
        find.textContaining('Không yêu cầu khách chuyển khoản thêm'),
        findsOneWidget,
      );
    }
  });
  testWidgets('missing bank notifies owner and hides setup from staff', (
    tester,
  ) async {
    await staff();
    final api = TransferApi()
      ..transfer = {
        'configured': false,
        'reason': 'BANK_MISSING',
        'ownerNotified': true,
      };
    await fixtures.showScreen(
      tester,
      BankTransferScreen(api: api, order: fixtures.saleOrder()),
    );
    expect(find.text('Đã gửi thông báo đến chủ cửa hàng.'), findsOneWidget);
    expect(find.text('Thêm ngân hàng nhận tiền'), findsNothing);
  });
  testWidgets(
    'polling stops in background and on dispose, without overlapping',
    (tester) async {
      final api = TransferApi();
      await fixtures.showScreen(
        tester,
        BankTransferScreen(api: api, order: fixtures.saleOrder()),
      );
      expect(api.calls, [false]);
      api.gate = Completer<Json>();
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(seconds: 10));
      expect(api.calls, [false, true]);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      api.gate!.complete(api.transfer);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 10));
      expect(api.calls.length, 2);
      api.gate = null;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(api.calls.length, 3);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
      expect(api.calls.length, 3);
    },
  );
  testWidgets(
    'staff receives goods without editing approved price or paying supplier',
    (tester) async {
      await staff();
      await fixtures.showScreen(
        tester,
        ReceiveOrderScreen(
          api: fixtures.FakePurchases(),
          order: fixtures.purchaseOrder(),
        ),
      );
      final price = find.widgetWithText(TextFormField, 'Giá nhận / cái (đ)');
      expect(
        tester
            .widget<TextField>(
              find.descendant(of: price, matching: find.byType(TextField)),
            )
            .readOnly,
        isTrue,
      );
      expect(find.text('Trả NCC ngay'), findsNothing);
    },
  );
  testWidgets('supplier payment retry preserves request ID and evidence', (
    tester,
  ) async {
    final api = PaymentApi();
    await fixtures.showScreen(
      tester,
      SupplierPaymentScreen(
        api: api,
        receipt: {
          'id': 'r1',
          'receiptCode': 'PR1',
          'totalAmount': '100',
          'paidAmount': '20',
          'debtAmount': '80',
          'payableAmount': '30',
        },
      ),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Số tiền trả lần này *'),
      '31',
    );
    await fixtures.tapVisible(tester, find.text('Xác nhận đã trả tiền NCC'));
    expect(api.attempts, isEmpty);
    await fixtures.tapVisible(tester, find.text('Trả hết công nợ phiếu'));
    await fixtures.tapVisible(tester, find.text('Xác nhận đã trả tiền NCC'));
    await tester.tap(find.text('Xác nhận').last);
    await tester.pumpAndSettle();
    expect(api.attempts.single['paidAmount'], '50.00');
    expect(api.attempts.single['expectedPaidAmount'], '20');
    await fixtures.tapVisible(tester, find.text('Gửi lại cùng khoản trả'));
    expect(api.attempts.length, 2);
    expect(api.attempts[1], api.attempts[0]);
  });
  testWidgets('failed notification read keeps item unread', (tester) async {
    final api = NotificationApi();
    await fixtures.showScreen(
      tester,
      NotificationsScreen(api: api),
    );
    await tester.tap(find.text('Thiếu ngân hàng'));
    await tester.pumpAndSettle();
    expect(find.text('Không thể đánh dấu đã đọc'), findsOneWidget);
    expect(find.text('Đánh dấu đã đọc'), findsOneWidget);
    expect(find.text('1 chưa đọc'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Thiếu ngân hàng')).style?.fontWeight,
      FontWeight.w700);
    api.fail = false;
    await fixtures.tapVisible(tester, find.text('Đánh dấu đã đọc'));
    expect(find.text('Không thể đánh dấu đã đọc'), findsNothing);
    expect(find.text('Đánh dấu đã đọc'), findsNothing);
    expect(find.text('0 chưa đọc'), findsOneWidget);
    expect(tester.widget<Text>(find.text('Thiếu ngân hàng')).style?.fontWeight,
      FontWeight.normal);
  });
}
