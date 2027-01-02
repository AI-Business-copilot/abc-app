import 'package:material_ui/material_ui.dart';
import 'dart:async';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/realtime/realtime_service.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/screens/audit_create_screen.dart';
import 'package:abc_app/features/audits/screens/audit_detail_screen.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';

/// F07 — the list of stock audits, with a status filter.
class AuditsListScreen extends StatefulWidget {
  const AuditsListScreen({super.key});

  @override
  State<AuditsListScreen> createState() => _AuditsListScreenState();
}

class _AuditsListScreenState extends State<AuditsListScreen> {
  final _service = AuditsService();

  List<StockAudit> _audits = [];
  PaginationInfo _pagination = PaginationInfo.empty;
  /// Audits per status (plus `ALL`), shown on the filter chips.
  Map<String, int> _statusCounts = const {};
  String? _status;
  bool _isLoading = false;
  String? _error;
  RealtimeHandle? _realtime;

  /// The keyword the staff types, searched on the server over the whole list.
  final _searchController = TextEditingController();
  String _keyword = '';
  /// The pending search, sent after the typing pauses so each key does not cost a request.
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _load();
    _watchRealtime();
  }

  /// Một đợt kiểm kê mới hoặc trạng thái đổi thì danh sách tự cập nhật.
  Future<void> _watchRealtime() async {
    final businessId = await AuthService.getActiveBusinessId();
    if (!mounted || businessId == null) return;
    _realtime = RealtimeService.instance.subscribe(
      subscriptions: [
        RealtimeSubscription(
          table: 'stock_audits',
          filterColumn: 'business_id',
          filterValue: businessId,
        ),
      ],
      onChange: () => _load(silent: true),
    );
  }

  @override
  void dispose() {
    _realtime?.dispose();
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  /// The keyword is searched by the server, so the list reloads from the first page.
  void _onSearchChanged(String value) {
    setState(() => _keyword = value);
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _load();
    });
  }

  /// The audits of the current page. The server already applied the keyword.
  List<StockAudit> get _visibleAudits => _audits;

  Future<void> _load({int? page, bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final result = await _service.listAudits(status: _status, search: _keyword, page: page ?? 1);
      if (!mounted) return;
      setState(() {
        _audits = result.audits;
        _pagination = result.pagination;
        _statusCounts = result.statusCounts;
        if (silent) _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted && !silent) setState(() => _isLoading = false);
    }
  }

  /// Owner: delete a draft straight from the list.
  Future<void> _deleteAudit(StockAudit audit) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Xoá đợt kiểm kê?'),
        content: Text(
          'Xoá đợt kiểm kê ${audit.auditCode}? Toàn bộ dòng đã giao sẽ bị xoá. '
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

    try {
      await _service.deleteAudit(audit.id);
      if (!mounted) return;
      _load();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.background,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: const TextStyle(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Tìm theo mã đợt kiểm kê',
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  isDense: true,
                  suffixIcon: _keyword.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            _searchDebounce?.cancel();
                            _searchController.clear();
                            setState(() => _keyword = '');
                            _load();
                          },
                        ),
                ),
              ),
            ),
            FilterChipBar<String?>(
              options: const [
                null,
                'DRAFT',
                'IN_PROGRESS',
                'PENDING_APPROVAL',
                'DONE',
                'CANCELLED',
              ],
              selected: _status,
              labelOf: (value) {
                final count = _statusCounts[value ?? 'ALL'];
                final suffix = count == null ? '' : ' ($count)';
                switch (value) {
                  case 'DRAFT':
                    return 'Nháp$suffix';
                  case 'IN_PROGRESS':
                    return 'Đang thực hiện$suffix';
                  case 'PENDING_APPROVAL':
                    return 'Chờ duyệt$suffix';
                  case 'DONE':
                    return 'Hoàn thành$suffix';
                  case 'CANCELLED':
                    return 'Đã hủy$suffix';
                  default:
                    return 'Tất cả$suffix';
                }
              },
              onSelected: (value) {
                setState(() => _status = value);
                _load();
              },
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppTheme.primary,
                onRefresh: _load,
                child: _isLoading && _audits.isEmpty
                    ? const Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                        ),
                      )
                    : _error != null
                        ? ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              const SizedBox(height: 40),
                              MessageBanner(message: _error!, isError: true),
                            ],
                          )
                        : _visibleAudits.isEmpty
                            ? ListView(
                                children: const [
                                  SizedBox(height: 40),
                                  EmptyStateView(
                                    title: 'Chưa có đợt kiểm kê nào',
                                    subtitle: 'Chủ cửa hàng tạo đợt kiểm kê và giao dòng cho nhân viên.',
                                    icon: Icons.fact_check_outlined,
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                                itemCount: _visibleAudits.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final audit = _visibleAudits[index];
                                  return _AuditCard(
                                    audit: audit,
                                    onTap: () async {
                                      await Navigator.of(context).push(
                                        MaterialPageRoute(
                                          builder: (_) => AuditDetailScreen(auditId: audit.id),
                                        ),
                                      );
                                      _load();
                                    },
                                    onDelete: audit.status == AuditStatus.draft &&
                                            AuthService.hasPermission(AppPermissions.auditCreate)
                                        ? () => _deleteAudit(audit)
                                        : null,
                                  );
                                },
                              ),
              ),
            ),
            if (_pagination.totalPages > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Trang ${_pagination.page}/${_pagination.totalPages}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                    ),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: _pagination.page <= 1
                              ? null
                              : () => _load(page: _pagination.page - 1),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          child: const Text('Trước', style: TextStyle(fontSize: 12)),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: _pagination.page >= _pagination.totalPages
                              ? null
                              : () => _load(page: _pagination.page + 1),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          ),
                          child: const Text('Sau', style: TextStyle(fontSize: 12)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (AuthService.hasPermission(AppPermissions.auditCreate))
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push<bool>(
                        MaterialPageRoute(builder: (_) => const AuditCreateScreen()),
                      );
                      // The create screen opens the audit itself, so this returns when the owner
                      // leaves that audit. The list is refreshed either way.
                      _load();
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tạo đợt kiểm kê'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AuditCard extends StatelessWidget {
  const _AuditCard({required this.audit, required this.onTap, this.onDelete});

  final StockAudit audit;
  final VoidCallback onTap;
  /// Set for a draft the owner may delete.
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final status = audit.status;
    final color = switch (status) {
      AuditStatus.draft => AppTheme.muted,
      AuditStatus.inProgress => AppTheme.warning,
      AuditStatus.pendingApproval => AppTheme.accent,
      AuditStatus.done => AppTheme.success,
      AuditStatus.cancelled => AppTheme.muted,
    };

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    audit.auditCode,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: AppTheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Phạm vi: ${audit.scopeType.label}'
                    '${audit.categoryName != null && audit.categoryName!.isNotEmpty ? ' • Danh mục: ${audit.categoryName}' : ''}'
                    '${audit.shelfLabel != null && audit.shelfLabel!.isNotEmpty ? ' • ${audit.shelfLabel}' : ''}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${audit.itemCount} dòng • '
                    '${audit.countStartAt == null ? 'Chưa bắt đầu' : 'Bắt đầu ${formatDay(audit.countStartAt)}'}',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                  ),
                  if (audit.completedAt != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'Hoàn thành ${formatDay(audit.completedAt)}',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                  ],
                ],
              ),
            ),
            StatusBadge(label: status.label, color: color),
            if (onDelete != null) ...[
              const SizedBox(width: 4),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.danger),
                tooltip: 'Xoá đợt kiểm kê',
                onPressed: onDelete,
              ),
            ],
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.subtle),
          ],
        ),
      ),
    );
  }
}
