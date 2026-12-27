import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/core/widgets/image_viewer.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';
import 'package:abc_app/features/audits/widgets/audit_count_image_strip.dart';

/// F07 — the owner reviews one counted row: approve it, send it back with a reason,
/// or hand it to another employee.
class AuditItemReviewScreen extends StatefulWidget {
  const AuditItemReviewScreen({
    super.key,
    required this.auditId,
    required this.itemId,
  });

  final String auditId;
  final String itemId;

  @override
  State<AuditItemReviewScreen> createState() => _AuditItemReviewScreenState();
}

class _AuditItemReviewScreenState extends State<AuditItemReviewScreen> {
  final _service = AuditsService();

  StockAudit? _audit;
  StockAuditItem? _item;
  static const int _historyPageSize = 4;
  /// The row's history. Only the owner may read it, so a staff member gets an empty list.
  List<AuditItemHistory> _histories = [];
  int _historyPage = 1;
  List<StaffMember> _members = [];
  /// Why the member list is empty, so the dropdowns do not just look empty.
  String? _membersError;
  bool _isLoading = true;
  bool _isActing = false;
  bool _isRejecting = false;
  bool _isRecounting = false;
  String? _error;
  String? _notice;

  final _recountReasonController = TextEditingController();
  final _rejectReasonController = TextEditingController();
  String? _targetUserId;
  String? _secondCounterUserId;
  /// Which counter's number the owner makes official on a conflicting row.
  String? _countSource;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _recountReasonController.dispose();
    _rejectReasonController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final audit = await _service.getAudit(widget.auditId);
      final item = await _service.getAuditItem(widget.auditId, widget.itemId);
      List<StaffMember> members = const [];
      String? membersError;
      List<AuditItemHistory> histories = const [];
      // The reassign card is shown for inventory.audit.create, so the member list has to be
      // loaded for that permission too, not only for the approval.
      if (AuthService.hasPermission(AppPermissions.auditCreate) ||
          AuthService.hasPermission(AppPermissions.auditApproveItem)) {
        try {
          members = (await _service.getMembers()).where((m) => m.isAssignable).toList();
        } catch (e) {
          membersError = apiErrorMessage(e);
        }
      }
      if (AuthService.hasPermission(AppPermissions.auditApproveItem)) {
        try {
          histories = await _service.getAuditItemHistory(widget.auditId, widget.itemId);
        } catch (_) {
          histories = const [];
        }
      }
      if (!mounted) return;
      setState(() {
        _audit = audit;
        _item = item;
        _members = members;
        _membersError = membersError;
        _histories = histories;
        _historyPage = 1;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _approve() async {
    // A disputed row has two different numbers: the owner must say which one is official.
    if (_item?.countAgreement == CountAgreement.conflict && _countSource == null) {
      setState(() => _error = 'Hai người kiểm kê có số khác nhau. Chọn số của người thứ nhất hoặc người thứ hai trước khi duyệt.');
      return;
    }
    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      final result = await _service.approveItem(
        widget.auditId,
        widget.itemId,
        countSource: _item?.countAgreement == CountAgreement.conflict ? _countSource : null,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.auditAutoApplied
                ? 'Đã duyệt. Tất cả dòng đã duyệt nên đợt kiểm kê được áp dụng vào tồn kho.'
                : 'Đã duyệt dòng kiểm kê.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _reject() async {
    final reason = _rejectReasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'Vui lòng nhập lý do để nhân viên biết cần đếm lại gì.');
      return;
    }
    if (reason.length > 1000) {
      setState(() => _error = 'Lý do không được dài quá 1000 ký tự.');
      return;
    }
    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      await _service.rejectItem(widget.auditId, widget.itemId, reason);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã trả dòng kiểm kê lại cho nhân viên để đếm lại')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  /// The owner sends a conflicting row back to BOTH counters so they count again.
  Future<void> _requestRecount() async {
    final reason = _recountReasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'Vui lòng nhập lý do để cả hai người kiểm kê biết cần đếm lại gì.');
      return;
    }
    if (reason.length > 1000) {
      setState(() => _error = 'Lý do không được dài quá 1000 ký tự.');
      return;
    }
    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      await _service.requestRecount(widget.auditId, widget.itemId, reason);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã trả dòng kiểm kê lại cho cả hai người để đếm lại')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _reassign() async {
    if (_targetUserId == null) return;
    // Every row is counted by two people, so the second counter is required.
    if (_secondCounterUserId == null) {
      setState(() => _error = 'Chọn người kiểm kê thứ hai.');
      return;
    }
    if (_secondCounterUserId == _targetUserId) {
      setState(() => _error = 'Người kiểm kê thứ hai phải khác người được giao.');
      return;
    }
    setState(() {
      _isActing = true;
      _error = null;
    });
    try {
      final updated = await _service.reassignItem(
        widget.auditId,
        widget.itemId,
        _targetUserId!,
        secondCounterUserId: _secondCounterUserId!,
      );
      if (!mounted) return;
      setState(() {
        _item = updated;
        _targetUserId = null;
        _secondCounterUserId = null;
        _notice =
            'Đã giao ${updated.sku} cho ${updated.assignedTo?.name ?? 'nhân viên mới'} '
            'và ${updated.secondCounter?.name ?? 'người kiểm kê thứ hai'}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _item;
    final audit = _audit;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Chi tiết dòng kiểm kê'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: Column(
        children: [
          if (_error != null && !_isLoading && item != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: MessageBanner(
                message: _error!,
                isError: true,
                onDismiss: () => setState(() => _error = null),
              ),
            ),
          Expanded(
            child: SafeArea(
              child: _isLoading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                      ),
                    )
                  : item == null
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: MessageBanner(
                            message: _error ?? 'Không tìm thấy dòng kiểm kê.',
                            isError: true,
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (_notice != null) MessageBanner(message: _notice!),
                            _buildItemCard(item, audit),
                            if (item.countAgreement != CountAgreement.single)
                              _buildDualCountCard(item),
                            if (audit?.status == AuditStatus.inProgress &&
                                (item.itemStatus == AuditItemStatus.pendingApproval ||
                                    item.countAgreement == CountAgreement.conflict) &&
                                AuthService.hasPermission(AppPermissions.auditApproveItem))
                              _buildReviewCard(),
                            if ((audit?.status == AuditStatus.inProgress ||
                                    audit?.status == AuditStatus.draft) &&
                                item.itemStatus == AuditItemStatus.inProgress &&
                                AuthService.hasPermission(AppPermissions.auditCreate))
                              _buildReassignCard(item),
                            if (audit?.status == AuditStatus.inProgress &&
                                item.countAgreement == CountAgreement.conflict &&
                                AuthService.hasPermission(AppPermissions.auditApproveItem))
                              _buildRecountCard(),
                            _buildHistoryCard(),
                          ],
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHistoryCard() {
    if (_histories.isEmpty) return const SizedBox.shrink();
    final totalPages = math.max(1, (_histories.length / _historyPageSize).ceil());
    final page = math.min(_historyPage, totalPages);
    final visible = _histories
        .skip((page - 1) * _historyPageSize)
        .take(_historyPageSize)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Lịch sử dòng',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
              ),
              const SizedBox(height: 2),
              const Text(
                'Mỗi lần được duyệt, từ chối hoặc yêu cầu đếm lại đều được ghi lại kèm số của '
                'từng người kiểm kê.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
              ),
              const SizedBox(height: 8),
              ...visible.map(
                (history) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.background,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppTheme.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${history.action.label} • lần ${history.revision}'
                          '${history.createdAt == null ? '' : ' • ${formatDateTime(history.createdAt)}'}'
                          '${history.actor == null ? '' : ' • ${history.actor!.name}'}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.primary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Số của dòng lúc đó: ${history.countedQty} dùng được'
                          '${history.countedDamagedQty > 0 ? ', ${history.countedDamagedQty} hàng hỏng' : ''}'
                          ' (tồn khi bắt đầu: ${history.snapshotQty})',
                          style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                        ),
                        for (final count in history.counts)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: _HistoryEmployeeCard(
                              count: count,
                              images: history.images,
                              lotExpirationDate: history.lotExpirationDate,
                              lotManufacturingDate: history.lotManufacturingDate,
                            ),
                          ),
                        // The reason sits below the numbers and the photos.
                        if (history.reason != null && history.reason!.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppTheme.warningBg,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: AppTheme.warning.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Lý do ${history.action.label.toLowerCase()}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.warning,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  history.reason!,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppTheme.warning,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              if (totalPages > 1) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Trang $page/$totalPages',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: page <= 1
                              ? null
                              : () => setState(() => _historyPage = page - 1),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          ),
                          child: const Text('Trước', style: TextStyle(fontSize: 11.5)),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton(
                          onPressed: page >= totalPages
                              ? null
                              : () => setState(() => _historyPage = page + 1),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          ),
                          child: const Text('Sau', style: TextStyle(fontSize: 11.5)),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildItemCard(StockAuditItem item, StockAudit? audit) {
    final diff = item.resolvedDiff;

    // A row of a draft has not been counted yet, so it must not claim to be counting.
    final isDraftRow =
        audit?.status == AuditStatus.draft && item.itemStatus == AuditItemStatus.inProgress;
    final statusColor = isDraftRow
        ? AppTheme.muted
        : switch (item.itemStatus) {
            AuditItemStatus.inProgress => AppTheme.warning,
            AuditItemStatus.pendingApproval => AppTheme.accent,
            AuditItemStatus.approved => AppTheme.success,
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                        color: AppTheme.primary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'SKU: ${item.sku}'
                      '${item.attributeText.isEmpty ? '' : ' • ${item.attributeText}'}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                    ),
                  ],
                ),
              ),
              StatusBadge(
                label: audit == null
                    ? item.itemStatus.label
                    : item.itemStatus.labelForAudit(audit.status),
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(child: _Field(label: 'Lô', value: item.lotNumber ?? 'Chưa chọn', valueColor: item.lotNumber == null ? AppTheme.warning : null)),
              Expanded(
                child: _Field(label: 'Hạn sử dụng', value: formatDay(item.expirationDate)),
              ),
              Expanded(
                child: _Field(label: 'Ngày sản xuất', value: formatDay(item.manufacturingDate)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          // Where the goods sit, so the reviewer knows which shelf the row is about.
          _Field(label: 'Ô kệ', value: item.shelfCell?.locationText ?? 'Chưa gán'),
          if (item.datesCorrected) ...[
            const SizedBox(height: 6),
            Text(
              'Hệ thống đang ghi: HSD ${formatDay(item.lotExpirationDate)} • NSX ${formatDay(item.lotManufacturingDate)}',
              style: const TextStyle(fontSize: 11, color: AppTheme.warning),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: AppTheme.background,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 10,
              children: [
                _StatCell(
                  child: _BigStat(
                    label: 'Trong hệ thống',
                    value: '${item.snapshotQty}',
                    color: AppTheme.primary,
                  ),
                ),
                _StatCell(
                  child: _BigStat(
                    label: 'Số lượng đếm',
                    value: '${item.countedQty}',
                    color: AppTheme.primary,
                  ),
                ),
                _StatCell(
                  child: _BigStat(
                    label: 'Số lượng hàng hỏng',
                    value: '${item.countedDamagedQty}',
                    color: AppTheme.primary,
                  ),
                ),
                _StatCell(
                  child: _BigStat(
                    label: 'Chênh lệch',
                    value: diff == null ? '—' : '${diff >= 0 ? '+' : ''}$diff',
                    color: diff == null
                        ? AppTheme.muted
                        : diff == 0
                            ? AppTheme.success
                            : AppTheme.danger,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (item.counterDetails.isNotEmpty)
            for (final detail in item.counterDetails) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.warningBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: AppTheme.warning.withValues(alpha: 0.3)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Lý do kiểm kê · ${detail.counter?.name ?? 'Người kiểm kê'}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.warning,
                      ),
                    ),
                    if (detail.countedDamagedQty > 0)
                      Text(
                        'Hàng hỏng: ${detail.countedDamagedQty} sản phẩm hư hỏng',
                        style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                      ),
                    Builder(
                      builder: (context) {
                        final count = item.counts
                            .where((count) => count.counterUserId == detail.counterUserId)
                            .firstOrNull;
                        return Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'Ngày: HSD '),
                              TextSpan(
                                text: formatDay(
                                  count?.newLotExpirationDate ?? item.lotExpirationDate,
                                ),
                                style: TextStyle(
                                  color: count?.newLotExpirationDate != null
                                      ? AppTheme.warning
                                      : AppTheme.primary,
                                  fontWeight: count?.newLotExpirationDate != null
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                              ),
                              const TextSpan(text: ' • NSX '),
                              TextSpan(
                                text: formatDay(
                                  count?.newLotManufacturingDate ?? item.lotManufacturingDate,
                                ),
                                style: TextStyle(
                                  color: count?.newLotManufacturingDate != null
                                      ? AppTheme.warning
                                      : AppTheme.primary,
                                  fontWeight: count?.newLotManufacturingDate != null
                                      ? FontWeight.w700
                                      : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                          style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      detail.discrepancyReason?.isNotEmpty == true
                          ? detail.discrepancyReason!
                          : 'Không có lý do nào được nhập.',
                      style: const TextStyle(fontSize: 12.5, color: AppTheme.primary),
                    ),
                  ],
                ),
              ),
            ],
          if (item.rejectionReason != null && item.rejectionReason!.isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.dangerBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Bị trả lại để đếm lại'
                    '${item.rejectedBy == null ? '' : ' bởi ${item.rejectedBy!.name}'}'
                    '${item.rejectedAt == null ? '' : ' lúc ${formatDateTime(item.rejectedAt)}'}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.danger,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.rejectionReason!,
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.danger),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          // The names are emails, so they are long and have no space to break on. Each field gets
          // its own line, and the name is cut with an ellipsis instead of being split mid-word.
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Field(label: 'Giao cho', value: item.assignedTo?.name ?? '—'),
              const SizedBox(height: 10),
              _Field(label: 'Người kiểm kê thứ hai', value: item.secondCounter?.name ?? '—'),
              const SizedBox(height: 10),
              _Field(label: 'Người tạo', value: item.createdBy?.name ?? '—'),
              const SizedBox(height: 10),
              _Field(
                label: 'Người gửi',
                value: item.submittedBy == null
                    ? '—'
                    : '${item.submittedBy!.name} · ${formatDateTime(item.submittedAt)}',
              ),
              const SizedBox(height: 10),
              _Field(
                label: 'Người duyệt',
                value: item.approvedBy == null
                    ? '—'
                    : '${item.approvedBy!.name} · ${formatDateTime(item.approvedAt)}',
              ),
            ],
          ),
          if (audit != null) ...[
            const SizedBox(height: 8),
            Text(
              'Đợt kiểm kê ${audit.auditCode} • Kiểm kê lô có sẵn',
              style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReviewCard() {
    if (_isRejecting) {
      return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Vì sao trả lại kết quả đếm này? *',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _rejectReasonController,
              maxLines: 3,
              maxLength: 1000,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Ví dụ: vui lòng đếm lại kệ B2, số lượng có vẻ quá thấp.',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isActing
                        ? null
                        : () => setState(() {
                            _isRejecting = false;
                            _error = null;
                          }),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isActing ? null : _reject,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                    child: const Text(
                      'Trả lại để đếm lại',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Duyệt dòng kiểm kê',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          if (_item?.countAgreement == CountAgreement.conflict) ...[
            const SizedBox(height: 10),
            const Text(
              'Hai người kiểm kê có số khác nhau. Chọn số đếm chính thức:',
              style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
            ),
            for (final option in [
              ('FIRST_COUNTER', _item?.assignedTo?.name ?? 'Người kiểm kê', _item?.counts.isNotEmpty ?? false ? _item!.counts[0] : null),
              ('SECOND_COUNTER', _item?.secondCounter?.name ?? 'Người kiểm kê thứ hai', (_item?.counts.length ?? 0) > 1 ? _item!.counts[1] : null),
            ])
              RadioListTile<String>(
                value: option.$1,
                groupValue: _countSource,
                onChanged: _isActing ? null : (value) => setState(() => _countSource = value),
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${option.$2} • dùng được ${option.$3?.countedQty ?? '—'}, hàng hỏng ${option.$3?.countedDamagedQty ?? '—'}',
                  style: const TextStyle(fontSize: 13),
                ),
                subtitle: Text.rich(
                  TextSpan(
                    children: [
                      const TextSpan(text: 'HSD '),
                      TextSpan(
                        text: formatDay(option.$3?.newLotExpirationDate ?? _item?.lotExpirationDate),
                        style: TextStyle(
                          color: option.$3?.newLotExpirationDate != null
                              ? AppTheme.warning
                              : AppTheme.muted,
                          fontWeight: option.$3?.newLotExpirationDate != null
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                      ),
                      const TextSpan(text: ' • NSX '),
                      TextSpan(
                        text: formatDay(option.$3?.newLotManufacturingDate ?? _item?.lotManufacturingDate),
                        style: TextStyle(
                          color: option.$3?.newLotManufacturingDate != null
                              ? AppTheme.warning
                              : AppTheme.muted,
                          fontWeight: option.$3?.newLotManufacturingDate != null
                              ? FontWeight.w700
                              : FontWeight.normal,
                        ),
                      ),
                    ],
                  ),
                  style: const TextStyle(fontSize: 11, color: AppTheme.muted),
                ),
              ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(
                  onPressed: _isActing ? null : _approve,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.success,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  child: const Text('Duyệt'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: _isActing
                      ? null
                      : () => setState(() {
                          _isRejecting = true;
                          _error = null;
                        }),
                  style: OutlinedButton.styleFrom(foregroundColor: AppTheme.danger),
                  child: const Text(
                    'Trả lại',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// The owner sees both counters side by side: this is the comparison that drives the decision.
  Widget _buildDualCountCard(StockAuditItem item) {
    final isConflict = item.countAgreement == CountAgreement.conflict;
    final isAgreed = item.countAgreement == CountAgreement.agreed;
    final accent = isConflict
        ? AppTheme.danger
        : isAgreed
            ? AppTheme.success
            : AppTheme.warning;
    final resolvedCounterName = item.resolvedCountUserId == null
        ? null
        : (item.counts
                .cast<AuditItemCount?>()
                .firstWhere(
                  (count) => count?.counterUserId == item.resolvedCountUserId,
                  orElse: () => null,
                )
                ?.counter
                ?.name ??
            (item.resolvedCountSource == 'SECOND_COUNTER'
                ? item.secondCounter?.name
                : item.assignedTo?.name));

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Hai người kiểm kê',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.primary),
                ),
              ),
              StatusBadge(label: item.countAgreement.label, color: accent),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            isConflict
                ? AuthService.isOwner
                    ? 'Hai người đếm khác nhau. Bạn quyết định: cho họ đếm lại hoặc dùng số liệu hiện tại.'
                    : 'Hai người đếm khác nhau. Chủ cửa hàng sẽ quyết định dùng số nào.'
                : isAgreed
                    ? AuthService.isOwner
                        ? 'Hai người đếm khớp nhau. Dòng này đã sẵn sàng để bạn duyệt.'
                        : 'Hai người đếm khớp nhau. Dòng này đang chờ chủ cửa hàng duyệt.'
                    : item.countAgreement == CountAgreement.notStarted
                        ? 'Chưa ai đếm dòng này. Hai người kiểm kê sẽ đếm riêng.'
                        : 'Đang chờ người kiểm kê còn lại gửi số liệu.',
            style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
          ),
          if (isConflict && resolvedCounterName != null) ...[
            const SizedBox(height: 6),
            Text(
              'Đã duyệt theo số của $resolvedCounterName',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppTheme.success,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _BigStat(
                  label: 'Trong hệ thống',
                  value: '${item.snapshotQty}',
                  color: AppTheme.primary,
                ),
              ),
              Expanded(
                child: _BigStat(
                  label: 'Người 1',
                  value: item.counts.isNotEmpty ? '${item.counts[0].totalCountedQty}' : '—',
                  color: AppTheme.primary,
                ),
              ),
              Expanded(
                child: _BigStat(
                  label: 'Người 2',
                  value: item.counts.length > 1 ? '${item.counts[1].totalCountedQty}' : '—',
                  color: AppTheme.primary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (final row in item.counterRows)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.background,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            row.name,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ),
                        Text(
                          row.hasCount
                              ? (row.submittedAt != null
                                  ? 'Đã nộp ${formatDateTime(row.submittedAt)}'
                                  : 'Chưa nộp')
                              : 'Chưa đếm',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: !row.hasCount
                                ? AppTheme.muted
                                : row.isSubmitted
                                    ? AppTheme.success
                                    : AppTheme.warning,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      row.hasCount
                          ? 'Dùng được: ${row.countedQty} • Hàng hỏng: ${row.countedDamagedQty} '
                              '• Tổng: ${row.countedQty! + (row.countedDamagedQty ?? 0)}'
                          : 'Chưa đếm dòng này.',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: 'Ngày sửa (HSD / NSX): '),
                          TextSpan(
                            text: 'HSD ${formatDay(row.count?.newLotExpirationDate ?? item.lotExpirationDate)}',
                            style: TextStyle(
                              color: row.count?.newLotExpirationDate != null
                                  ? AppTheme.warning
                                  : AppTheme.primary,
                              fontWeight: row.count?.newLotExpirationDate != null
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                          const TextSpan(text: ' / '),
                          TextSpan(
                            text: 'NSX ${formatDay(row.count?.newLotManufacturingDate ?? item.lotManufacturingDate)}',
                            style: TextStyle(
                              color: row.count?.newLotManufacturingDate != null
                                  ? AppTheme.warning
                                  : AppTheme.primary,
                              fontWeight: row.count?.newLotManufacturingDate != null
                                  ? FontWeight.w700
                                  : FontWeight.normal,
                            ),
                          ),
                        ],
                      ),
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.muted),
                    ),
                    if (row.count?.discrepancyReason != null &&
                        row.count!.discrepancyReason!.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      // The reason is written freely, so it gets its own labelled block and wraps
                      // over as many lines as it needs.
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.surface,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lý do chênh lệch',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.muted,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              row.count!.discrepancyReason!,
                              style: const TextStyle(fontSize: 11.5, color: AppTheme.primary),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // The photos each counter took of the broken goods, so the owner can judge the row.
                    if (row.images.isNotEmpty && row.countId != null) ...[
                      const SizedBox(height: 8),
                      AuditCountImageStrip(
                        auditId: widget.auditId,
                        countId: row.countId!,
                        images: row.images,
                        itemId: widget.itemId,
                        service: _service,
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// The owner's resolution for a conflicting row: send both counters back for a recount.
  Widget _buildRecountCard() {
    if (_isRecounting) {
      return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Vì sao cần đếm lại? *',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.primary),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _recountReasonController,
              maxLines: 3,
              maxLength: 1000,
              style: const TextStyle(fontSize: 14),
              decoration: const InputDecoration(
                hintText: 'Ví dụ: hai bên đếm khác nhau, đếm lại kệ B2 cho khớp.',
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _isActing
                        ? null
                        : () => setState(() {
                              _isRecounting = false;
                              _error = null;
                            }),
                    child: const Text('Hủy'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: _isActing ? null : _requestRecount,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.warning),
                    child: const Text('Cho đếm lại'),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.dangerBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.danger.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Hai người có số liệu khác nhau',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppTheme.danger),
          ),
          const SizedBox(height: 4),
          const Text(
            'Bạn là người quyết định. Cho cả hai kiểm kê đếm lại từ đầu, hoặc dùng số liệu hiện tại để duyệt.',
            style: TextStyle(fontSize: 11.5, color: AppTheme.danger),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isActing
                  ? null
                  : () => setState(() {
                        _isRecounting = true;
                        _error = null;
                      }),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.warning,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
              child: const Text('Cho cả hai đếm lại'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReassignCard(StockAuditItem item) {
    final options = _members.where((m) => m.userId != item.assignedTo?.id).toList();
    // The second counter must be someone other than the primary assignee.
    final secondOptions = options.where((m) => m.userId != _targetUserId).toList();
    // The assignee may have left the shop since the row was handed to them.
    final assigneeInactive = item.assignedTo != null &&
        _members.isNotEmpty &&
        !_members.any((m) => m.userId == item.assignedTo!.id);
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Phân công lại',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.primary),
          ),
          const SizedBox(height: 4),
          const Text(
            'Chuyển dòng này cho nhân viên khác khi người phụ trách đã nghỉ việc hoặc không có mặt hôm nay.',
            style: TextStyle(fontSize: 11.5, color: AppTheme.muted),
          ),
          if (assigneeInactive) ...[
            const SizedBox(height: 8),
            MessageBanner(
              message: '${item.assignedTo!.name} không còn là nhân viên đang hoạt động của cửa hàng. '
                  'Hãy chuyển dòng này cho người khác.',
              isError: true,
            ),
          ],
          const SizedBox(height: 12),
          // A keyed field rebuilds when the options change, so a choice that is no longer in
          // the list cannot stay on screen.
          DropdownButtonFormField<String>(
            key: ValueKey('target-${options.map((m) => m.userId).join(',')}-$_targetUserId'),
            initialValue: _targetUserId,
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
            onChanged: (value) => setState(() => _targetUserId = value),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            key: ValueKey('second-${secondOptions.map((m) => m.userId).join(',')}-$_secondCounterUserId'),
            initialValue: secondOptions.any((m) => m.userId == _secondCounterUserId)
                ? _secondCounterUserId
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
            onChanged: (value) => setState(() => _secondCounterUserId = value),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _isActing || _targetUserId == null || _secondCounterUserId == null
                  ? null
                  : _reassign,
              child: const Text('Chuyển cho nhân viên này'),
            ),
          ),
          if (_membersError != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: MessageBanner(message: _membersError!, isError: true),
            )
          else if (_members.length < 2)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Cần ít nhất 2 nhân viên đang hoạt động để phân công (chủ cửa hàng không đếm).',
                style: TextStyle(fontSize: 11.5, color: AppTheme.warning),
              ),
            )
          else if (options.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                'Không còn nhân viên nào khác đang hoạt động để nhận dòng này.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.warning),
              ),
            ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.valueColor});

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Column(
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
          // The name is often an email, which has no space to break on, so the text is cut
          // with an ellipsis instead of being split in the middle of a word.
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: valueColor ?? AppTheme.primary,
          ),
        ),
      ],
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Three cells fit one phone row; the last two drop to a second line instead of squeezing.
    return SizedBox(width: (MediaQuery.sizeOf(context).width - 32 - 28 - 16) / 3, child: child);
  }
}

class _BigStat extends StatelessWidget {
  const _BigStat({required this.label, required this.value, required this.color});

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label.toUpperCase(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 9,
            fontWeight: FontWeight.w700,
            color: AppTheme.subtle,
            letterSpacing: 0.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
        ),
      ],
    );
  }
}

/// One employee's count in a history revision. Collapsed by default: only the employee's name
/// shows until tapped, then the whole card matches Web's employee count card.
class _HistoryEmployeeCard extends StatefulWidget {
  const _HistoryEmployeeCard({
    required this.count,
    required this.images,
    required this.lotExpirationDate,
    required this.lotManufacturingDate,
  });

  final AuditItemHistoryCount count;
  final List<AuditItemCountImage> images;
  final DateTime? lotExpirationDate;
  final DateTime? lotManufacturingDate;

  @override
  State<_HistoryEmployeeCard> createState() => _HistoryEmployeeCardState();
}

class _HistoryEmployeeCardState extends State<_HistoryEmployeeCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final count = widget.count;
    final name = count.counter?.name ?? 'Người kiểm kê';
    final photos = widget.images
        .where((image) => image.uploadedBy == count.counterUserId)
        .toList();
    final total = count.countedQty + count.countedDamagedQty;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  Icon(
                    _expanded ? Icons.expand_less : Icons.expand_more,
                    size: 16,
                    color: AppTheme.muted,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.primary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      count.submittedAt == null
                          ? 'Chưa nộp'
                          : 'Đã nộp ${formatDateTime(count.submittedAt)}',
                      style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniStat(
                          label: 'Dùng được',
                          value: '${count.countedQty}',
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _MiniStat(
                          label: 'Hàng hỏng',
                          value: '${count.countedDamagedQty}',
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: _MiniStat(label: 'Tổng', value: '$total'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text.rich(
                    TextSpan(
                      children: [
                        const TextSpan(text: 'Ngày sửa (HSD / NSX): '),
                        TextSpan(
                          text: 'HSD ${formatDay(count.newLotExpirationDate ?? widget.lotExpirationDate)}',
                          style: TextStyle(
                            color: count.newLotExpirationDate != null
                                ? AppTheme.warning
                                : AppTheme.primary,
                            fontWeight: count.newLotExpirationDate != null
                                ? FontWeight.w700
                                : FontWeight.normal,
                          ),
                        ),
                        const TextSpan(text: ' / '),
                        TextSpan(
                          text: 'NSX ${formatDay(count.newLotManufacturingDate ?? widget.lotManufacturingDate)}',
                          style: TextStyle(
                            color: count.newLotManufacturingDate != null
                                ? AppTheme.warning
                                : AppTheme.primary,
                            fontWeight: count.newLotManufacturingDate != null
                                ? FontWeight.w700
                                : FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                    style: const TextStyle(fontSize: 10.5, color: AppTheme.muted),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Lý do: ${count.discrepancyReason == null || count.discrepancyReason!.isEmpty ? '—' : count.discrepancyReason}',
                    style: const TextStyle(fontSize: 11, color: AppTheme.primary),
                  ),
                  if (photos.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => ImageViewer.show(
                          context,
                          images: photos
                              .map(
                                (image) => ViewerImage(
                                  id: image.id,
                                  url: image.url,
                                  caption: '${image.uploadedByName} · ${formatDay(image.createdAt)}',
                                ),
                              )
                              .toList(),
                          index: 0,
                        ),
                        icon: const Icon(Icons.visibility_outlined, size: 15),
                        label: Text('Xem ảnh (${photos.length})'),
                        style: OutlinedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          textStyle: const TextStyle(fontSize: 11.5),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: AppTheme.background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Column(
        children: [
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 9.5, color: AppTheme.muted),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: AppTheme.primary,
            ),
          ),
        ],
      ),
    );
  }
}
