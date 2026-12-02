import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/features/purchases/models/purchase_receipt_models.dart';

void main() {
  group('PurchaseReceipt models', () {
    test('fromJson đọc chi tiết phiếu nhập với dòng hàng và công nợ', () {
      final receipt = PurchaseReceipt.fromJson({
        'id': 'r1',
        'receiptCode': 'PN-20261129-0001',
        'status': 'RECEIVED',
        'receivedAt': '2026-11-29T08:30:00.000Z',
        'totalAmount': '2200000.00',
        'paidAmount': '2000000.00',
        'debtAmount': '200000.00',
        'supplier': {
          'id': 's1',
          'name': 'NCC A',
          'phone': '0909',
          'contactPerson': 'Lan',
        },
        'po': {'id': 'po1', 'poCode': 'PO-20261128-AAAA'},
        'createdByUser': {'id': 'u1', 'fullName': 'Nhân viên A'},
        'purchaseReceiptItems': [
          {
            'id': 'i1',
            'poItemId': 'poi1',
            'variantId': 'v1',
            'receivedQty': 10,
            'actualCost': '120000.00',
            'subtotal': '1200000.00',
            'variant': {
              'sku': 'SKU-A',
              'template': {'name': 'Áo A', 'unitOfMeasure': 'cái'},
            },
            'poItem': {'orderedQty': 12},
            'lot': {
              'lotNumber': 'LOT1',
              'manufacturingDate': '2026-01-01T00:00:00.000Z',
              'expirationDate': '2027-01-01T00:00:00.000Z',
            },
          },
        ],
      });

      expect(receipt.code, 'PN-20261129-0001');
      expect(receipt.supplierName, 'NCC A');
      expect(receipt.poCode, 'PO-20261128-AAAA');
      expect(receipt.createdByName, 'Nhân viên A');
      expect(receipt.itemCount, 1);
      expect(receipt.totalQty, 10);
      expect(receipt.items.first.sku, 'SKU-A');
      expect(receipt.items.first.lotNumber, 'LOT1');
      expect(receipt.items.first.orderedQty, 12);
    });

    test('summary không tính tiền phiếu hủy nhưng vẫn đếm số phiếu', () {
      final summary = PurchaseReceiptSummary.fromReceipts([
        PurchaseReceipt.fromJson({
          'id': 'r1',
          'status': 'RECEIVED',
          'totalAmount': '100000.00',
          'paidAmount': '80000.00',
          'debtAmount': '20000.00',
          'purchaseReceiptItems': [
            {'receivedQty': 2, 'actualCost': '50000.00', 'subtotal': '100000.00'},
          ],
        }),
        PurchaseReceipt.fromJson({
          'id': 'r2',
          'status': 'CANCELLED',
          'totalAmount': '90000.00',
          'paidAmount': '90000.00',
          'debtAmount': '0.00',
          'purchaseReceiptItems': [
            {'receivedQty': 9, 'actualCost': '10000.00', 'subtotal': '90000.00'},
          ],
        }),
      ]);

      expect(summary.receiptCount, 2);
      expect(summary.cancelledCount, 1);
      expect(summary.totalQty, 2);
      expect(summary.totalAmount, '100000.00');
      expect(summary.paidAmount, '80000.00');
      expect(summary.debtAmount, '20000.00');
    });

    test('generateReceiptCode có tiền tố PN và ngày', () {
      final code = generateReceiptCode(DateTime(2026, 11, 29));
      expect(code, startsWith('PN-20261129-'));
      expect(code.length, 16);
    });
  });
}
