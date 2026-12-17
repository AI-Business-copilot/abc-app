import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/pdf/pdf_fonts.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';

/// F08 — print the lot labels.
///
/// The label holds the QR of the lot item, so the staff can scan it while counting. Scanning it
/// names one lot item, which is exactly what a stock audit row needs.
class PrintLotLabelsScreen extends StatefulWidget {
  const PrintLotLabelsScreen({super.key, required this.lots});

  /// The lot items that can be printed. A lot item without a code is left out by the caller,
  /// because a label without a QR would point at nothing.
  final List<LotItem> lots;

  @override
  State<PrintLotLabelsScreen> createState() => _PrintLotLabelsScreenState();
}

/// The size of one label.
enum _LabelSize {
  receipt80,
  roll50x30,
  roll35x22,
  a4;

  String get label {
    switch (this) {
      case _LabelSize.receipt80:
        return 'Hóa đơn receipt 80 mm';
      case _LabelSize.roll50x30:
        return 'Decal cuộn 50 × 30 mm';
      case _LabelSize.roll35x22:
        return 'Decal cuộn 35 × 22 mm';
      case _LabelSize.a4:
        return 'Tờ decal A4';
    }
  }

  String get hint {
    switch (this) {
      case _LabelSize.receipt80:
        return 'Máy in hóa đơn nhiệt khổ 80 mm';
      case _LabelSize.roll50x30:
        return 'Máy in nhiệt Xprinter / Bixolon 1 hàng';
      case _LabelSize.roll35x22:
        return 'Máy in nhiệt khổ nhỏ (mỹ phẩm, phụ kiện)';
      case _LabelSize.a4:
        return 'In lưới nhiều tem trên máy in văn phòng A4';
    }
  }
}

/// The orientation of the A4 sheet.
enum _A4Orientation {
  landscape,
  portrait;

  /// How many labels fit on one row.
  int get columns => this == _A4Orientation.landscape ? 5 : 4;
}

class _PrintLotLabelsScreenState extends State<PrintLotLabelsScreen> {
  late final Map<String, int> _quantities = {
    for (final lot in widget.lots) lot.id: 1,
  };
  /// The inputs of the per-lot quantities. Controllers, not `initialValue`: the "Mỗi loại 1/2/5"
  /// buttons must change what the fields show, and a `TextFormField` ignores a new initial value.
  late final Map<String, TextEditingController> _quantityControllers = {
    for (final lot in widget.lots) lot.id: TextEditingController(text: '1'),
  };

  _LabelSize _labelSize = _LabelSize.roll50x30;
  // Receipt 80 is supported by the page-format switch and the print builder.
  _A4Orientation _orientation = _A4Orientation.landscape;
  /// How many labels fit on one row of the 80 mm receipt roll.
  int _receiptColumns = 1;
  /// Whether the app sends the labels straight to the printer, without the system dialog.
  bool _silentPrint = false;
  bool _isPrinting = false;
  String? _error;

  /// The preferences are remembered, so the staff does not set the same printer every time.
  static const _prefsLabelSize = 'abc.lot-label.print.label-size';
  static const _prefsOrientation = 'abc.lot-label.print.a4-orientation';
  static const _prefsReceiptColumns = 'abc.lot-label.print.receipt-columns';
  static const _prefsSilent = 'abc.lot-label.print.silent';

  String _shopName = 'CỬA HÀNG ERP';

  @override
  void initState() {
    super.initState();
    AuthService.getActiveBusinessName().then((name) {
      if (!mounted || name == null || name.isEmpty) return;
      setState(() => _shopName = name);
    });
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final sizeIndex = prefs.getInt(_prefsLabelSize);
    setState(() {
      if (sizeIndex != null && sizeIndex >= 0 && sizeIndex < _LabelSize.values.length) {
        _labelSize = _LabelSize.values[sizeIndex];
      }
      _orientation = prefs.getBool(_prefsOrientation) == true
          ? _A4Orientation.portrait
          : _A4Orientation.landscape;
      _receiptColumns = prefs.getInt(_prefsReceiptColumns) == 2 ? 2 : 1;
      _silentPrint = prefs.getBool(_prefsSilent) == true;
    });
    if (_silentPrint) await _loadPrinters();
  }

