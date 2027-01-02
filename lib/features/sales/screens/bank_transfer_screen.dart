import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../auth/services/auth_service.dart';
import '../../commerce/models/commerce_models.dart';
import '../../commerce/support/commerce_formatters.dart';
import '../../commerce/widgets/commerce_display.dart';
import '../../payments/bank_settings_screen.dart';
import '../services/sales_service.dart';

/// Only a verified backend completion may finish this screen successfully.
class BankTransferScreen extends StatefulWidget {
  const BankTransferScreen({super.key, required this.api, required this.order});
  final SalesService api;
  final Json order;
  @override
  State<BankTransferScreen> createState() => _BankTransferScreenState();
}

class _BankTransferScreenState extends State<BankTransferScreen>
    with WidgetsBindingObserver {
  Json? data;
  String? error;
  bool loading = false, foreground = true, finished = false;
  Timer? timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    request(create: true);
    timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (foreground && !finished && data?['configured'] == true) request();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && !finished) {
      if (data?['completed'] == true) {
        complete();
      } else {
        request();
      }
    }
  }

  void complete() {
    if (!mounted || !foreground || finished) return;
    finished = true;
    timer?.cancel();
    Navigator.pop(context, true);
  }

  Future<void> request({bool create = false}) async {
    if (loading || finished) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await widget.api.bankTransfer(
        textOf(widget.order['id']),
        check: !create,
      );
      if (!mounted) return;
      if (result['completed'] == true) {
        setState(() => data = result);
        complete();
        return;
      }
      if (result['status'] == 'EXPIRED' || result['status'] == 'CANCELLED') {
        timer?.cancel();
      }
      setState(() => data = result);
    } catch (e) {
      if (mounted) setState(() => error = errorLabel(e));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final payment = object(data?['payment']);
    final reason = data?['reason'];
    final status = data?['status'];
    final terminal = status == 'CANCELLED' || status == 'EXPIRED';
    final reconciliation =
        data?['reconciliationRequired'] == true || reason == 'LEGACY_QR';
    final paid = num.tryParse(textOf(payment['amountPaid'])) ?? 0;
    final partial = paid > 0 && status != 'PAID';
    final qr = textOf(payment['qrCode']);
    final showPayment =
        !terminal && !reconciliation && status != 'PAID' && !partial;
    final uri = Uri.tryParse(textOf(payment['checkoutUrl']));
    return Scaffold(
      appBar: AppBar(title: const Text('Thanh toán chuyển khoản')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(
                textOf(widget.order['orderCode']),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                moneyLabel(widget.order['totalNetAmount']),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 36,
                  fontWeight: FontWeight.w700,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              const SizedBox(height: 20),
              if (data == null && loading)
                const Center(child: CircularProgressIndicator()),
              if (reason == 'BANK_MISSING' ||
                  reason == 'CONNECTION_REQUIRED') ...[
                const Icon(Icons.account_balance_outlined, size: 48),
                Text(
                  reason == 'BANK_MISSING'
                      ? 'Cửa hàng chưa có ngân hàng nhận tiền.'
                      : 'Kết nối thanh toán cần được chủ cửa hàng kiểm tra.',
                ),
                if (data?['ownerNotified'] == true)
                  const Text('Đã gửi thông báo đến chủ cửa hàng.'),
                if (AuthService.isOwner && reason == 'BANK_MISSING')
                  FilledButton(
                    onPressed: () async {
                      await Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => BankSettingsScreen(api: widget.api),
                        ),
                      );
                      if (mounted) request(create: true);
                    },
                    child: const Text('Thêm ngân hàng nhận tiền'),
                  ),
              ] else if (reconciliation) ...[
                const Icon(Icons.manage_search, size: 48),
                const Text(
                  'Đơn cần chủ cửa hàng đối soát. Không yêu cầu khách chuyển khoản thêm.',
                ),
                if (data?['ownerNotified'] == true)
                  const Text('Đã gửi thông báo đến chủ cửa hàng.'),
              ] else if (terminal)
                Text(
                  status == 'EXPIRED'
                      ? 'Mã thanh toán đã hết hạn. Tải lại đơn để kiểm tra trước khi tiếp tục.'
                      : 'Yêu cầu thanh toán đã hủy. Tải lại đơn để kiểm tra trạng thái.',
                )
              else if (status == 'PAID')
                const Text(
                  'Đã nhận tiền. Hệ thống đang hoàn tất đơn, vui lòng chờ…',
                  textAlign: TextAlign.center,
                )
              else if (partial) ...[
                InfoRow('Đã nhận', moneyLabel(payment['amountPaid'])),
                InfoRow('Còn thiếu', moneyLabel(payment['amountRemaining'])),
                const Text(
                  'Đã nhận một phần tiền. Chờ đối soát; không quét lại mã thanh toán toàn bộ đơn.',
                ),
              ] else if (showPayment && qr.isNotEmpty) ...[
                Center(
                  child: Container(
                    color: Colors.white,
                    padding: const EdgeInsets.all(12),
                    child: QrImageView(
                      data: qr,
                      size: 260,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Khách quét mã và chuyển tiền',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                InfoRow('Nội dung chuyển khoản', payment['reference']),
                const Text(
                  'Đang chờ thanh toán. Khi nhận đủ tiền, đơn tự hoàn tất và in bill theo cài đặt.',
                  textAlign: TextAlign.center,
                ),
              ],
              if (data?['configured'] == true && showPayment && qr.isEmpty)
                const Text(
                  'Yêu cầu thanh toán đã có trên hệ thống. Mở trang thanh toán hoặc kiểm tra trạng thái; không lập thêm yêu cầu thu tiền.',
                ),
              if (showPayment && uri?.scheme == 'https' && uri!.host.isNotEmpty)
                TextButton.icon(
                  onPressed: () async {
                    try {
                      if (!await launchUrl(
                            uri,
                            mode: LaunchMode.externalApplication,
                          ) &&
                          mounted) {
                        setState(
                          () => error = 'Không mở được trang thanh toán.',
                        );
                      }
                    } catch (e) {
                      if (mounted) setState(() => error = errorLabel(e));
                    }
                  },
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Mở trang thanh toán'),
                ),
              ErrorNotice(error),
              const SizedBox(height: 16),
              if (!terminal)
                OutlinedButton.icon(
                  onPressed: loading
                      ? null
                      : () => request(
                          create:
                              data == null ||
                              reason == 'BANK_MISSING' ||
                              reason == 'CONNECTION_REQUIRED',
                        ),
                  icon: loading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync),
                  label: Text(
                    loading ? 'Đang kiểm tra…' : 'Kiểm tra trạng thái',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
