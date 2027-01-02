import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/features/invoices/models/invoice_filters.dart';

/// Bộ lọc thời gian dùng chung cho khách hàng, sổ quỹ và báo cáo.
///
/// Dùng lại [InvoiceTimeRange]/[InvoiceDateRange] để quy tắc "mùa" và mốc
/// UTC+7 giống hệt màn hình hóa đơn, không tự tính lại ở từng nơi.
class TimeRangeFilter extends StatefulWidget {
  final InvoiceTimeRange initialRange;
  final InvoiceSeason initialSeason;
  final DateTimeRange? initialCustomRange;
  /// Trả về cả khoảng đã resolve và loại chip đang chọn để màn hình cha lưu
  /// lại lựa chọn khi build lại (đặc biệt cần cho mùa/khoảng tùy chọn).
  final void Function(InvoiceDateRange range, InvoiceTimeRange type) onChanged;
  final bool showAll;

  const TimeRangeFilter({
    super.key,
    this.initialRange = InvoiceTimeRange.all,
    this.initialSeason = InvoiceSeason.winter,
    this.initialCustomRange,
    required this.onChanged,
    this.showAll = true,
  });

  @override
  State<TimeRangeFilter> createState() => _TimeRangeFilterState();
}

class _TimeRangeFilterState extends State<TimeRangeFilter> {
  late InvoiceTimeRange _range;
  late InvoiceSeason _season;
  DateTimeRange? _customRange;

  @override
  void initState() {
    super.initState();
    _range = widget.initialRange;
    _season = widget.initialSeason;
    _customRange = widget.initialCustomRange;
  }

  List<InvoiceTimeRange> get _options {
    final values = InvoiceTimeRange.values;
    return widget.showAll ? values : values.where((e) => e != InvoiceTimeRange.all).toList();
  }

  InvoiceDateRange get _resolved => resolveInvoiceDateRange(
        range: _range,
        customFrom: _customRange?.start,
        customTo: _customRange?.end,
        season: _season,
      );

  void _emit() => widget.onChanged(_resolved, _range);

  String _label(InvoiceTimeRange range) {
    switch (range) {
      case InvoiceTimeRange.all:
        return 'Tất cả';
      case InvoiceTimeRange.today:
        return 'Hôm nay';
      case InvoiceTimeRange.week:
        return 'Tuần này';
      case InvoiceTimeRange.month:
        return 'Tháng này';
      case InvoiceTimeRange.quarter:
        return 'Quý này';
      case InvoiceTimeRange.year:
        return 'Năm nay';
      case InvoiceTimeRange.season:
        return _season.label;
      case InvoiceTimeRange.custom:
        if (_range != InvoiceTimeRange.custom || _customRange == null) return 'Tùy chọn';
        return '${_shortDay(_customRange!.start)} – ${_shortDay(_customRange!.end)}';
    }
  }

  static String _shortDay(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}';

  void _select(InvoiceTimeRange range) {
    if (range == InvoiceTimeRange.season) {
      _pickSeason();
      return;
    }
    if (range == InvoiceTimeRange.custom) {
      _pickCustomRange();
      return;
    }
    if (_range == range) return;
    setState(() => _range = range);
    _emit();
  }

  Future<void> _pickSeason() async {
    final now = DateTime.now();
    final anchor = seasonAnchorYear(now);
    final picked = await showModalBottomSheet<InvoiceSeason>(
      context: context,
      backgroundColor: AppTheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Chọn mùa',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
              ),
            ),
            for (final season in InvoiceSeason.values)
              ListTile(
                dense: true,
                leading: const Icon(Icons.eco_outlined, size: 20, color: AppTheme.accent),
                title: Text(season.label,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                subtitle: Text(
                  _seasonSubtitle(season, anchor),
                  style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                ),
                trailing: _range == InvoiceTimeRange.season && _season == season
                    ? const Icon(Icons.check_circle_rounded, size: 18, color: AppTheme.accent)
                    : null,
                onTap: () => Navigator.of(ctx).pop(season),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _season = picked;
      _range = InvoiceTimeRange.season;
    });
    _emit();
  }

  String _seasonSubtitle(InvoiceSeason season, int anchor) {
    final bounds = seasonRange(season, anchor);
    final years = bounds.from.year == bounds.to.year
        ? '${bounds.from.year}'
        : '${bounds.from.year} – ${bounds.to.year}';
    return '${season.monthsLabel} · $years';
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020, 1, 1),
      lastDate: DateTime(now.year, now.month, now.day),
      initialDateRange: _customRange,
      helpText: 'Chọn khoảng ngày',
      saveText: 'Áp dụng',
    );
    if (picked == null || !mounted) return;
    setState(() {
      _customRange = picked;
      _range = InvoiceTimeRange.custom;
    });
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 32,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 7),
        itemBuilder: (_, index) {
          final range = _options[index];
          final active = _range == range;
          return InkWell(
            onTap: () => _select(range),
            borderRadius: BorderRadius.circular(AppTheme.radiusPill),
            child: Container(
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: active ? AppTheme.primary : AppTheme.surface,
                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                border: Border.all(color: active ? AppTheme.primary : AppTheme.border),
                boxShadow: active ? AppTheme.softShadow : null,
              ),
              child: Text(
                _label(range),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: active ? FontWeight.w700 : FontWeight.w600,
                  color: active ? Colors.white : AppTheme.muted,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Hàm tiện ích mở một bottom sheet chọn 1 giá trị.
Future<T?> showManagementOptionSheet<T>({
  required BuildContext context,
  required String title,
  required List<T> options,
  required String Function(T option) label,
  T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    backgroundColor: AppTheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(title,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ),
          ),
          for (final option in options)
            ListTile(
              dense: true,
              leading: Icon(
                option == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                size: 18,
                color: option == selected ? AppTheme.accent : AppTheme.subtle,
              ),
              title: Text(label(option),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: option == selected ? FontWeight.w800 : FontWeight.w600,
                  )),
              onTap: () => Navigator.of(ctx).pop(option),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}
