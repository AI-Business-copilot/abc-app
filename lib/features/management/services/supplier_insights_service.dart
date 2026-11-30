import 'package:abc_app/features/invoices/models/invoice_filters.dart';
import 'package:abc_app/features/purchases/models/purchase_receipt_models.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';

/// Tải phiếu nhập để tính tổng đã mua và lịch sử giao dịch của NCC.
/// API /purchases/receipts đã lọc theo `from`/`to` và `supplierId`, nhưng
/// không trả tổng hợp nên mobile vẫn tải từng trang (tối đa 10 × 100).
class SupplierInsightsService {
  final _service = PurchasesService();

  Future<List<PurchaseReceipt>> loadReceipts({
    required InvoiceDateRange range,
    String? supplierId,
    int maxPages = 10,
  }) async {
    final all = <PurchaseReceipt>[];
    for (var page = 1; page <= maxPages; page++) {
      final result = await _service.getReceipts(
        supplierId: supplierId,
        from: range.from,
        to: range.to,
        page: page,
        pageSize: 100,
      );
      all.addAll(result.items);
      if (!result.hasMore) break;
    }
    return all;
  }
}
