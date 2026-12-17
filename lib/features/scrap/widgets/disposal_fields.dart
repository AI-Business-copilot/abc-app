import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';

/// The parts of the disposal dossier the staff state when they open a scrap order: the cause of
/// the loss and how the goods are destroyed.
///
/// The tax rules ask for both, so the server refuses an order that leaves one of them out.
///
/// The council members are not here: they are the approver and the staff member who wrote the
/// minutes, and the server writes them when the Owner approves the order.
class DisposalFields extends StatefulWidget {
  const DisposalFields({
    super.key,
    required this.causeCode,
    required this.disposalMethod,
    required this.onCauseCodeChanged,
    required this.onDisposalMethodChanged,
    this.causeDetail = '',
    this.onCauseDetailChanged,
    this.allowedCauseCodes = ScrapCauseCode.selectable,
    this.disabledCauseReasons = const {},
    this.disabled = false,
  });

  final ScrapCauseCode? causeCode;
  final DisposalMethod? disposalMethod;
  final ValueChanged<ScrapCauseCode?> onCauseCodeChanged;
  final ValueChanged<DisposalMethod?> onDisposalMethodChanged;
  final String causeDetail;
  final ValueChanged<String>? onCauseDetailChanged;
  final List<ScrapCauseCode> allowedCauseCodes;

  /// The causes that cannot be picked for this lot, with the reason shown next to them. The list
  /// stays complete so the staff sees every reason; the closed ones are greyed out.
  final Map<ScrapCauseCode, String> disabledCauseReasons;

  /// Locks every field while the order is being sent.
  final bool disabled;

  @override
  State<DisposalFields> createState() => _DisposalFieldsState();
}

class _DisposalFieldsState extends State<DisposalFields> {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Hồ sơ tiêu hủy',
          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<ScrapCauseCode>(
          initialValue: widget.causeCode,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Nguyên nhân *'),
            items: widget.allowedCauseCodes
              .map(
                (value) {
                  final reason = widget.disabledCauseReasons[value];
                  return DropdownMenuItem(
                    value: value,
                    enabled: reason == null,
                    child: Text(
                      reason == null ? value.label : '${value.label} ($reason)',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 14, color: reason == null ? null : AppTheme.subtle),
                    ),
                  );
                },
              )
              .toList(),
          onChanged: widget.disabled ? null : widget.onCauseCodeChanged,
        ),
        if (widget.causeCode?.needsDetail == true) ...[
          const SizedBox(height: 12),
          TextFormField(
            initialValue: widget.causeDetail,
            maxLength: 500,
            enabled: !widget.disabled,
            decoration: const InputDecoration(labelText: 'Chi tiết lý do hư hỏng *'),
            onChanged: widget.onCauseDetailChanged,
          ),
        ],
        const SizedBox(height: 12),
        DropdownButtonFormField<DisposalMethod>(
          initialValue: widget.disposalMethod,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Phương thức tiêu hủy *'),
          items: DisposalMethod.selectable
              .map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(value.label, style: const TextStyle(fontSize: 14)),
                ),
              )
              .toList(),
          onChanged: widget.disabled ? null : widget.onDisposalMethodChanged,
        ),
      ],
    );
  }
}

/// Checks the dossier fields before the order is sent. The server refuses an order that leaves
/// one of them out, so the screen says it up front instead of waiting for a failed request.
class DisposalValidation {
  final ScrapCauseCode? causeCode;
  final DisposalMethod? disposalMethod;

  const DisposalValidation({
    required this.causeCode,
    required this.disposalMethod,
    this.causeDetail = '',
  });

  /// The detail of the damage, asked for the causes that mean physical damage.
  final String causeDetail;

  /// The error message, or null when the fields are complete.
  String? get error {
    if (causeCode == null) return 'Vui lòng chọn nguyên nhân hủy hàng.';
    if (disposalMethod == null) return 'Vui lòng chọn phương thức tiêu hủy.';
    final detail = causeDetail.trim();
    if (causeCode!.needsDetail && detail.isEmpty) {
      return 'Vui lòng nhập chi tiết lý do hư hỏng.';
    }
    if (detail.length > 500) return 'Chi tiết lý do hư hỏng tối đa 500 ký tự.';
    return null;
  }

  bool get isValid => error == null;
}
