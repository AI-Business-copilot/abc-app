import 'package:flutter/material.dart';
import 'package:abc_app/core/auth/permission_gate.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/realtime/realtime_service.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/screens/audit_assign_staff_screen.dart';
import 'package:abc_app/features/audits/screens/audit_count_screen.dart';
import 'package:abc_app/features/audits/screens/audit_item_review_screen.dart';
import 'package:abc_app/features/audits/screens/audit_rows_screen.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';

/// F07 — the audit detail: header stats plus the list of rows.
class AuditDetailScreen extends StatefulWidget {
  const AuditDetailScreen({
    super.key,
    required this.auditId,
    this.initialItemId,
  });

  final String auditId;
  /// When opened from a notification about one assigned row, that row's detail screen is shown.
  final String? initialItemId;

  @override
  State<AuditDetailScreen> createState() => _AuditDetailScreenState();
}

class _AuditDetailScreenState extends State<AuditDetailScreen> {
  final _service = AuditsService();

  StockAudit? _audit;
  List<StockAuditItem> _items = [];
  /// The page of rows being shown. A full store audit holds hundreds of rows.
  int _page = 1;
  int _totalPages = 1;
  /// The number of rows the server holds for the current filter.
  int _total = 0;
  static const int _pageSize = 50;
  bool _isLoading = true;
  /// The staff the counters can be resolved against, so a name is never shown as a bare id.
  List<StaffMember> _members = const [];
  bool _isActing = false;
  String? _error;
  String? _notice;
  RealtimeHandle? _realtime;
  bool _initialItemScrolled = false;
  final _initialItemKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _load();
    _watchRealtime();
  }

  /// Chủ cửa hàng gán dòng, phê duyệt hoặc từ chối thì danh sách tự cập nhật, không cần
  /// kéo để làm mới.
  void _watchRealtime() {
    _realtime = RealtimeService.instance.subscribe(
      subscriptions: [
        RealtimeSubscription(
          table: 'stock_audit_items',
          filterColumn: 'audit_id',
          filterValue: widget.auditId,
        ),
        RealtimeSubscription(
          table: 'stock_audits',
          filterColumn: 'id',
          filterValue: widget.auditId,
        ),
      ],
      onChange: () => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _realtime?.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final audit = await _service.getAudit(widget.auditId);
      final result = await _service.getAuditItems(
        widget.auditId,
        page: _page,
        pageSize: _pageSize,
        mine: AuthService.isStaff,
      );
      // The member list only backs the counter names, so a failure leaves the item JSON in charge.
      List<StaffMember> members = _members;
      if (AuthService.hasPermission(AppPermissions.auditCreate) ||
          AuthService.hasPermission(AppPermissions.auditApproveItem)) {
        try {
          members = await _service.getMembers();
        } catch (_) {
          members = _members;
        }
      }
      if (!mounted) return;
      setState(() {
        _audit = audit;
        _items = result.items;
        _members = members;
        _totalPages = result.pagination.totalPages;
        _total = result.pagination.total;
        if (silent) _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
    if (mounted) _scrollToInitialItem();
  }

  /// A notification can point at one assigned row: bring it into view once the list loads.
  void _scrollToInitialItem() {
    final itemId = widget.initialItemId;
    if (itemId == null || _initialItemScrolled || _isLoading || _error != null) return;
    if (!_items.any((item) => item.id == itemId)) return;
    _initialItemScrolled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final context = _initialItemKey.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          alignment: 0.5,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final audit = _audit;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: Text(audit?.auditCode ?? 'Đợt kiểm kê'),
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
            : audit == null
                ? Padding(
                    padding: const EdgeInsets.all(16),
                    child: MessageBanner(message: _error ?? 'Không tìm thấy đợt kiểm kê.', isError: true),
                  )
                : RefreshIndicator(
                    color: AppTheme.primary,
                    onRefresh: _load,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        if (_error != null) MessageBanner(message: _error!, isError: true),
                        if (_notice != null) MessageBanner(message: _notice!),
                        _HeaderCard(audit: audit),
                        const SizedBox(height: 12),
                        if (audit.status == AuditStatus.draft)
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.background,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppTheme.border),
                            ),
                            child: const Text(
                              'Đây là đợt kiểm kê nháp: nhân viên chưa thấy, nhưng các lô/SKU trong đợt đã bị khoá để F08 không lập phiếu hủy. Bạn có thể thêm, xoá dòng và xoá cả đợt cho tới khi bắt đầu kiểm kê; xoá dòng sẽ mở khoá lô tương ứng.',
                              style: TextStyle(fontSize: 12, color: AppTheme.muted),
                            ),
                          ),
                        if (audit.status == AuditStatus.draft &&
                            AuthService.hasPermission(AppPermissions.auditCreate))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: ElevatedButton.icon(
                                    onPressed: _isActing ? null : _startAudit,
                                    icon: const Icon(Icons.play_arrow_rounded, size: 18),
                                    label: const Text(
                                      'Bắt đầu',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _isActing ? null : _deleteAudit,
                                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                    label: const Text(
                                      'Xoá đợt',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        if (audit.status == AuditStatus.inProgress &&
                            AuthService.hasPermission(AppPermissions.auditCreate))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: OutlinedButton.icon(
                              onPressed: _isActing ? null : _cancelAudit,
                              icon: const Icon(Icons.cancel_outlined, size: 18),
                              label: const Text('Huỷ đợt kiểm kê'),
                            ),
                          ),
                        if ((audit.status == AuditStatus.draft ||
                                audit.status == AuditStatus.inProgress) &&
                            AuthService.hasPermission(AppPermissions.auditCreate))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: OutlinedButton.icon(
                              onPressed: _isActing ? null : _openAssignStaff,
                              icon: const Icon(Icons.group_add_outlined, size: 18),
                              label: const Text('Gán nhân viên cho dòng'),
                            ),
                          ),
                        if (audit.status == AuditStatus.inProgress &&
                            AuthService.hasPermission(AppPermissions.auditApproveItem))
                          Container(
                            padding: const EdgeInsets.all(12),
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.successBg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppTheme.success.withValues(alpha: 0.3)),
                            ),
                            child: const Text(
                              'Duyệt từng dòng bên dưới. Đợt kiểm kê được áp dụng vào tồn kho ngay khi dòng cuối cùng được duyệt.',
                              style: TextStyle(fontSize: 12, color: AppTheme.success),
                            ),
                          ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Dòng kiểm kê',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
                                color: AppTheme.primary,
                              ),
                            ),
                            if (AuthService.isStaff)
                              Text(
                                'Chỉ dòng của tôi ($_total)',
                                style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        if (_items.isEmpty)
                          EmptyStateView(
                            title: AuthService.isStaff
                                ? 'Bạn chưa được giao dòng nào'
                                : 'Chưa có dòng kiểm kê',
                            subtitle: AuthService.isStaff
                                ? 'Chỉ hiển thị các dòng được giao cho bạn trong đợt kiểm kê này.'
                                : 'Thêm SKU cần kiểm kê và giao từng dòng cho nhân viên.',
                            icon: Icons.playlist_add_check_rounded,
                            action: (audit.status == AuditStatus.draft ||
                                    audit.status == AuditStatus.inProgress) &&
                                !AuthService.isStaff
                                ? PermissionGate(
                                    permission: AppPermissions.auditCreate,
                                    child: ElevatedButton(
                                      onPressed: _openRowsEditor,
                                      child: const Text('Thêm dòng'),
                                    ),
                                  )
                                : null,
                          )
                        else
                          for (final item in _items)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _AuditItemCard(
                                key: item.id == widget.initialItemId ? _initialItemKey : null,
                                highlighted: item.id == widget.initialItemId,
                                item: item,
                                audit: audit,
                                members: _members,
                                onChanged: _load,
                                onAssign: AuthService.hasPermission(AppPermissions.auditCreate) &&
                                        (audit.status == AuditStatus.draft ||
                                            audit.status == AuditStatus.inProgress)
                                    ? () => _assignItem(item)
                                    : null,
                                onDelete: audit.status == AuditStatus.draft &&
                                        AuthService.hasPermission(AppPermissions.auditCreate)
                                    ? () => _deleteItem(item)
                                    : null,
                              ),
                            ),
                        if (_totalPages > 1)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  'Trang $_page/$_totalPages',
                                  style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                                ),
                                Row(
                                  children: [
                                    OutlinedButton(
                                      onPressed: _page <= 1
                                          ? null
                                          : () {
                                              setState(() => _page -= 1);
                                              _load();
                                            },
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                      ),
                                      child: const Text('Trước', style: TextStyle(fontSize: 12)),
                                    ),
                                    const SizedBox(width: 8),
                                    OutlinedButton(
                                      onPressed: _page >= _totalPages
                                          ? null
                                          : () {
                                              setState(() => _page += 1);
                                              _load();
                                            },
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                      ),
                                      child: const Text('Sau', style: TextStyle(fontSize: 12)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        if ((audit.status == AuditStatus.draft ||
                                audit.status == AuditStatus.inProgress) &&
                            AuthService.hasPermission(AppPermissions.auditCreate))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: OutlinedButton.icon(
                              onPressed: _openRowsEditor,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('Thêm dòng'),
                            ),
                          ),
                      ],
                    ),
                  ),
      ),
    );
  }

  /// Owner: put two counters on many rows at once.
  Future<void> _openAssignStaff() async {
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AuditAssignStaffScreen(auditId: widget.auditId),
      ),
    );
    if (changed == true) {
      setState(() => _notice = 'Đã cập nhật phân công.');
      _load();
    }
  }

  /// Owner: put two counters on one row, the same assignment the web detail offers per row.
  Future<void> _assignItem(StockAuditItem item) async {
    final options = _members.where((member) => member.userId != item.assignedTo?.id).toList();
    String? targetUserId = item.assignedTo?.id;
    String? secondCounterUserId = item.secondCounterUserId;
    String? formError;
    final assigned = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final secondOptions = options.where((m) => m.userId != targetUserId).toList();
          return AlertDialog(
            title: Text('Gán nhân viên cho dòng ${item.sku}'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Chọn hai người kiểm kê cho dòng này. Chủ cửa hàng không đếm.',
                    style: TextStyle(fontSize: 12, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: options.any((m) => m.userId == targetUserId) ? targetUserId : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Giao cho'),
                    items: options
                        .map(
                          (member) => DropdownMenuItem(
                            value: member.userId,
                            child: Text(
                              member.fullName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setLocal(() {
                      targetUserId = value;
                      if (secondCounterUserId == value) secondCounterUserId = null;
                    }),
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: secondOptions.any((m) => m.userId == secondCounterUserId)
                        ? secondCounterUserId
                        : null,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Người kiểm kê thứ hai *'),
                    items: secondOptions
                        .map(
                          (member) => DropdownMenuItem(
                            value: member.userId,
                            child: Text(
                              member.fullName,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 14),
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setLocal(() => secondCounterUserId = value),
                  ),
                  if (formError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      formError!,
                      style: const TextStyle(fontSize: 12, color: AppTheme.danger),
                    ),
                  ],
                  if (options.length < 2) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Cần ít nhất 2 nhân viên đang hoạt động để phân công (chủ cửa hàng không đếm).',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.warning),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
              ElevatedButton(
                onPressed: () {
                  if (targetUserId == null || secondCounterUserId == null) {
                    setLocal(() => formError = 'Chọn người kiểm kê thứ hai.');
                    return;
                  }
                  if (secondCounterUserId == targetUserId) {
                    setLocal(() => formError = 'Người kiểm kê thứ hai phải khác người được giao.');
                    return;
                  }
                  Navigator.pop(ctx, true);
                },
                child: const Text('Gán'),
              ),
            ],
          );
        },
      ),
    );
    if (assigned != true || targetUserId == null || secondCounterUserId == null) return;

    setState(() => _isActing = true);
    try {
      final updated = await _service.reassignItem(
        widget.auditId,
        item.id,
        targetUserId!,
        secondCounterUserId: secondCounterUserId!,
      );
      if (!mounted) return;
      setState(() {
        _notice = 'Đã giao ${updated.sku} cho ${updated.assignedTo?.name ?? 'nhân viên mới'} '
            'và ${updated.secondCounter?.name ?? 'người kiểm kê thứ hai'}.';
      });
      _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  /// Owner: remove one row of a draft.
  Future<void> _deleteItem(StockAuditItem item) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xoá dòng kiểm kê?'),
        content: Text(
          'Xoá dòng ${item.sku}'
          '${item.lotNumber != null && item.lotNumber!.isNotEmpty ? ' • Lô ${item.lotNumber}' : ''}? '
          'Thao tác này không hoàn lại được.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isActing = true);
    try {
      await _service.deleteAuditItem(widget.auditId, item.id);
      if (!mounted) return;
      setState(() => _notice = 'Đã xoá dòng kiểm kê.');
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _openRowsEditor() async {
    final audit = _audit;
    if (audit == null) return;
    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => AuditRowsScreen(auditId: audit.id),
      ),
    );
    if (added == true) {
      setState(() => _notice = 'Đã cập nhật phân công.');
      _load();
    }
  }

  /// Owner: start the counting. The SKUs are locked from this moment on.
  Future<void> _startAudit() async {
    setState(() => _isActing = true);
    try {
      await _service.startAudit(widget.auditId);
      if (!mounted) return;
      setState(() => _notice = 'Đợt kiểm kê đã bắt đầu. Các SKU liên quan đã bị khoá.');
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  /// Owner: cancel a running audit. The locked SKUs are freed again.
  Future<void> _cancelAudit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Huỷ đợt kiểm kê?'),
        content: const Text('Các SKU đang bị khoá sẽ được mở lại.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Huỷ đợt kiểm kê'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isActing = true);
    try {
      await _service.cancelAudit(widget.auditId);
      if (!mounted) return;
      setState(() => _notice = 'Đợt kiểm kê đã được huỷ. Các SKU đã được mở khoá.');
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  /// Owner: delete a draft and go back to the list.
  Future<void> _deleteAudit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xoá đợt kiểm kê?'),
        content: const Text('Toàn bộ dòng đã giao sẽ bị xoá. Thao tác này không hoàn lại được.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Huỷ'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Xoá'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isActing = true);
    try {
      await _service.deleteAudit(widget.auditId);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
      setState(() => _isActing = false);
    }
  }
}

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({required this.audit});

  final StockAudit audit;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (audit.status) {
      AuditStatus.draft => AppTheme.muted,
      AuditStatus.inProgress => AppTheme.warning,
      AuditStatus.pendingApproval => AppTheme.accent,
      AuditStatus.done => AppTheme.success,
      AuditStatus.cancelled => AppTheme.muted,
    };

    return Container(
      padding: const EdgeInsets.all(14),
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
              Expanded(
                child: Text(
                  audit.auditCode,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 16,
                    color: AppTheme.primary,
                  ),
                ),
              ),
              StatusBadge(label: audit.status.label, color: statusColor),
            ],
          ),
          const SizedBox(height: 6),
          StatusBadge(
            label: 'Kiểm kê lô có sẵn',
            color: AppTheme.accent,
            background: AppTheme.accent.withValues(alpha: 0.08),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _Stat(label: 'Số dòng', value: '${audit.itemCount}'),
              _Stat(label: 'Bắt đầu', value: formatDay(audit.countStartAt)),
              if (audit.completedAt != null)
                _Stat(label: 'Hoàn thành', value: formatDay(audit.completedAt)),
            ],
          ),
          if (audit.createdBy != null && audit.createdBy!.name.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Người tạo: ${audit.createdBy!.name}',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
          ],
          if (audit.note != null && audit.note!.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.background,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'GHI CHÚ',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.subtle,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    audit.note!,
                    style: const TextStyle(fontSize: 12, color: AppTheme.primary),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: const TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.subtle,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppTheme.primary),
          ),
        ],
      ),
    );
  }
}

