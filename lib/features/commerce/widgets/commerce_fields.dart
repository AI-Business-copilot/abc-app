import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

class CommerceField extends StatelessWidget {
  const CommerceField(
    this.controller,
    this.label, {
    super.key,
    this.required = false,
    this.money = false,
    this.integer = false,
    this.maxLength,
    this.readOnly = false,
    this.onChanged,
    this.validator,
  });
  final TextEditingController controller;
  final String label;
  final bool required, money, integer, readOnly;
  final int? maxLength;
  final ValueChanged<String>? onChanged;
  final String? Function(String?)? validator;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      controller: controller,
      readOnly: readOnly,
      maxLength: maxLength,
      onChanged: onChanged,
      keyboardType: money
          ? const TextInputType.numberWithOptions(decimal: true)
          : integer
          ? TextInputType.number
          : TextInputType.text,
      decoration: InputDecoration(
        labelText: '$label${required ? ' *' : ''}',
        helperText: money ? 'Ví dụ: 12500 hoặc 12500.50' : null,
        border: const OutlineInputBorder(),
      ),
      validator:
          validator ??
          (value) {
            if (required && (value == null || value.trim().isEmpty)) {
              return 'Vui lòng nhập $label.';
            }
            try {
              if (money && value!.isNotEmpty) Money.parse(value);
              if (integer && value!.isNotEmpty) quantityOf(value);
            } on FormatException catch (e) {
              return e.message;
            }
            return null;
          },
    ),
  );
}

class DateField extends StatelessWidget {
  const DateField(
    this.controller,
    this.label, {
    super.key,
    this.required = false,
  });
  final TextEditingController controller;
  final String label;
  final bool required;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: TextFormField(
      controller: controller,
      readOnly: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        suffixIcon: IconButton(
          tooltip: 'Bỏ ngày',
          onPressed: required ? null : controller.clear,
          icon: const Icon(Icons.clear),
        ),
      ),
      validator: (value) =>
          required && (value?.isEmpty ?? true) ? 'Vui lòng chọn $label.' : null,
      onTap: () async {
        final date = await showDatePicker(
          context: context,
          initialDate: DateTime.tryParse(controller.text) ?? DateTime.now(),
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (date != null) {
          controller.text = DateFormat('yyyy-MM-dd').format(date);
        }
      },
    ),
  );
}
