import 'package:abc_app/core/utils/money_format.dart';
import 'package:abc_app/features/purchases/models/purchase_receipt_models.dart';

/// Tiêu chí sắp xếp danh sách nhà cung cấp, áp dụng sau khi tải dữ liệu.
enum SupplierSort {
  nameAsc('Tên A → Z'),
  nameDesc('Tên Z → A'),
  codeAsc('Mã A → Z'),
  purchasedDesc('Tổng mua cao → thấp'),
  purchasedAsc('Tổng mua thấp → cao');

  final String label;
  const SupplierSort(this.label);
}

/// Tổng giá trị hàng đã nhận từ một nhà cung cấp trong kỳ đang lọc.
class SupplierSpend {
  final String supplierId;
  final int amountCents;
  final int receiptCount;

  const SupplierSpend({
    required this.supplierId,
    this.amountCents = 0,
    this.receiptCount = 0,
  });
}

/// Gộp phiếu nhập theo NCC. Phiếu hủy vẫn là một giao dịch nhưng không
/// tính vào tổng tiền đã mua.
Map<String, SupplierSpend> aggregateSupplierSpend(List<PurchaseReceipt> receipts) {
  final result = <String, SupplierSpend>{};
  for (final receipt in receipts) {
    if (receipt.supplierId.isEmpty) continue;
    final current = result[receipt.supplierId] ?? SupplierSpend(supplierId: receipt.supplierId);
    final counts = receipt.status == 'CANCELLED' ? 0 : 1;
    result[receipt.supplierId] = SupplierSpend(
      supplierId: receipt.supplierId,
      amountCents: current.amountCents +
          (counts == 0 ? 0 : decimalMoneyToCents(receipt.totalAmount)),
      receiptCount: current.receiptCount + 1,
    );
  }
  return result;
}
