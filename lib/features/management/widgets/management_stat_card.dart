import 'package:flutter/material.dart';
import 'package:abc_app/core/theme/app_theme.dart';

/// Ô chỉ số dùng chung ở các màn hình quản lý và báo cáo.
class ManagementStatCard extends StatelessWidget {
  final String label;
  final String value;
  final String? note;
  final Color? valueColor;
  final IconData? icon;

  const ManagementStatCard({
    super.key,
    required this.label,
    required this.value,
    this.note,
    this.valueColor,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: AppTheme.subtle),
                const SizedBox(width: 4),
              ],
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            value,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: valueColor ?? AppTheme.primary,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          if (note != null && note!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              note!,
              style: const TextStyle(fontSize: 10, color: AppTheme.subtle),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

/// Hàng 2 hoặc 3 ô chỉ số, tự co giãn đều.
class ManagementStatRow extends StatelessWidget {
  final List<ManagementStatCard> cards;

  const ManagementStatRow({super.key, required this.cards});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: cards[i]),
          ],
        ],
      ),
    );
  }
}
