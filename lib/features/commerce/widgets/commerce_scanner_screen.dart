import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../core/theme/app_theme.dart';
import '../support/commerce_formatters.dart';

bool get supportsCommerceCamera => kIsWeb || defaultTargetPlatform == TargetPlatform.android ||
    defaultTargetPlatform == TargetPlatform.iOS || defaultTargetPlatform == TargetPlatform.macOS;

/// Giữ camera mở; chỉ đếm lượt thành công sau khi callback đã thêm hàng.
class CommerceScannerScreen extends StatefulWidget {
  const CommerceScannerScreen({super.key, required this.title, required this.onScan});
  final String title;
  final Future<String> Function(String code) onScan;
  @override
  State<CommerceScannerScreen> createState() => _CommerceScannerScreenState();
}

class _CommerceScannerScreenState extends State<CommerceScannerScreen> {
  String? _lastCode, _message;
  bool _processing = false, _manualEntry = false, _failed = false;
  int _accepted = 0;

  Future<void> _accept(String code) async {
    if (_processing || code.isEmpty || code == _lastCode) return;
    setState(() { _processing = true; _lastCode = code; _message = 'Đang kiểm tra mã $code…'; _failed = false; });
    try {
      final message = await widget.onScan(code);
      if (!mounted) return;
      setState(() { _accepted++; _message = message; });
      try { await HapticFeedback.lightImpact(); } catch (_) {
        // Thiết bị không hỗ trợ rung vẫn giữ kết quả quét thành công.
      }
    } catch (error) {
      if (mounted) setState(() { _message = errorLabel(error); _failed = true; });
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }

  Future<void> _enterCode() async {
    setState(() => _manualEntry = true);
    // Giá trị cục bộ giúp tránh dispose controller trong animation đóng dialog.
    var input = '';
    try {
      final code = await showDialog<String>(context: context, builder: (dialogContext) => AlertDialog(
        title: const Text('Nhập mã vạch / SKU'),
        content: TextField(
          autofocus: true, maxLength: 255, textInputAction: TextInputAction.done,
          decoration: const InputDecoration(labelText: 'Mã sản phẩm'),
          onChanged: (value) => input = value,
          onSubmitted: (value) => Navigator.pop(dialogContext, value),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Quay lại')),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, input), child: const Text('Thêm một đơn vị')),
        ],
      ));
      if (!mounted || code == null || code.trim().isEmpty) return;
      _lastCode = null;
      await _accept(code.trim());
    } finally {
      if (mounted) setState(() => _manualEntry = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_processing && !_manualEntry,
    child: Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: Stack(fit: StackFit.expand, children: [
        // Không truyền controller: thư viện tự dừng/tiếp tục camera khi app vào nền.
        MobileScanner(
          tapToFocus: true,
          onDetect: (capture) {
            if (_processing || _manualEntry) return;
            for (final barcode in capture.barcodes) {
              final code = barcode.rawValue?.trim();
              if (code != null && code.isNotEmpty) { _accept(code); break; }
            }
          },
          errorBuilder: (_, error) => const ColoredBox(color: AppTheme.surfaceMuted,
            child: Center(child: Padding(padding: EdgeInsets.all(24), child: Text(
              'Không mở được camera. Kiểm tra quyền camera trong cài đặt điện thoại hoặc nhập mã bên dưới.',
              textAlign: TextAlign.center,
            ))),
          ),
        ),
        const IgnorePointer(child: Align(alignment: Alignment.topCenter,
          child: Padding(padding: EdgeInsets.all(16), child: Chip(
            avatar: Icon(Icons.qr_code_scanner), label: Text('Mỗi lượt quét thêm 1 đơn vị'),
          )),
        )),
      ]),
      bottomNavigationBar: SafeArea(top: false, minimum: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('Đã thêm $_accepted đơn vị trong lượt quét này', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(_message ?? 'Sẵn sàng quét mã',
            style: TextStyle(color: _failed ? AppTheme.danger : AppTheme.primary)),
          if (_processing) const LinearProgressIndicator(),
          Wrap(spacing: 8, children: [
            OutlinedButton.icon(
              onPressed: _processing || _manualEntry || _lastCode == null ? null : () => setState(() => _lastCode = null),
              icon: const Icon(Icons.refresh), label: const Text('Quét lại mã này'),
            ),
            TextButton.icon(onPressed: _processing || _manualEntry ? null : _enterCode,
              icon: const Icon(Icons.keyboard_outlined), label: const Text('Nhập mã')),
          ]),
          FilledButton(onPressed: _processing || _manualEntry ? null : () => Navigator.pop(context),
            child: const Text('Xong')),
        ]),
      ),
    ),
  );
}
