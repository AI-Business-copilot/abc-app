import 'package:abc_app/features/commerce/models/commerce_models.dart';
import 'package:material_ui/material_ui.dart';

class ErrorNotice extends StatelessWidget {
  const ErrorNotice(this.message, {super.key});
  final String? message;
  @override
  Widget build(BuildContext context) => message == null || message!.isEmpty
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Text(
            message!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        );
}

class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final Object? value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: Text(label)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            textOf(value),
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}

class CommerceCard extends StatelessWidget {
  const CommerceCard({super.key, required this.title, required this.children});
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

Widget ledgerView(Json record) => ExpansionTile(
  title: Text(
    'Lịch sử kho · ${records(record['inventoryLedger']).length} bút toán',
  ),
  children: records(record['inventoryLedger'])
      .map(
        (entry) => ListTile(
          title: Text(
            '${entry['transactionType']} · ${entry['quantityChanged']}',
          ),
          subtitle: Text(
            '${entry['createdAt']}\nTồn sau: ${entry['balanceAfter']}',
          ),
        ),
      )
      .toList(),
);
