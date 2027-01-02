import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/audits/models/audit_models.dart';
import 'package:abc_app/features/audits/services/audits_service.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';

/// F08 — the Owner hands an expired lot over to one employee, who then files the scrap order.
///
/// The evidence photos have to be taken by the person who stands in front of the goods, so the
/// Owner never files the order himself. The task is optional: a lot nobody was given can still
/// be scrapped by any employee.
class AssignScrapTaskScreen extends StatefulWidget {
  const AssignScrapTaskScreen({super.key, required this.lotItem});

  final LotItem lotItem;

  @override
  State<AssignScrapTaskScreen> createState() => _AssignScrapTaskScreenState();
}

class _AssignScrapTaskScreenState extends State<AssignScrapTaskScreen> {
  final _lotsService = LotsService();
  final _auditsService = AuditsService();

  List<StaffMember> _members = const [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;
  String? _assignedToUserId;

  /// The employees the task can go to: active members who are not the Owner.
  List<StaffMember> get _assignableMembers =>
      _members.where((member) => member.isAssignable).toList();

  @override
  void initState() {
    super.initState();
    _assignedToUserId = widget.lotItem.scrapTask?.assignedToUserId;
    _load();
  }

  Future<void> _load() async {
    try {
      final members = await _auditsService.getMembers();
      if (!mounted) return;
      setState(() {
        _members = members;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = apiErrorMessage(e);
        _isLoading = false;
      });
    }
  }

  Future<void> _assign() async {
    if (_assignedToUserId == null || _assignedToUserId!.isEmpty) {
      setState(() => _error = 'Hãy chọn nhân viên.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await _lotsService.assignScrapTask(
        widget.lotItem.lotId,
        widget.lotItem.id,
        _assignedToUserId!,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã giao việc lập phiếu hủy hàng')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// The Owner takes the task back, so any employee may file the order again.
  Future<void> _unassign() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await _lotsService.unassignScrapTask(
        widget.lotItem.lotId,
        widget.lotItem.id,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gỡ giao việc lô hàng')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = apiErrorMessage(e));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lot = widget.lotItem;
    final task = lot.scrapTask;
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Giao việc hủy hàng'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_error != null) MessageBanner(message: _error!, isError: true),
            Text(
              '${lot.variant.productName} · ${lot.variant.sku} · lô ${lot.lotNumber}',
              style: const TextStyle(fontSize: 13, color: AppTheme.muted),
            ),
            const SizedBox(height: 8),
            Text(
              'Nhân viên được giao sẽ chụp ảnh và quét tem rồi lập phiếu hủy. Bạn vẫn duyệt phiếu sau đó.',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.muted),
            ),
            if (task != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.accent.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppTheme.accent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.assignment_ind_rounded, size: 18, color: AppTheme.accent),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Đã giao cho ${task.assignedToUserName}',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            if (_isLoading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary),
                  ),
                ),
              )
            else if (_assignableMembers.isEmpty)
              const MessageBanner(
                message: 'Cửa hàng chưa có nhân viên nào đang hoạt động.',
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _assignedToUserId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Nhân viên lập phiếu',
                ),
                items: _assignableMembers
                    .map(
                      (member) => DropdownMenuItem(
                        value: member.userId,
                        child: Text(
                          '${member.fullName} (${member.email})',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    )
                    .toList(),
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() {
                          _assignedToUserId = value;
                          _error = null;
                        }),
              ),
            const SizedBox(height: 20),
            Row(
              children: [
                const Spacer(),
                OutlinedButton(
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Hủy'),
                ),
                const SizedBox(width: 10),
                if (task != null)
                  ElevatedButton(
                    onPressed: _isSaving ? null : _unassign,
                    style: ElevatedButton.styleFrom(backgroundColor: AppTheme.danger),
                    child: _isSaving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Gỡ giao'),
                  )
                else
                  ElevatedButton(
                    onPressed: _isSaving || _isLoading ? null : _assign,
                    child: _isSaving
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Giao việc'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
