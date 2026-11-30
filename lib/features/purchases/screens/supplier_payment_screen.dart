import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:abc_app/features/commerce/support/commerce_actions.dart';
import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:abc_app/features/commerce/support/commerce_navigation.dart';
import 'package:abc_app/features/commerce/widgets/commerce_display.dart';
import 'package:abc_app/features/commerce/widgets/commerce_fields.dart';
import 'package:abc_app/features/commerce/widgets/shift_panel.dart';
import 'package:abc_app/features/purchases/services/purchases_service.dart';
import 'package:flutter/material.dart';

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
  final _amount = TextEditingController();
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
    super.dispose();
  }

  @override
  Widget build(BuildContext viewContext) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(title: Text('Trả tiền · ${receipt['receiptCode']}')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            ShiftPanel(service: widget.api, domain: 'purchases'),
            InfoRow('Tiền hàng', moneyLabel(receipt['totalAmount'])),
            InfoRow('Đã trả', moneyLabel(receipt['paidAmount'])),
            InfoRow('Còn nợ', moneyLabel(receipt['debtAmount'])),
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
                  : () => _amount.text = textOf(receipt['debtAmount']),
              child: const Text('Trả hết công nợ phiếu'),
            ),
            ErrorNotice(actionError),
            if (_uncertain)
              TextButton(
                onPressed: busy
                    ? null
                    : () => act(() async {
                        final current = await widget.api.receipt(
                          textOf(receipt['id']),
                        );
                        if (mounted) {
                          setState(() {
                            receipt = current;
                            _uncertain = false;
                            _amount.clear();
                          });
                        }
                      }),
                child: const Text('Tải lại phiếu để kiểm tra kết quả'),
              ),
            FilledButton(
              onPressed: busy || _uncertain
                  ? null
                  : () async {
                      if (!_form.currentState!.validate()) return;
                      final ok = await act(() async {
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
                          await widget.api.pay(textOf(receipt['id']), next);
                        } catch (_) {
                          if (mounted) setState(() => _uncertain = true);
                          rethrow;
                        }
                        if (mounted) Navigator.pop(context, true);
                      });
                      if (!ok && mounted) {
                        setState(
                          () => actionError =
                              '${actionError ?? ''}\nKiểm tra lại phiếu trước khi thử tiếp để tránh ghi nhận nhầm số tiền.',
                        );
                      }
                    },
              child: Text(busy ? 'Đang ghi nhận…' : 'Xác nhận đã trả tiền NCC'),
            ),
          ],
        ),
      ),
    ),
  );
}