  Future<void> _savePreferences() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsLabelSize, _labelSize.index);
    await prefs.setBool(_prefsOrientation, _orientation == _A4Orientation.portrait);
    await prefs.setInt(_prefsReceiptColumns, _receiptColumns);
    await prefs.setBool(_prefsSilent, _silentPrint);
  }

  /// The labels that actually go on the paper: one per copy the staff asked for.
  List<LotItem> get _printableItems {
    final items = <LotItem>[];
    for (final lot in widget.lots) {
      final qty = _quantities[lot.id] ?? 0;
      for (var i = 0; i < qty; i++) {
        items.add(lot);
      }
    }
    return items;
  }

  void _setAllQuantities(int qty) {
    setState(() {
      for (final lot in widget.lots) {
        _quantities[lot.id] = qty;
        _quantityControllers[lot.id]?.text = '$qty';
      }
    });
  }

  @override
  void dispose() {
    for (final controller in _quantityControllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Builds the PDF and hands it to the print dialog of the device.
  Future<void> _print() async {
    final items = _printableItems;
    if (items.isEmpty) {
      setState(() => _error = 'Chưa chọn số lượng tem để in.');
      return;
    }

    setState(() {
      _isPrinting = true;
      _error = null;
    });
    try {
      final bytes = await _buildPdf(items);
      if (_silentPrint && _printer != null) {
        await Printing.directPrintPdf(
          printer: _printer!,
          name: 'Tem mã lô hàng',
          format: _pageFormat,
          onLayout: (_) async => bytes,
        );
      } else {
        await Printing.layoutPdf(
          onLayout: (_) async => bytes,
          name: 'Tem mã lô hàng',
          format: _pageFormat,
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isPrinting = false);
    }
  }

  /// The printer the silent mode sends to. Null until one is picked.
  Printer? _printer;
  List<Printer> _printers = const [];
  static const _prefsPrinterUrl = 'abc.lot-label.print.printer';

  /// Reads the printers of the device, so the silent mode has one to send to.
  Future<void> _loadPrinters() async {
    try {
      final printers = await Printing.listPrinters();
      final prefs = await SharedPreferences.getInstance();
      final savedUrl = prefs.getString(_prefsPrinterUrl);
      if (!mounted) return;
      Printer? chosen;
      for (final printer in printers) {
        if (printer.url == savedUrl) {
          chosen = printer;
          break;
        }
      }
      chosen ??= _defaultPrinter(printers);
      setState(() {
        _printers = printers;
        _printer = chosen;
      });
    } catch (_) {
      if (mounted) setState(() => _printers = const []);
    }
  }

  Printer? _defaultPrinter(List<Printer> printers) {
    for (final printer in printers) {
      if (printer.isDefault) return printer;
    }
    return printers.isEmpty ? null : printers.first;
  }

  Future<void> _setPrinter(Printer? printer) async {
    setState(() => _printer = printer);
    final prefs = await SharedPreferences.getInstance();
    if (printer == null) {
      await prefs.remove(_prefsPrinterUrl);
    } else {
      await prefs.setString(_prefsPrinterUrl, printer.url);
    }
  }

  /// The page format the print dialog opens with.
  PdfPageFormat get _pageFormat {
    switch (_labelSize) {
      case _LabelSize.receipt80:
        return PdfPageFormat(80 * PdfPageFormat.mm, 150 * PdfPageFormat.mm);
      case _LabelSize.roll50x30:
        return PdfPageFormat(50 * PdfPageFormat.mm, 30 * PdfPageFormat.mm);
      case _LabelSize.roll35x22:
        return PdfPageFormat(35 * PdfPageFormat.mm, 22 * PdfPageFormat.mm);
      case _LabelSize.a4:
        return _orientation == _A4Orientation.landscape
            ? PdfPageFormat.a4.landscape
            : PdfPageFormat.a4;
    }
  }

  /// Builds the PDF of the labels. A thermal roll prints one label per page, the A4 sheet
  /// prints a grid.
  Future<Uint8List> _buildPdf(List<LotItem> items) async {
    await PdfFonts.load();
    final document = pw.Document(title: 'Tem mã lô hàng', theme: PdfFonts.theme);

    if (_labelSize == _LabelSize.a4) {
      document.addPage(
        pw.MultiPage(
          pageFormat: _pageFormat,
          margin: const pw.EdgeInsets.all(6 * PdfPageFormat.mm),
          build: (context) => [
            pw.Wrap(
              spacing: 2.5 * PdfPageFormat.mm,
              runSpacing: 2.5 * PdfPageFormat.mm,
              children: [
                for (final lot in items)
                  pw.Container(
                    width: _a4LabelWidth,
                    height: 31 * PdfPageFormat.mm,
                    padding: const pw.EdgeInsets.symmetric(
                      horizontal: 2 * PdfPageFormat.mm,
                      vertical: 1.5 * PdfPageFormat.mm,
                    ),
                    decoration: pw.BoxDecoration(
                      border: pw.Border.all(color: PdfColors.grey600, width: 0.5),
                      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(2)),
                    ),
                    child: _a4Label(lot),
                  ),
              ],
            ),
          ],
        ),
      );
    } else if (_labelSize == _LabelSize.receipt80) {
      // The receipt roll prints the labels in rows, one or two per row, like the sale receipt.
      const perRow = 2;
      final columns = _receiptColumns == 2 ? perRow : 1;
      final rows = (items.length / columns).ceil();
      for (var row = 0; row < rows; row++) {
        final chunk = items.skip(row * columns).take(columns).toList();
        document.addPage(
          pw.Page(
            pageFormat: _pageFormat,
            margin: pw.EdgeInsets.zero,
            build: (context) => pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final lot in chunk)
                  pw.Expanded(
                    child: pw.Container(
                      padding: pw.EdgeInsets.symmetric(
                        horizontal: 1.5 * PdfPageFormat.mm,
                        vertical: 2 * PdfPageFormat.mm,
                      ),
                      decoration: pw.BoxDecoration(
                        border: pw.Border(
                          bottom: pw.BorderSide(color: PdfColors.grey500, width: 0.4),
                          right: chunk.length > 1
                              ? const pw.BorderSide(color: PdfColors.grey500, width: 0.4)
                              : pw.BorderSide.none,
                        ),
                      ),
                      child: _thermalLabel(lot),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
    } else {
      for (final lot in items) {
        document.addPage(
          pw.Page(
            pageFormat: _pageFormat,
            margin: pw.EdgeInsets.zero,
            build: (context) => pw.Container(
              padding: pw.EdgeInsets.symmetric(
                horizontal: 1.5 * PdfPageFormat.mm,
                vertical: 1 * PdfPageFormat.mm,
              ),
              child: _thermalLabel(lot),
            ),
          ),
        );
      }
    }

    return document.save();
  }

  /// The width of one label on the A4 sheet.
  double get _a4LabelWidth {
    final page = _orientation == _A4Orientation.landscape
        ? PdfPageFormat.a4.landscape
        : PdfPageFormat.a4;
    final usable = page.width - 2 * (6 * PdfPageFormat.mm);
    final gaps = (_orientation.columns - 1) * (2.5 * PdfPageFormat.mm);
    return (usable - gaps) / _orientation.columns;
  }

  /// The label of one thermal roll size.
  pw.Widget _thermalLabel(LotItem lot) {
    final small = _labelSize == _LabelSize.roll35x22;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              _shopName.toUpperCase(),
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: pw.TextStyle(
                fontSize: small ? 5.5 : 6.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              lot.variant.productName,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: pw.TextStyle(
                fontSize: small
                    ? 5.5
                    : lot.variant.productName.length > 22
                    ? 6.5
                    : 7.2,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if (lot.attributeText.isNotEmpty)
              pw.Text(
                lot.attributeText,
                maxLines: 1,
                overflow: pw.TextOverflow.clip,
                style: pw.TextStyle(fontSize: small ? 5 : 5.8),
              ),
          ],
        ),
        // The QR holds the code of the lot item and nothing else: the app looks up the rest.
        // A label without a code says so instead of printing an empty square.
        if (lot.barcode == null || lot.barcode!.isEmpty)
          pw.Text('Chưa có mã', style: pw.TextStyle(fontSize: small ? 5.5 : 6.2))
        else
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(),
            data: lot.barcode!,
            drawText: false,
            width: small ? 12 * PdfPageFormat.mm : 18 * PdfPageFormat.mm,
            height: small ? 12 * PdfPageFormat.mm : 18 * PdfPageFormat.mm,
          ),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                lot.barcode ?? lot.variant.sku,
                maxLines: 1,
                overflow: pw.TextOverflow.clip,
                style: pw.TextStyle(
                  fontSize: small ? 5.5 : 6.2,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
            ),
            pw.Text(
              'Lô ${lot.lotNumber}',
              style: pw.TextStyle(fontSize: small ? 5.5 : 6.2),
            ),
          ],
        ),
      ],
    );
  }

  /// The label of the A4 grid.
  pw.Widget _a4Label(LotItem lot) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Text(
              _shopName.toUpperCase(),
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold),
            ),
            pw.Text(
              lot.variant.productName,
              maxLines: 1,
              overflow: pw.TextOverflow.clip,
              style: pw.TextStyle(fontSize: 7.2, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
        pw.BarcodeWidget(
          barcode: pw.Barcode.qrCode(),
          data: lot.barcode ?? '',
          drawText: false,
          width: 16 * PdfPageFormat.mm,
          height: 16 * PdfPageFormat.mm,
        ),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Expanded(
              child: pw.Text(
                lot.barcode ?? lot.variant.sku,
                maxLines: 1,
                overflow: pw.TextOverflow.clip,
                style: pw.TextStyle(fontSize: 6.2, fontWeight: pw.FontWeight.bold),
              ),
            ),
            pw.Text('Lô ${lot.lotNumber}', style: const pw.TextStyle(fontSize: 6.2)),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _printableItems;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('In tem mã lô hàng'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: widget.lots.isEmpty
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: MessageBanner(
                  message: 'Không có lô hàng nào có mã để in tem.',
                ),
              )
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_error != null) MessageBanner(message: _error!, isError: true),
                  const Text(
                    'Quét mã QR trên tem để điền nhanh dòng kiểm kê trong app',
                    style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '1. Chọn máy in & khổ tem',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ..._LabelSize.values.map(
                    (size) => RadioListTile<_LabelSize>(
                      value: size,
                      groupValue: _labelSize,
                      onChanged: (value) {
                        setState(() => _labelSize = value!);
                        _savePreferences();
                      },
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text(size.label, style: const TextStyle(fontSize: 13.5)),
                      subtitle: Text(size.hint, style: const TextStyle(fontSize: 11.5)),
                    ),
                  ),
                  if (_labelSize == _LabelSize.receipt80) ...[
                    const SizedBox(height: 4),
                    const Text(
                      'Bố cục trên cuộn 80 mm:',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                    RadioListTile<int>(
                      value: 1,
                      groupValue: _receiptColumns,
                      onChanged: (value) {
                        setState(() => _receiptColumns = value!);
                        _savePreferences();
                      },
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('1 tem / hàng (Lớn, nét — rộng 72 mm)', style: TextStyle(fontSize: 12.5)),
                    ),
                    RadioListTile<int>(
                      value: 2,
                      groupValue: _receiptColumns,
                      onChanged: (value) {
                        setState(() => _receiptColumns = value!);
                        _savePreferences();
                      },
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: const Text('2 tem / hàng (Tiết kiệm 50% giấy)', style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                  if (_labelSize == _LabelSize.a4) ...[
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        const Text(
                          'Hướng in:',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Radio<bool>(
                              value: true,
                              groupValue: _orientation == _A4Orientation.landscape,
                              onChanged: (value) {
                                setState(() => _orientation = _A4Orientation.landscape);
                                _savePreferences();
                              },
                            ),
                            const Text(
                              'Khổ ngang (5 cột)',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Radio<bool>(
                              value: false,
                              groupValue: _orientation == _A4Orientation.landscape,
                              onChanged: (value) {
                                setState(() => _orientation = _A4Orientation.portrait);
                                _savePreferences();
                              },
                            ),
                            const Text(
                              'Khổ dọc (4 cột)',
                              style: TextStyle(fontSize: 12.5),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  const Text(
                    '2. Số lượng tem mỗi lô',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final qty in const [1, 2, 5])
                        OutlinedButton(
                          onPressed: () => _setAllQuantities(qty),
                          child: Text('Mỗi loại $qty'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ...widget.lots.map(
                    (lot) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lot.variant.productName,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${lot.barcode ?? lot.variant.sku} • Lô ${lot.lotNumber}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    color: AppTheme.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          SizedBox(
                            width: 64,
                            child: TextFormField(
                              controller: _quantityControllers[lot.id],
                              keyboardType: TextInputType.number,
                              textAlign: TextAlign.center,
                              decoration: const InputDecoration(
                                isDense: true,
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 8,
                                ),
                              ),
                              onChanged: (value) {
                                final qty = int.tryParse(value) ?? 0;
                                setState(() => _quantities[lot.id] = qty.clamp(0, 500));
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    '3. Tùy chọn in',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  SwitchListTile(
                    value: _silentPrint,
                    onChanged: (value) {
                      setState(() => _silentPrint = value);
                      _savePreferences();
                      if (value && _printers.isEmpty) _loadPrinters();
                    },
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('In im lặng (không mở hộp thoại in)', style: TextStyle(fontSize: 13)),
                    subtitle: const Text(
                      'Gửi thẳng tới máy in đã chọn. Bật khi máy in tem đã được cấu hình sẵn.',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                  if (_silentPrint)
                    DropdownButtonFormField<Printer>(
                      initialValue: _printer,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Máy in'),
                      items: _printers
                          .map(
                            (printer) => DropdownMenuItem(
                              value: printer,
                              child: Text(
                                printer.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: _setPrinter,
                    ),
                  const SizedBox(height: 14),
                  const Text(
                    '4. Xem trước',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (items.isEmpty)
                    const MessageBanner(
                      message: 'Chưa chọn số lượng tem để in. Vui lòng tăng số lượng ở mục 2.',
                    )
                  else
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final lot in items.take(24))
                          _LabelPreview(
                            lot: lot,
                            shopName: _shopName,
                          ),
                      ],
                    ),
                  if (items.length > 24)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '… và ${items.length - 24} tem nữa.',
                        style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                      ),
                    ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _isPrinting || items.isEmpty ? null : _print,
                      icon: _isPrinting
                          ? const SizedBox(
                              height: 16,
                              width: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.print_rounded, size: 18),
                      label: Text(
                        'In ${items.length} con tem ngay',
                        style: const TextStyle(fontSize: 13.5),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _labelSize == _LabelSize.a4
                        ? 'Chế độ A4: In trên giấy decal nhiều tem'
                        : _labelSize == _LabelSize.receipt80
                            ? 'Chế độ hóa đơn: In giống luồng in bill bán hàng (cắt sát sau tem cuối)'
                            : 'Chế độ cuộn: Mỗi tem 1 trang giấy nhiệt',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The preview of one label, so the staff sees what goes on the paper.
class _LabelPreview extends StatelessWidget {
  const _LabelPreview({required this.lot, required this.shopName});

  final LotItem lot;
  final String shopName;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 150,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            shopName.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
              color: AppTheme.muted,
            ),
          ),
          Text(
            lot.variant.productName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
          if (lot.attributeText.isNotEmpty)
            Text(
              lot.attributeText,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 9.5, color: AppTheme.muted),
            ),
          const SizedBox(height: 6),
          if (lot.barcode == null || lot.barcode!.isEmpty)
            const SizedBox(
              height: 92,
              child: Center(
                child: Text('Chưa có mã', style: TextStyle(fontSize: 10)),
              ),
            )
          else
            QrImageView(
              data: lot.barcode!,
              size: 92,
              padding: EdgeInsets.zero,
              backgroundColor: Colors.white,
            ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  lot.barcode ?? lot.variant.sku,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                'Lô ${lot.lotNumber}',
                style: const TextStyle(fontSize: 9, color: AppTheme.muted),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
