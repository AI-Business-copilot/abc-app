import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/scrap/models/scrap_models.dart';

/// The three parts of the disposal dossier the staff state when they open a scrap order: the cause
/// of the loss, how the goods are destroyed and where.
///
/// The tax rules ask for all three, so the server refuses an order that leaves one of them out.
///
/// The council members are not here: they are the approver and the staff member who wrote the
/// minutes, and the server writes them when the Owner approves the order.
class DisposalFields extends StatefulWidget {
  const DisposalFields({
    super.key,
    required this.causeCode,
    required this.disposalMethod,
    required this.disposalLocation,
    required this.onCauseCodeChanged,
    required this.onDisposalMethodChanged,
    required this.onDisposalLocationChanged,
    this.causeDetail = '',
    this.onCauseDetailChanged,
    this.allowedCauseCodes = ScrapCauseCode.selectable,
  });

  final ScrapCauseCode? causeCode;
  final DisposalMethod? disposalMethod;
  final String disposalLocation;
  final ValueChanged<ScrapCauseCode?> onCauseCodeChanged;
  final ValueChanged<DisposalMethod?> onDisposalMethodChanged;
  final ValueChanged<String> onDisposalLocationChanged;
  final String causeDetail;
  final ValueChanged<String>? onCauseDetailChanged;
  final List<ScrapCauseCode> allowedCauseCodes;

  @override
  State<DisposalFields> createState() => _DisposalFieldsState();
}

class _DisposalFieldsState extends State<DisposalFields> {
  late final TextEditingController _locationController =
      TextEditingController(text: widget.disposalLocation);

  @override
  void didUpdateWidget(covariant DisposalFields oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The parent owns the value, so the field follows it when it changes from the outside.
    if (widget.disposalLocation != _locationController.text) {
      _locationController.text = widget.disposalLocation;
    }
  }

  @override
  void dispose() {
    _locationController.dispose();
    super.dispose();
  }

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
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(value.label, style: const TextStyle(fontSize: 14)),
                ),
              )
              .toList(),
          onChanged: widget.onCauseCodeChanged,
        ),
        if (widget.causeCode?.needsDetail == true) ...[
          const SizedBox(height: 12),
          TextFormField(
            initialValue: widget.causeDetail,
            maxLength: 500,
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
          onChanged: widget.onDisposalMethodChanged,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _locationController,
          maxLength: 255,
          style: const TextStyle(fontSize: 14),
          decoration: const InputDecoration(
            labelText: 'Địa điểm tiêu hủy *',
            hintText: 'Ví dụ: Khu xử lý Quận 1',
          ),
          onChanged: widget.onDisposalLocationChanged,
        ),
      ],
    );
  }
}

/// Checks the three dossier fields before the order is sent. The server refuses an order that
/// leaves one of them out, so the screen says it up front instead of waiting for a failed request.
class DisposalValidation {
  final ScrapCauseCode? causeCode;
  final DisposalMethod? disposalMethod;
  final String disposalLocation;

  const DisposalValidation({
    required this.causeCode,
    required this.disposalMethod,
    required this.disposalLocation,
  });

  /// The error message, or null when the three fields are complete.
  String? get error {
    if (causeCode == null) return 'Vui lòng chọn nguyên nhân hủy hàng.';
    if (disposalMethod == null) return 'Vui lòng chọn phương thức tiêu hủy.';
    final location = disposalLocation.trim();
    if (location.isEmpty) return 'Vui lòng nhập địa điểm tiêu hủy.';
    if (location.length > 255) {
      return 'Địa điểm tiêu hủy không được vượt quá 255 ký tự.';
    }
    return null;
  }

  bool get isValid => error == null;
}