class _AuditItemCard extends StatelessWidget {
  const _AuditItemCard({
    super.key,
    required this.item,
    required this.audit,
    required this.members,
    required this.onChanged,
    this.onDelete,
    this.onAssign,
    this.highlighted = false,
  });

  final StockAuditItem item;
  final StockAudit audit;
  /// The staff of the business, used to name a counter when the row only carries their id.
  final List<StaffMember> members;
  final VoidCallback onChanged;
  /// Set for a draft row the owner may remove.
  final VoidCallback? onDelete;
  /// Set for a row the owner may hand to two counters.
  final VoidCallback? onAssign;
  /// True for the row a notification pointed at.
  final bool highlighted;

  /// The name of a counter. The row usually carries it, but when only the id is sent the member
  /// list fills it in, so the owner never reads a bare "—" for someone who is assigned.
  String _counterName(UserRef? person, String? userId) {
    if (person != null && person.name.isNotEmpty) return person.name;
    final id = userId ?? person?.id;
    if (id == null || id.isEmpty) return '—';
    for (final member in members) {
      if (member.userId == id) return member.fullName;
    }
    return id;
  }

  /// Name of the counter whose number the owner made official on a conflicting row.
  String _resolvedCounterName(StockAuditItem item) {
    final id = item.resolvedCountUserId;
    if (id == null) return 'Nhân viên';
    for (final count in item.counts) {
      if (count.counterUserId == id && count.counter != null && count.counter!.name.isNotEmpty) {
        return count.counter!.name;
      }
    }
    final fallback = item.resolvedCountSource == 'SECOND_COUNTER'
        ? item.secondCounter
        : item.assignedTo;
    return _counterName(fallback, id);
  }

