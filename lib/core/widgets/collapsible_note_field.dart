import 'package:material_ui/material_ui.dart';

/// Thu gọn ghi chú tùy chọn; giữ nội dung trong controller khi ẩn ô nhập.
class CollapsibleNoteField extends StatefulWidget {
  const CollapsibleNoteField({
    super.key,
    required this.controller,
    this.label = 'Ghi chú',
    this.maxLength = 1000,
    this.readOnly = false,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final int maxLength;
  final bool readOnly;
  final ValueChanged<String>? onChanged;

  @override
  State<CollapsibleNoteField> createState() => _CollapsibleNoteFieldState();
}

class _CollapsibleNoteFieldState extends State<CollapsibleNoteField> {
  final _focus = FocusNode();
  bool _expanded = false;

  void _expand() {
    setState(() => _expanded = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !widget.readOnly) _focus.requestFocus();
    });
  }

  void _collapse() {
    _focus.unfocus();
    setState(() => _expanded = false);
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _expanded
      ? Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: TextFormField(
            controller: widget.controller,
            focusNode: _focus,
            readOnly: widget.readOnly,
            minLines: 2,
            maxLines: 4,
            maxLength: widget.maxLength,
            keyboardType: TextInputType.multiline,
            onChanged: widget.onChanged,
            decoration: InputDecoration(
              labelText: widget.label,
              suffixIcon: IconButton(
                tooltip: 'Thu gọn ghi chú',
                onPressed: _collapse,
                icon: const Icon(Icons.expand_less),
              ),
            ),
          ),
        )
      : Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: widget.readOnly ? null : _expand,
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 36),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              visualDensity: VisualDensity.compact,
            ),
            icon: const Icon(Icons.note_add_outlined, size: 18),
            label: const Text('Thêm ghi chú'),
          ),
        );
}
