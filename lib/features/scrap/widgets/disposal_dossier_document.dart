import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:abc_app/core/pdf/pdf_fonts.dart';
import 'package:abc_app/features/lots/models/lot_models.dart' show LotStatus;
import 'package:abc_app/features/scrap/models/scrap_models.dart';

/// The printable disposal dossier (F08).
///
/// The layout follows the Vietnamese form the tax file expects: a header with the business, the
/// six steps of the procedure and the signature blocks. The document is built once and used for
/// both the preview and the download, so the two can never show different content.
///
/// Noto Sans covers the Vietnamese diacritics. Without it they print as empty boxes, and the
/// font is bundled so the document also renders without a network connection.
class DisposalDossierDocument {
  DisposalDossierDocument(this.report);

  final DisposalDossierReport report;

  /// The bytes of the document, ready to be printed or shared.
  static Future<Uint8List> buildBytes(DisposalDossierReport report) async {
    await PdfFonts.load();
    final document = pw.Document(
      title: 'Biên bản tiêu hủy ${report.scrapCode}',
      author: report.businessName,
      theme: PdfFonts.theme,
    );
    document.addPage(disposalDossierPage(report));
    return document.save();
  }

  /// The page of the dossier, as the `pdf` widget tree.
  static pw.MultiPage disposalDossierPage(DisposalDossierReport report) {
    final causeLabel = report.step3Decision.causeCode?.label;
    final methodLabel = report.step3Decision.disposalMethod?.label;

    return pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.only(top: 36, bottom: 48, left: 40, right: 40),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.center,
        child: pw.Text(
          '${report.scrapCode} — ${report.businessName}',
          style: pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
      ),
      build: (context) => [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              'Cộng hòa xã hội chủ nghĩa Việt Nam',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              'Độc lập – Tự do – Hạnh phúc',
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'HỒ SƠ TIÊU HỦY HÀNG HÓA',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              report.businessAddress != null && report.businessAddress!.isNotEmpty
                  ? 'Doanh nghiệp: ${report.businessName} — ${report.businessAddress}'
                  : 'Doanh nghiệp: ${report.businessName}',
              style: pw.TextStyle(fontSize: 10),
            ),
            pw.Text(
              'Mã số thuế: ${report.taxFields.businessTaxCode ?? 'Chưa ghi nhận'}',
              style: pw.TextStyle(fontSize: 10),
            ),
            pw.Text('Số phiếu: ${report.scrapCode}', style: pw.TextStyle(fontSize: 10)),
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Divider(color: PdfColors.grey900, thickness: 1),
        pw.SizedBox(height: 10),

        _sectionTitle('Thành lập hội đồng kiểm kê'),
        _table([
          _field('Trưởng hội đồng', report.step1Council.leader),
          _field('Người đại diện', report.step1Council.accountant),
          _field('Người giám sát', report.step1Council.supervisor),
          _field('Ngày lập biên bản', _formatDateTime(report.step1Council.createdDate)),
        ]),

        _sectionTitle('Biên bản kiểm kê hàng hóa hư hỏng, quá hạn sử dụng'),
        _table([
          _field('Tên hàng hóa', report.step2Inspection.productName),
          _field('Mã sản phẩm (SKU)', report.step2Inspection.sku),
          _field('Số lô', report.step2Inspection.lotNumber),
          _field('Hạn sử dụng', _formatDate(report.step2Inspection.expiryDate)),
          _field('Số lượng', report.step2Inspection.quantity),
          _field('Giá vốn đơn vị', _formatMoney(report.step2Inspection.unitCost)),
          _field('Tổng giá trị', _formatMoney(report.step2Inspection.totalValue)),
          _field('Tình trạng hàng hóa', _lotStatusText(report.step2Inspection.condition)),
          _field('Ngày kiểm kê', _formatDateTime(report.step2Inspection.createdDate)),
        ]),

        _sectionTitle('Quyết định tiêu hủy'),
        _table([
          _field('Nguyên nhân', causeLabel),
          if (report.step3Decision.causeDetail != null &&
              report.step3Decision.causeDetail!.isNotEmpty)
            _field('Chi tiết', report.step3Decision.causeDetail),
          _field('Phương thức tiêu hủy', methodLabel),
          _field('Thành viên hội đồng', report.step3Decision.witnesses.join(', ')),
          _field('Người quyết định', report.step3Decision.approvedBy),
          _field('Ngày quyết định', _formatDateTime(report.step3Decision.approvedDate)),
        ]),

        _sectionTitle('Thực hiện tiêu hủy'),
        pw.Text(report.step4Execution.status, style: const pw.TextStyle(fontSize: 10)),

        _sectionTitle('Biên bản tiêu hủy'),
        _table([
          _field('Ngày tiêu hủy thực tế', _formatDate(report.step5Disposal.actualDate)),
          _field('Người xác nhận', report.step5Disposal.confirmedBy),
        ]),

        _sectionTitle('Thông tin thuế'),
        _table([
          _field('Mã số thuế doanh nghiệp', report.taxFields.businessTaxCode),
          _field('Tổng giá trị tổn thất', _formatMoney(report.taxFields.totalLossValue)),
          _field('Đã được bồi thường', _formatMoney(report.taxFields.compensatedAmount)),
          _field('Đã trích lập dự phòng', _formatMoney(report.taxFields.provisionAmount)),
          _field('Tổn thất được trừ', _formatMoney(report.taxFields.deductibleLoss)),
          _field('Căn cứ pháp lý', report.taxFields.taxLegislation),
        ]),

        pw.SizedBox(height: 22),
        // The signature block is not fixed: a fixed block is repeated on every page, and the
        // minutes carry exactly one set of signatures.
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            _signatureBlock('NGƯỜI LẬP BIÊN BẢN', '(Ký, ghi rõ họ tên)'),
            _signatureBlock('NGƯỜI GIÁM SÁT', '(Ký, ghi rõ họ tên)'),
            _signatureBlock(
              'NGƯỜI ĐẠI DIỆN',
              '(Ký, ghi rõ họ tên, đóng dấu)',
            ),
          ],
        ),
      ],
    );
  }

  static pw.Widget _sectionTitle(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
    ),
  );

  /// The two-column table of the form: the label on the left, the value on the right.
  static pw.Widget _table(List<pw.TableRow> rows) => pw.Table(
    border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.8),
    columnWidths: const {
      0: pw.FlexColumnWidth(2.2),
      1: pw.FlexColumnWidth(3),
    },
    children: rows,
  );

  static pw.TableRow _field(String label, Object? value) {
    final missing = value == null || value.toString().isEmpty;
    return pw.TableRow(
      children: [
        pw.Container(
          padding: const pw.EdgeInsets.all(5),
          color: PdfColors.grey300,
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 10)),
        ),
        pw.Container(
          padding: const pw.EdgeInsets.all(5),
          child: missing
              ? pw.Text(
                  'Chưa ghi nhận',
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontStyle: pw.FontStyle.italic,
                    color: PdfColors.grey700,
                  ),
                )
              : pw.Text(
                  value.toString(),
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                ),
        ),
      ],
    );
  }

  static pw.Widget _signatureBlock(String role, String note) => pw.Container(
    width: 200,
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      children: [
        pw.Text(
          role,
          style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
        ),
        pw.SizedBox(height: 42),
        pw.Text(note, style: const pw.TextStyle(fontSize: 9)),
      ],
    ),
  );
}

/// A value that was never recorded says so, so a gap in the dossier is visible.
String _formatDate(DateTime? value) {
  if (value == null) return 'Chưa ghi nhận';
  final d = value.toLocal();
  // Same shape as the web dossier (`Intl` vi-VN, dateStyle medium): 21 thg 12, 2026.
  return '${d.day} thg ${d.month}, ${d.year}';
}

String _formatDateTime(DateTime? value) {
  if (value == null) return 'Chưa ghi nhận';
  final d = value.toLocal();
  final date = _formatDate(d);
  final time =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return '$date $time';
}

String _formatMoney(num value) => '${NumberFormat('#,##0', 'vi_VN').format(value)} đ';

/// The condition of the goods, as the lot status. An unrecorded condition says so.
String _lotStatusText(String condition) {
  if (condition.isEmpty || condition == 'UNRECORDED') return 'Chưa ghi nhận';
  if (condition == 'DEFECTIVE') return 'Hư hỏng';
  return LotStatus.fromCode(condition).label;
}
