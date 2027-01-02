import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/commerce/widgets/shift_panel.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:material_ui/material_ui.dart';
import 'dart:math';
import '../../auth/services/auth_service.dart';
import '../../commerce/widgets/actual_time_field.dart';
import '../../../core/widgets/collapsible_note_field.dart';

class SupplierPaymentScreen extends StatefulWidget {
  const SupplierPaymentScreen({
    super.key,
    required this.api,
    required this.receipt,
  });
  final PurchasesService api;
  final Json receipt;
  @override
  State<SupplierPaymentScreen> createState() => _SupplierPaymentScreenState();
}

class _SupplierPaymentScreenState extends State<SupplierPaymentScreen>
    with CommerceActions {
  final _amount = TextEditingController(), _reference = TextEditingController();
  DateTime _paidAt = DateTime.now();
  Json? _pending;
  Object? get payable => receipt['payableAmount'] ?? receipt['debtAmount'];
  String requestId() {
    final r = Random.secure();
    final bytes = List.generate(16, (_) => r.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final h = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<void> submit() async {
    final p = _pending!;
    await widget.api.pay(
      textOf(receipt['id']),
      textOf(p['paidAmount']),
      expectedPaidAmount: textOf(p['expectedPaidAmount']),
      paymentRequestId: textOf(p['paymentRequestId']),
      paidAt: textOf(p['paidAt']),
      paymentReference: textOf(p['paymentReference']),
    );
    if (mounted) Navigator.pop(context, true);
  }

  final _form = GlobalKey<FormState>();
  late Json receipt;
  bool _uncertain = false;
  @override
  void initState() {
    super.initState();
    receipt = widget.receipt;
  }

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext viewContext) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text('Trả tiền · ${receipt['receiptCode']}')),
      body: !AuthService.isOwner
          ? const Center(
              child: Text(
                'Chỉ chủ cửa hàng được ghi nhận trả tiền nhà cung cấp.',
              ),
            )
          : Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ShiftPanel(service: widget.api, domain: 'purchases'),
                  InfoRow('Tiền hàng', moneyLabel(receipt['totalAmount'])),
                  InfoRow('Đã trả', moneyLabel(receipt['paidAmount'])),
                  InfoRow('Còn nợ', moneyLabel(payable)),
                  CommerceField(
                    _amount,
                    'Số tiền trả lần này',
                    money: true,
                    required: true,
                    readOnly: busy || _uncertain,
                  ),
                  TextButton(
                    onPressed: busy || _uncertain
                        ? null
                        : () => _amount.text = textOf(payable),
                    child: const Text('Trả hết công nợ phiếu'),
                  ),
                  ActualTimeField(
                    label: 'Thời điểm thực trả',
                    value: _paidAt,
                    enabled: !busy && !_uncertain,
                    onChanged: (v) => setState(() => _paidAt = v),
                  ),
                  CollapsibleNoteField(
                    controller: _reference,
                    label: 'Số phiếu chi / Ghi chú thanh toán',
                    maxLength: 255,
                    readOnly: busy || _uncertain,
                  ),
                  const InfoRow('Phương thức', 'Tiền mặt'),
                  ErrorNotice(actionError),
                  if (_uncertain)
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => act(() async {
                              final history = await widget.api.payments(
                                textOf(receipt['id']),
                              );
                              if (!mounted) return;
                              if (records(history['items']).any(
                                (p) =>
                                    p['paymentRequestId'] ==
                                    _pending?['paymentRequestId'],
                              )) {
                                Navigator.pop(context, true);
                                return;
                              }
                              final current = await widget.api.receipt(
                                textOf(receipt['id']),
                              );
                              if (mounted) {
                                setState(() {
                                  receipt = current;
                                  actionError =
                                      'Chưa tìm thấy khoản trả này. Có thể gửi lại cùng mã lần trả; hệ thống chống ghi nhận trùng.';
                                });
                              }
                            }),
                      child: const Text('Tải lại phiếu để kiểm tra kết quả'),
                    ),
                  if (_uncertain)
                    OutlinedButton(
                      onPressed: busy ? null : () => act(submit),
                      child: const Text('Gửi lại cùng khoản trả'),
                    ),
                  FilledButton(
                    onPressed: busy || _uncertain
                        ? null
                        : () async {
                            if (!_form.currentState!.validate()) return;
                            final ok = await act(() async {
                              final entered = Money.parse(
                                _amount.text,
                                wholeDigits: 12,
                              );
                              if (entered.isZero ||
                                  entered.compareTo(
                                        Money.parse(payable, wholeDigits: 12),
                                      ) >
                                      0) {
                                throw const FormatException(
                                  'Khoản trả phải lớn hơn 0 và không vượt số còn phải trả.',
                                );
                              }
                              if (_paidAt.isAfter(DateTime.now())) {
                                throw const FormatException(
                                  'Thời điểm thực trả không được ở tương lai.',
                                );
                              }
                              final next = paymentTotal(
                                textOf(receipt['paidAmount']),
                                _amount.text,
                                textOf(receipt['totalAmount']),
                              );
                              if (!await confirmCommerce(
                                context,
                                'Ghi nhận trả NCC?',
                                'Trả thêm ${moneyLabel(_amount.text)}. Tổng đã trả sẽ là ${moneyLabel(next)}.',
                              )) {
                                return;
                              }
                              try {
                                _pending = {
                                  'paidAmount': next,
                                  'expectedPaidAmount': textOf(
                                    receipt['paidAmount'],
                                  ),
                                  'paymentRequestId': requestId(),
                                  'paidAt': _paidAt.toUtc().toIso8601String(),
                                  'paymentReference': _reference.text.trim(),
                                };
                                await submit();
                              } catch (_) {
                                if (mounted) setState(() => _uncertain = true);
                                rethrow;
                              }
                            });
                            if (!ok && mounted) {
                              setState(
                                () => actionError =
                                    '${actionError ?? ''}\nKiểm tra lại phiếu trước khi thử tiếp để tránh ghi nhận nhầm số tiền.',
                              );
                            }
                          },
                    child: Text(
                      busy ? 'Đang ghi nhận…' : 'Xác nhận đã trả tiền NCC',
                    ),
                  ),
                ],
              ),
            ),
    ),
  );
}
