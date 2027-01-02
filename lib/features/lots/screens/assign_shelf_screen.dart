import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/network/api_error.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import 'package:abc_app/core/widgets/app_widgets.dart';
import 'package:abc_app/features/audits/models/audit_scope_models.dart';
import 'package:abc_app/features/lots/models/lot_models.dart';
import 'package:abc_app/features/lots/services/lots_service.dart';

/// F08 — put a lot on a shelf: "Kệ A2 - Tầng 3 - Ô 04".
///
/// The staff walk the positions that already exist, in the order they read them out loud: the
/// level, then the shelf on that level, then the slot. Every step only offers what the shop
/// really has, so the lot lands on a position the staff set up before.
class AssignShelfScreen extends StatefulWidget {
  const AssignShelfScreen({super.key, required this.lotItem});

  final LotItem lotItem;

  @override
  State<AssignShelfScreen> createState() => _AssignShelfScreenState();
}

class _AssignShelfScreenState extends State<AssignShelfScreen> {
  final _service = LotsService();

  List<Shelf> _shelves = const [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  /// The level, as the staff read it: "3".
  int? _level;
  /// The shelf on that level.
  String? _shelfId;
  /// The slot on that shelf.
  int? _slot;

  @override
  void initState() {
    super.initState();
    // The position the lot already sits on is filled in, so "Đổi ô kệ" starts from where it is.
    final current = widget.lotItem.shelfCell;
    if (current != null) {
      _level = current.level;
      _slot = current.slot;
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final response = await _service.getShelves();
      if (!mounted) return;
      final currentCode = widget.lotItem.shelfCell?.shelfCode;
      final currentShelf = currentCode == null
          ? null
          : response.where((shelf) => shelf.code == currentCode).firstOrNull;
      setState(() {
        _shelves = response.where((shelf) => shelf.isActive).toList();
        // The lot's shelf is filled in once the shelves are known, by its code.
        if (currentShelf != null && _shelfId == null) _shelfId = currentShelf.id;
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

  /// Every position of the shop, flattened. A deleted position holds no goods, so it is left
  /// out; the one the lot already sits on stays, so the staff do not lose it.
  List<({ShelfCell cell, Shelf shelf})> get _positions {
    final rows = <({ShelfCell cell, Shelf shelf})>[];
    for (final shelf in _shelves) {
      for (final cell in shelf.cells) {
        if (cell.isActive) rows.add((cell: cell, shelf: shelf));
      }
    }
    return rows;
  }

  /// The levels the shop already has, lowest first.
  List<int> get _levels {
    final levels = _positions.map((row) => row.cell.level).toSet().toList()..sort();
    return levels;
  }

  /// The shelves that really have a position on the chosen level.
  List<Shelf> get _shelvesOnLevel {
    if (_level == null) return _shelves;
    return _shelves
        .where((shelf) => shelf.cells.any((cell) => cell.isActive && cell.level == _level))
        .toList();
  }

  /// The slots that really exist on the chosen shelf and level.
  List<ShelfCell> get _slotsOnShelf {
    if (_level == null || _shelfId == null) return const [];
    final shelf = _shelves.where((row) => row.id == _shelfId).firstOrNull;
    if (shelf == null) return const [];
    final cells = shelf.cells
        .where((cell) => cell.isActive && cell.level == _level)
        .toList()
      ..sort((a, b) => a.slot.compareTo(b.slot));
    return cells;
  }

  Shelf? get _selectedShelf {
    if (_shelfId == null) return null;
    return _shelves.where((row) => row.id == _shelfId).firstOrNull;
  }

  Future<void> _save() async {
    if (_level == null) {
      setState(() => _error = 'Hãy chọn tầng.');
      return;
    }
    if (_shelfId == null) {
      setState(() => _error = 'Hãy chọn kệ.');
      return;
    }
    if (_slot == null) {
      setState(() => _error = 'Hãy chọn ô.');
      return;
    }

    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await _service.assignLotItemShelf(
        widget.lotItem.lotId,
        widget.lotItem.id,
        shelfId: _shelfId!,
        level: _level!,
        slot: _slot!,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã gán ô kệ cho lô hàng')),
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
    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        title: const Text('Gán ô kệ'),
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
            else if (_levels.isEmpty)
              const MessageBanner(
                message:
                    'Cửa hàng chưa có ô kệ nào. Hãy tạo kệ, tầng và ô trước khi gán hàng.',
              )
            else ...[
              const _PickerLabel('Tầng'),
              DropdownButtonFormField<int>(
                initialValue: _level,
                isExpanded: true,
                decoration: const InputDecoration(),
                items: _levels
                    .map(
                      (level) => DropdownMenuItem(
                        value: level,
                        child: Text('Tầng $level', style: const TextStyle(fontSize: 14)),
                      ),
                    )
                    .toList(),
                // Choosing a level resets what sits on it: the shelf and the slot depend on it.
                onChanged: (value) => setState(() {
                  _level = value;
                  _shelfId = null;
                  _slot = null;
                  _error = null;
                }),
              ),
              const SizedBox(height: 12),
              const _PickerLabel('Kệ'),
              DropdownButtonFormField<String>(
                initialValue: _shelfId,
                isExpanded: true,
                decoration: const InputDecoration(),
                items: _shelvesOnLevel
                    .map(
                      (shelf) => DropdownMenuItem(
                        value: shelf.id,
                        child: Text(
                          'Kệ ${shelf.code}${shelf.name != null && shelf.name!.isNotEmpty ? ' - ${shelf.name}' : ''}'
                          ' · ${shelf.cells.where((cell) => cell.isActive).length} ô',
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    )
                    .toList(),
                // Choosing a shelf resets the slot, because the slots belong to one shelf.
                onChanged: (value) => setState(() {
                  _shelfId = value;
                  _slot = null;
                  _error = null;
                }),
              ),
              if (_level != null && _shelfId != null) ...[
                const SizedBox(height: 12),
                const _PickerLabel('Ô'),
                DropdownButtonFormField<int>(
                  initialValue: _slot,
                  isExpanded: true,
                  decoration: const InputDecoration(),
                  items: _slotsOnShelf
                      .map(
                        (cell) => DropdownMenuItem(
                          value: cell.slot,
                          child: Text(
                            'Ô ${cell.slot}${cell.itemCount > 0 ? ' (${cell.itemCount} lô)' : ''}',
                            style: const TextStyle(fontSize: 14),
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setState(() {
                    _slot = value;
                    _error = null;
                  }),
                ),
              ],
              if (_selectedShelf != null && _level != null && _slot != null) ...[
                const SizedBox(height: 12),
                Text(
                  'Ô kệ: Kệ ${_selectedShelf!.code} - Tầng $_level - Ô $_slot',
                  style: const TextStyle(fontSize: 12, color: AppTheme.muted),
                ),
              ],
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                const Spacer(),
                OutlinedButton(
                  onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                  child: const Text('Hủy'),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _isSaving || _isLoading ? null : _save,
                  child: _isSaving
                      ? const SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Gán ô kệ'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The label of one picker, in the same style the audit scope form uses.
class _PickerLabel extends StatelessWidget {
  const _PickerLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppTheme.primary,
        ),
      ),
    );
  }
}
