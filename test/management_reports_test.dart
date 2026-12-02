import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/features/invoices/models/invoice_models.dart';
import 'package:abc_app/features/management/models/cash_voucher.dart';
import 'package:abc_app/features/management/models/management_return.dart';
import 'package:abc_app/features/management/models/report_models.dart';

void main() {
  group('Báo cáo quản lý - dùng số liệu thật từ backend', () {
    test('Giá vốn lấy từ totalCogsAmount, đơn cũ suy từ lãi gộp', () {
      final current = InvoiceOrder.fromJson({
        'totalNetAmount': '100000.00',
        'grossProfit': '25000.00',
        'totalCogsAmount': '75000.00',
      });
      final legacy = InvoiceOrder.fromJson({
        'totalNetAmount': '100000.00',
        'grossProfit': '25000.00',
      });
      expect(current.cogsCents, 7500000);
      expect(legacy.cogsCents, 7500000);
    });

    test('Phiếu ngân hàng đọc đúng tiền và phân loại quỹ', () {
      final voucher = CashVoucherItem.fromJson({
        'id': 'v1',
        'code': 'PCNK20261130-0001',
        'fundType': 'BANK',
        'direction': 'OUT',
        'category': 'CASH_EXPENSE',
        'categoryDescription': 'Mua văn phòng phẩm',
        'recipientOrPayer': 'Công ty A',
        'phone': '0912345678',
        'amount': '1250.50',
      });
      expect(voucher.amountCents, 125050);
      expect(voucher.isBank, isTrue);
      expect(voucher.isIn, isFalse);
      expect(voucher.displayCategory, 'Mua văn phòng phẩm');
      expect(voucher.displayCounterparty, 'Công ty A · 0912345678');
    });

    test('Phí trả hàng chỉ hiển thị khi backend có dữ liệu', () {
      final returnItem = ManagementReturn.fromJson({
        'returnCode': 'TRA-1',
        'status': 'COMPLETED',
        'totalRefundAmount': '20000.00',
        'feeAmount': '1500.50',
      });
      expect(returnItem.feeCents, 150050);
      expect(DailyReportData(day: DateTime(2026, 11, 30)).hasReturnFee, isFalse);
      expect(
        DailyReportData(
          day: DateTime(2026, 11, 30),
          returnFeeCents: 150050,
          hasReturnFeeData: true,
        ).hasReturnFee,
        isTrue,
      );
    });
  });
}
