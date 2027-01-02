import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';

/// F07 — the owner puts two counters on many rows of an audit at once.
///
/// It does two jobs at once, and that is why the screen looks the way it does:
///   - gán mới: a row the scope generated has no employee yet, so someone has to be put on it
///     before the counting can start;
///   - gán lại: a row already sits with an employee who quit or is off work, so the row has to
///     move to someone else.
///
/// The screen only ever rewrites the two counters of a row. Which employee the row sat with
/// before only decides which rows are shown, never what is written to them.
class AuditAssignStaffScreen extends StatefulWidget {
  const AuditAssignStaffScreen({super.key, required this.auditId});

  final String auditId;

  @override
  State<AuditAssignStaffScreen> createState() => _AuditAssignStaffScreenState();
}

class _AuditAssignStaffScreenState extends State<AuditAssignStaffScreen> {
  final _service = AuditsService();

  /// The backend caps pageSize at 200, so a large audit needs a few requests.
  static const int _pageSize = 200;
  /// Filter value for the rows nobody has been put on yet (a row the scope generated).
  static const String _noAssignee = '__none__';
  /// Filter value for "every row", so the filter itself never carries a null value.
  static const String _all = '__all__';

  List<StockAuditItem> _items = [];
  List<StaffMember> _members = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  String? _notice;
  String? _sourceUserId;
  String? _targetUserId;
  String? _secondCounterUserId;
  final Set<String> _selected = {};
  /// How many rows of this submission the server has accepted so far.
  int _progress = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final members = await _service.getMembers();
      final items = await _loadInProgressItems();
      if (!mounted) return;
      setState(() {
        _members = members.where((member) => member.isAssignable).toList();
        _items = items;
        // The rows a scope generated have nobody on them yet, so the screen opens on them: that
        // is the job the owner came here for.
        if (_sourceUserId == null && items.any((item) => item.assignedTo == null)) {
          _sourceUserId = _noAssignee;
        }
        // After the assignment the rows moved away from the employee that was being filtered, so
        // that employee may hold no row at all now. A dropdown whose value is not in its list
        // would fail, so the filter falls back to the rows without anyone.
        if (_sourceUserId != null &&
            _sourceUserId != _noAssignee &&
            !_items.any((item) => item.assignedTo?.id == _sourceUserId)) {
          _sourceUserId = _noAssignee;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Every row of the audit that is still being counted, across all pages.
  Future<List<StockAuditItem>> _loadInProgressItems() async {
    final first = await _service.getAuditItems(widget.auditId, pageSize: _pageSize);
    final all = [...first.items];
    for (var page = 2; page <= first.pagination.totalPages; page++) {
      final next = await _service.getAuditItems(widget.auditId, page: page, pageSize: _pageSize);
      all.addAll(next.items);
    }
    return all.where((item) => item.itemStatus == AuditItemStatus.inProgress).toList();
  }

  /// The employees that currently hold at least one row still being counted.
  List<UserRef> get _assignees {
    final seen = <String, UserRef>{};
    for (final item in _items) {
      final person = item.assignedTo;
      if (person != null) seen[person.id] = person;
    }
    return seen.values.toList();
  }

  bool get _hasUnassigned => _items.any((item) => item.assignedTo == null);

  /// The filter only narrows the list of rows. It never decides what is written to them.
  List<StockAuditItem> get _visible {
    if (_sourceUserId == null) return _items;
    if (_sourceUserId == _noAssignee) {
      return _items.where((item) => item.assignedTo == null).toList();
    }
    return _items.where((item) => item.assignedTo?.id == _sourceUserId).toList();
  }

  List<StaffMember> get _targetOptions =>
      _members.where((member) => member.userId != _sourceUserId).toList();

  /// Every row is counted by two people, so the second counter must differ from the first.
  List<StaffMember> get _secondCounterOptions =>
      _members.where((member) => member.userId != _targetUserId).toList();

  /// The chosen employee, or null when they are not among the members any more.
  String? get _safeTargetUserId =>
      _members.any((member) => member.userId == _targetUserId) ? _targetUserId : null;

  /// The chosen second counter, or null when they are not among the members any more.
  String? get _safeSecondCounterUserId =>
      _members.any((member) => member.userId == _secondCounterUserId) ? _secondCounterUserId : null;

  bool get _allVisibleSelected =>
      _visible.isNotEmpty && _visible.every((item) => _selected.contains(item.id));

  void _changeSource(String? value) {
    setState(() {
      _sourceUserId = value;
      _selected.clear();
      if (value == _targetUserId) _targetUserId = null;
      if (value == _secondCounterUserId) _secondCounterUserId = null;
      _error = null;
    });
  }

  void _toggleItem(String itemId) {
    setState(() {
      if (!_selected.remove(itemId)) _selected.add(itemId);
    });
  }

  void _toggleAll() {
    setState(() {
      if (_allVisibleSelected) {
        for (final item in _visible) {
          _selected.remove(item.id);
        }
      } else {
        _selected.addAll(_visible.map((item) => item.id));
      }
    });
  }

  Future<void> _submit() async {
    final target = _targetUserId;
    final second = _secondCounterUserId;
    if (target == null || _selected.isEmpty) return;
    if (second == null) {
      setState(() => _error = 'Chọn người kiểm kê thứ hai.');
      return;
    }
    if (second == target) {
      setState(() => _error = 'Người kiểm kê thứ hai phải khác người được giao.');
      return;
    }
    final ids = _visible
        .where((item) => _selected.contains(item.id))
        .map((item) => item.id)
        .toList();

    setState(() {
      _isSubmitting = true;
      _error = null;
      _notice = null;
      _progress = 0;
    });
    try {
      // The rows are assigned in one request, in chunks the server accepts. A full store audit
      // can hold hundreds of rows, so one request per row would be far too slow.
      final assigned = await _service.reassignItems(
        widget.auditId,
        ids,
        target,
        secondCounterUserId: second,
        onProgress: (moved) {
          if (mounted) setState(() => _progress = moved);
        },
      );
      if (!mounted) return;
      setState(() => _notice = 'Đã gán $assigned dòng.');
      _selected.clear();
      await _load();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      // The chunks accepted before the failure are saved on the server, so the message says how
      // many rows moved and the list is refreshed to match it.
      final moved = _progress;
      setState(
        () => _error = moved > 0
            ? 'Đã gán $moved/${ids.length} dòng. ${apiErrorMessage(e)}'
            : apiErrorMessage(e),
      );
      if (moved > 0) await _load();
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Gán nhân viên cho dòng'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                ),
              )
            : Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                      children: [
                        if (_error != null) MessageBanner(message: _error!, isError: true),
                        if (_notice != null) MessageBanner(message: _notice!),
                        const Text(
                          'Dùng cho cả hai việc: gán người cho dòng chưa có ai (dòng mới sinh ra từ '
                          'phạm vi kiểm kê), và chuyển dòng sang nhân viên khác khi người phụ trách đã '
                          'nghỉ việc hoặc không có mặt hôm nay.',
                          style: TextStyle(fontSize: 12, color: AppTheme.muted),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Chỉ các dòng đang đếm mới gán lại được. Mỗi dòng cần hai người đếm độc lập.',
                          style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
                        ),
                        const SizedBox(height: 12),
                        if (_items.isEmpty)
                          const MessageBanner(
                            message: 'Không còn dòng nào đang đếm để gán nhân viên.',
                          )
                        else if (_members.isEmpty)
                          const MessageBanner(
                            message: 'Không có nhân viên nào đang hoạt động để nhận dòng kiểm kê.',
                          )
                        else ...[
                          _buildFilterField(),
                          const SizedBox(height: 12),
                          _buildTargetField(),
                          const SizedBox(height: 12),
                          _buildSecondCounterField(),
                          const SizedBox(height: 16),
                          _buildSelectionHeader(visible),
                          const SizedBox(height: 8),
                          if (visible.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Text(
                                'Không có dòng nào đang đếm trong nhóm đã chọn.',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 12.5, color: AppTheme.muted),
                              ),
                            )
                          else
                            for (final item in visible)
                              _buildItemTile(item),
                        ],
                      ],
                    ),
                  ),
                  if (_items.isNotEmpty && _members.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed:
                                  _isSubmitting ? null : () => Navigator.of(context).pop(),
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: const Text('Đóng'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              onPressed: _isSubmitting ||
                                      _targetUserId == null ||
                                      _secondCounterUserId == null ||
                                      _selected.isEmpty
                                  ? null
                                  : _submit,
                              style: ElevatedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                              child: _isSubmitting
                                  ? SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : Text(
                                      _isSubmitting
                                          ? 'Đang gán $_progress/${_selected.length}…'
                                          : _selected.isEmpty
                                              ? 'Gán dòng'
                                              : 'Gán ${_selected.length} dòng',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  Widget _buildFilterField() {
    final assignees = _assignees;
    final activeIds = _members.map((member) => member.userId).toSet();
    // A filter value that is no longer in the list would break the dropdown.
    final value = _sourceUserId == _noAssignee && !_hasUnassigned
        ? _all
        : _sourceUserId ?? _all;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Lọc theo người đang giữ',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.muted),
        ),
        const SizedBox(height: 6),
        _DropdownField(
          value: value,
          items: [
            DropdownMenuItem<String>(
              value: _all,
              child: Text('Tất cả dòng (${_items.length})'),
            ),
            if (_hasUnassigned)
              DropdownMenuItem<String>(
                value: _noAssignee,
                child: Text(
                  'Dòng chưa gán người (${_items.where((item) => item.assignedTo == null).length})',
                ),
              ),
            for (final assignee in assignees)
              DropdownMenuItem<String>(
                value: assignee.id,
                child: Text(
                  '${assignee.name}'
                  '${activeIds.contains(assignee.id) ? '' : ' (không còn hoạt động)'}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _isSubmitting
              ? null
              : (value) => _changeSource(value == _all ? null : value),
        ),
        const SizedBox(height: 4),
        const Text(
          'Ô này chỉ lọc danh sách dòng bên dưới. Dòng chưa gán ai và dòng đang giao cho nhân viên '
          'khác đều được gán lại giống nhau.',
          style: TextStyle(fontSize: 11, color: AppTheme.muted),
        ),
      ],
    );
  }

  Widget _buildTargetField() {
    final options = _targetOptions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Giao cho *',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.muted),
        ),
        const SizedBox(height: 6),
        _DropdownField(
          key: ValueKey('target-${options.map((m) => m.userId).join(',')}-$_targetUserId'),
          value: _safeTargetUserId ?? '',
          items: [
            const DropdownMenuItem<String>(
              value: '',
              child: Text('Chọn nhân viên'),
            ),
            ...options.map(
              (member) => DropdownMenuItem<String>(
                value: member.userId,
                child: Text(
                  member.fullName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
          ],
          onChanged: _isSubmitting
              ? null
              : (value) => setState(() {
                    _targetUserId = value == null || value.isEmpty ? null : value;
                    if (_targetUserId == _secondCounterUserId) _secondCounterUserId = null;
                  }),
        ),
        if (options.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 4),
            child: Text(
              'Không còn nhân viên nào khác để nhận các dòng này.',
              style: TextStyle(fontSize: 11, color: AppTheme.warning),
            ),
          ),
      ],
    );
  }

  Widget _buildSecondCounterField() {
    final options = _secondCounterOptions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Người kiểm kê thứ hai *',
          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: AppTheme.muted),
        ),
        const SizedBox(height: 6),
        _DropdownField(
          key: ValueKey('second-${options.map((m) => m.userId).join(',')}-$_secondCounterUserId'),
          value: _safeSecondCounterUserId ?? '',
          items: [
            const DropdownMenuItem<String>(
              value: '',
              child: Text('Chọn người kiểm kê thứ hai'),
            ),
            ...options.map(
              (member) => DropdownMenuItem<String>(
                value: member.userId,
                child: Text(
                  member.fullName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
              ),
            ),
          ],
          onChanged: _isSubmitting
              ? null
              : (value) => setState(
                    () => _secondCounterUserId = value == null || value.isEmpty ? null : value,
                  ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Hai người kiểm kê độc lập. Nếu hai số khác nhau, chủ cửa hàng quyết định có kiểm kê lại '
          'hay không. Cả hai người đều được đặt lại cho dòng được chọn, nên số đếm cũ (nếu có) '
          'không còn dùng được.',
          style: TextStyle(fontSize: 11, color: AppTheme.muted),
        ),
      ],
    );
  }

  Widget _buildSelectionHeader(List<StockAuditItem> visible) {
    return Row(
      children: [
        Checkbox(
          value: _allVisibleSelected,
          onChanged: _isSubmitting || visible.isEmpty ? null : (_) => _toggleAll(),
        ),
        Expanded(
          child: Text(
            'Chọn tất cả (${visible.length} dòng)',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
          ),
        ),
        Text(
          'Đã chọn ${_selected.length}',
          style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
        ),
      ],
    );
  }

  Widget _buildItemTile(StockAuditItem item) {
    final isSelected = _selected.contains(item.id);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: _isSubmitting ? null : () => _toggleItem(item.id),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppTheme.primary : AppTheme.border,
              width: isSelected ? 1.4 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: isSelected,
                onChanged: _isSubmitting ? null : (_) => _toggleItem(item.id),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                    Text(
                      '${item.sku}${item.lotNumber != null && item.lotNumber!.isNotEmpty ? ' • Lô ${item.lotNumber}' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.assignedTo == null
                          ? 'Dòng mới — chưa gán ai'
                          : 'Đang giao cho: ${item.assignedTo!.name}'
                              '${item.secondCounter == null ? '' : ' • Kiểm kê thứ hai: ${item.secondCounter!.name}'}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: item.assignedTo == null ? AppTheme.warning : AppTheme.muted,
                        fontWeight: item.assignedTo == null ? FontWeight.w700 : FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A dropdown that looks like the other form fields of the app.
///
/// `DropdownButton` on its own has no border, so it is wrapped in an [InputDecorator] to keep the
/// same shape as the [DropdownButtonFormField] of the rest of the app.
class _DropdownField extends StatelessWidget {
  const _DropdownField({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  final String value;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?>? onChanged;

  @override
  Widget build(BuildContext context) {
    return InputDecorator(
      decoration: const InputDecoration(),
      isEmpty: value.isEmpty,
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }
}
