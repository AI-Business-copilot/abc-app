import 'package:abc_app/features/lots/models/lot_handling.dart';

const lotReturnStatusLabels = {
  'ELIGIBLE': 'Đủ điều kiện trả NCC',
  'NOT_YET': 'Chưa tới khoảng được trả',
  'WINDOW_PASSED': 'Đã quá hạn trả NCC',
  'CAP_REACHED': 'Hết hạn mức trả trong kỳ',
  'BELOW_MIN_ORDER': 'Không đủ ĐK trả: đặt dưới mức tối thiểu',
  'NOT_RETURNABLE': 'NCC không nhận trả',
  'NOT_STATED': 'Chưa khai chính sách đổi trả',
};
const lotNextActionLabels = {
  'NONE': 'Chưa cần xử lý',
  'RETURN': 'Tạo phiếu trả nhà cung cấp',
  'QUARANTINE': 'Cách ly lô khỏi kệ bán',
  'WAIT_RETURN': 'Đã cách ly, chờ tới khoảng được trả NCC',
  'WAIT_EXPIRY': 'Đã cách ly, chờ hết hạn để lập phiếu hủy',
  'SCRAP': 'Đã hết hạn: lập phiếu hủy hàng',
};
String lotDayText(String? value) {
  final date = DateTime.tryParse(value ?? '');
  return date == null ? '—' : '${date.day.toString().padLeft(2, '0')}/${date.month.toString().padLeft(2, '0')}/${date.year}';
}
String markLine(LotHandling h) => 'Mốc xử lý ${lotDayText(h.markDate)} (${h.markDays} ngày trước hạn, ${h.markBy == 'SUPPLIER' ? 'sớm hơn mốc SKU (${h.clearanceDays} ngày) để kịp trả NCC' : 'theo mốc cận date của SKU'})';
String supplierLine(LotReturnInfo info) => info.supplier.isEmpty
    ? 'Chưa rõ nhà cung cấp: lô không có phiếu nhập và SKU chưa gán NCC ưu tiên'
    : 'Nhà cung cấp: ${info.supplier['name']}${info.supplierFrom == 'CATALOG' ? ' (NCC ưu tiên của SKU)' : ''}';
String returnTermsLine(LotReturnInfo info) {
  if (info.status == 'NOT_STATED') return 'Chưa khai chính sách đổi trả cận date cho lô này.';
  if (info.status == 'NOT_RETURNABLE') return 'Nhà cung cấp không nhận trả hàng cận date.';
  if (info.status == 'BELOW_MIN_ORDER') return 'Đơn đặt ${info.orderedQty ?? '?'} dưới mức tối thiểu ${info.minOrderQty ?? '?'} của chính sách NCC.';
  return 'Nhận trả khi còn ${info.minDaysLeft ?? '?'}–${info.maxDaysLeft ?? '?'} ngày${info.windowStated ? '' : ' (mặc định từ mốc xử lý tới hạn dùng)'}${info.refundPct == null ? '' : ', hoàn ${info.refundPct}% giá vốn'}${info.opensOn == null ? '' : ', từ ${lotDayText(info.opensOn)} đến hết ${lotDayText(info.deadline)}'}.';
}
String? capLine(LotReturnInfo info) {
  if (info.cap.isEmpty) return null;
  const cycles = {'DAYS_7': '7 ngày', 'DAYS_14': '14 ngày', 'MONTH': 'tháng', 'YEAR': 'năm'};
  return 'Hạn mức trả ${info.cap['maxQty']}/${cycles[info.cap['cycle']] ?? info.cap['cycle']} (từ ${lotDayText(info.cap['cycleStart']?.toString())}) · đã trả ${info.cap['used']} · còn ${info.cap['remaining']}';
}
String quarantineLine(LotHandling h) {
  final defective = h.defective > 0 ? ' (${h.defective} hàng lỗi)' : '';
  if (h.quarantine == 'FULL') return 'Đã cách ly hết ${h.stock}$defective';
  if (h.quarantine == 'PARTIAL') return 'Đã cách ly ${h.quarantined}/${h.stock}$defective, còn ${h.onShelf} trên kệ';
  return 'Chưa cách ly';
}
String? returnedLine(LotHandling h) => h.returnedQuantity <= 0 ? null
    : 'Đã trả NCC ${h.returnedQuantity} (${h.returned['slips'] ?? 0} phiếu${h.returned['lastAt'] == null ? '' : ', gần nhất ${lotDayText(h.returned['lastAt']?.toString())}'}) · còn lại ${h.stock}';
String quarantineButtonText(LotHandling h) => h.quarantine == 'FULL' ? 'Ghi nhận hàng lỗi' : h.quarantine == 'PARTIAL' ? 'Cách ly thêm' : 'Cách ly';