  @override
  Widget build(BuildContext context) {
    // A row of a draft has not been counted yet, so it must not claim to be counting.
    final isDraftRow =
        audit.status == AuditStatus.draft && item.itemStatus == AuditItemStatus.inProgress;
    final statusColor = isDraftRow
        ? AppTheme.muted
        : switch (item.itemStatus) {
            AuditItemStatus.inProgress => AppTheme.warning,
            AuditItemStatus.pendingApproval => AppTheme.accent,
            AuditItemStatus.approved => AppTheme.success,
          };

    // The owner never counts: the two counters count, the owner reviews and resolves.
    final ownCount = item.counts.where((count) => count.counterUserId == AuthService.userId).firstOrNull;
    final canCount = audit.status == AuditStatus.inProgress &&
        item.itemStatus == AuditItemStatus.inProgress &&
        ownCount?.isSubmitted != true &&
        AuthService.hasPermission(AppPermissions.auditCount) &&
        !AuthService.isOwner &&
        (item.assignedTo?.id == AuthService.userId ||
            item.secondCounterUserId == AuthService.userId);

    // The employee is one of the two counters of this row.
    final isCounterOfItem = item.assignedTo?.id == AuthService.userId ||
        item.secondCounterUserId == AuthService.userId;
    // The detail page is a read of the row, so it is open to whoever reviews it or counted it.
    final canViewDetails = AuthService.hasPermission(AppPermissions.auditApproveItem) ||
        isCounterOfItem;
    final hasTwoCounters = item.secondCounterUserId != null && item.secondCounterUserId!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlighted ? AppTheme.warningBg : AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: highlighted ? AppTheme.warning : AppTheme.border,
          width: highlighted ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'SKU: ${item.sku}'
                      '${item.attributeText.isEmpty ? '' : ' • ${item.attributeText}'}',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: item.itemStatus.labelForAudit(audit.status),
                color: statusColor,
              ),
              if (onAssign != null)
                IconButton(
                  onPressed: onAssign,
                  tooltip: 'Gán nhân viên cho dòng',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 4,
            children: [
              _MiniStat(label: 'Lô', value: item.lotNumber ?? '—'),
              _MiniStat(label: 'Ô kệ', value: item.shelfCell?.locationText ?? 'Chưa gán'),
              _MiniStat(label: 'Hệ thống', value: '${item.snapshotQty}'),
              _MiniStat(label: 'Đếm được', value: '${item.countedQty}'),
              _MiniStat(label: 'Hàng hỏng', value: '${item.countedDamagedQty}${AuthService.isOwner && hasTwoCounters ? ' (người 1)' : ''}'),
              _MiniStat(
                label: 'Chênh lệch',
                value: item.resolvedDiffText,
              ),
            ],
          ),
          const SizedBox(height: 6),
          // One line per counter: on a phone the two names squeezed into one long line were cut
          // off. A name missing from the row is looked up in the member list by id.
          Text(
            'Giao cho: ${_counterName(item.assignedTo, null)}',
            style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
          ),
          Text(
            'Kiểm kê thứ hai: ${_counterName(item.secondCounter, item.secondCounterUserId)}',
            style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
          ),
          if (item.createdBy != null && item.createdBy!.name.isNotEmpty)
            Text(
              'Người tạo: ${item.createdBy!.name}',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
          // A row without a full pair of counters cannot be counted, so it is flagged.
          if (item.assignedTo == null || item.secondCounter == null)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: StatusBadge(
                label: 'Chưa gán nhân viên',
                color: AppTheme.warning,
              ),
            ),
          // A row nobody has counted yet is not waiting for anyone, so it gets no badge.
          if (item.countAgreement == CountAgreement.pending ||
              item.countAgreement == CountAgreement.agreed ||
              item.countAgreement == CountAgreement.conflict) ...[
            const SizedBox(height: 6),
            StatusBadge(
              label: item.countAgreement.label,
              color: switch (item.countAgreement) {
                CountAgreement.conflict => AppTheme.danger,
                CountAgreement.agreed => AppTheme.success,
                CountAgreement.pending => AppTheme.warning,
                CountAgreement.notStarted => AppTheme.subtle,
                CountAgreement.single => AppTheme.subtle,
              },
            ),
          ],
          // The owner compares the two numbers here. A staff member never sees this block,
          // because the backend only sends them their own count.
          if (item.countAgreement == CountAgreement.conflict && item.counts.length == 2)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppTheme.warningBg,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.warning.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Hai người kiểm kê có số khác nhau:',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.warning,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final count in item.counts)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            count.counter?.name ?? 'Nhân viên',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                          ),
                          Text(
                            '${count.countedQty + count.countedDamagedQty}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  const Text(
                    'Cần kiểm kê lại để chủ cửa hàng quyết định.',
                    style: TextStyle(fontSize: 11, color: AppTheme.muted),
                  ),
                ],
              ),
            ),
          if (item.countAgreement == CountAgreement.conflict && item.resolvedCountUserId != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.successBg,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.success.withValues(alpha: 0.4)),
              ),
              child: Text(
                'Đã duyệt theo số của ${_resolvedCounterName(item)}',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.success,
                ),
              ),
            ),
          if (item.rejectionReason != null && item.rejectionReason!.isNotEmpty) ...[
            const SizedBox(height: 6),
            StatusBadge(label: 'Bị trả lại', color: AppTheme.danger),
            const SizedBox(height: 4),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.dangerBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bị trả lại'
                    '${item.rejectedBy == null ? '' : ' bởi ${item.rejectedBy!.name}'}:',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.danger,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.rejectionReason!,
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.danger),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (canCount)
                Expanded(
                  child: ElevatedButton(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AuditCountScreen(
                            auditId: audit.id,
                            itemId: item.id,
                          ),
                        ),
                      );
                      onChanged();
                    },
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text('Đếm', style: TextStyle(fontSize: 13)),
                  ),
                ),
              if (canCount && canViewDetails) const SizedBox(width: 8),
              if (canViewDetails)
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => AuditItemReviewScreen(
                            auditId: audit.id,
                            itemId: item.id,
                          ),
                        ),
                      );
                      onChanged();
                    },
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    child: const Text('Xem chi tiết', style: TextStyle(fontSize: 13)),
                  ),
                ),
              if (!canCount && !canViewDetails)
                const SizedBox.shrink(),
              if (onDelete != null) ...[
                const SizedBox(width: 8),
                OutlinedButton(
                  onPressed: onDelete,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.danger,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  child: const Text('Xoá dòng', style: TextStyle(fontSize: 13)),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 10, color: AppTheme.subtle, fontWeight: FontWeight.w600),
        ),
        Text(
          value,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: AppTheme.primary),
        ),
      ],
    );
  }
}
