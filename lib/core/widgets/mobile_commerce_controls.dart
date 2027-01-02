import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// Số lượng dễ thao tác bằng một tay, với vùng chạm tối thiểu 48 dp.
class MobileQuantityField extends StatelessWidget {
  const MobileQuantityField({super.key, required this.controller, required this.onChanged,
    this.label = 'Số lượng', this.minimum = 1, this.maximum = 2147483647, this.enabled = true});
  final TextEditingController controller;
  final VoidCallback onChanged;
  final String label;
  final int minimum, maximum;
  final bool enabled;

  void _step(int delta) {
    final next = ((int.tryParse(controller.text) ?? minimum) + delta).clamp(minimum, maximum);
    controller.value = TextEditingValue(text: '$next', selection: TextSelection.collapsed(offset: '$next'.length));
    onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final current = int.tryParse(controller.text);
    final invalid = current == null || current < minimum || current > maximum;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        IconButton.filledTonal(
          tooltip: 'Giảm $label',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: enabled && (current ?? minimum) > minimum ? () => _step(-1) : null,
          icon: const Icon(Icons.remove),
        ),
        const SizedBox(width: 8),
        Expanded(child: TextField(
          controller: controller,
          enabled: enabled,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          textAlign: TextAlign.center,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (_) => onChanged(),
          onSubmitted: (_) => FocusScope.of(context).unfocus(),
          decoration: InputDecoration(labelText: label, errorText: invalid ? 'Nhập từ $minimum đến $maximum' : null),
        )),
        const SizedBox(width: 8),
        IconButton.filledTonal(
          tooltip: 'Tăng $label',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          onPressed: enabled && (current ?? minimum) < maximum ? () => _step(1) : null,
          icon: const Icon(Icons.add),
        ),
      ]),
    );
  }
}

/// Giữ tổng tiền và thao tác chính ở cuối màn hình theo bảng màu hiện có.
class MobileCommerceBar extends StatelessWidget {
  const MobileCommerceBar({super.key, required this.title, required this.value, this.subtitle = '',
    required this.label, required this.onPressed, this.busy = false, this.error});
  final String title, value, subtitle, label;
  final VoidCallback? onPressed;
  final bool busy;
  final String? error;

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(color: AppTheme.surface,
      border: Border(top: BorderSide(color: AppTheme.border)), boxShadow: AppTheme.barShadow),
    child: SafeArea(top: false, minimum: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(title)),
          const SizedBox(width: 12),
          Expanded(child: Text(value, textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppTheme.primary))),
        ]),
        if (subtitle.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(subtitle, style: const TextStyle(color: AppTheme.muted)),
        ],
        if (error != null) ...[
          const SizedBox(height: 6),
          Text(error!, style: const TextStyle(color: AppTheme.danger)),
        ],
        const SizedBox(height: 10),
        FilledButton(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: busy ? null : onPressed,
          child: busy ? const SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(label, textAlign: TextAlign.center),
        ),
      ]),
    ),
  );
}
