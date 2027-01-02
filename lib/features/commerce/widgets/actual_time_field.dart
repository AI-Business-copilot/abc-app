import 'package:material_ui/material_ui.dart';
import 'package:intl/intl.dart';

class ActualTimeField extends StatelessWidget {
  const ActualTimeField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });
  final String label;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    subtitle: Text(DateFormat('dd/MM/yyyy HH:mm').format(value.toLocal())),
    trailing: const Icon(Icons.edit_calendar_outlined),
    onTap: !enabled
        ? null
        : () async {
            final local = value.toLocal(), now = DateTime.now();
            final date = await showDatePicker(
              context: context,
              initialDate: local.isAfter(now) ? now : local,
              firstDate: DateTime(2000),
              lastDate: now,
            );
            if (date == null || !context.mounted) return;
            final time = await showTimePicker(
              context: context,
              initialTime: TimeOfDay.fromDateTime(local),
            );
            if (time != null) {
              onChanged(
                DateTime(
                  date.year,
                  date.month,
                  date.day,
                  time.hour,
                  time.minute,
                ),
              );
            }
          },
  );
}
