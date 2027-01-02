import 'dart:async';
import 'package:material_ui/material_ui.dart';
import 'package:abc_app/core/realtime/realtime_service.dart';
import 'package:abc_app/core/theme/app_theme.dart';
import '../auth/services/auth_service.dart';
import '../commerce/models/commerce_models.dart';
import '../commerce/services/commerce_service.dart';
import '../commerce/support/commerce_formatters.dart';
import '../commerce/widgets/commerce_display.dart';
import '../payments/bank_settings_screen.dart';
import '../sales/screens/sale_detail_screen.dart';
import '../sales/services/sales_service.dart';
import '../inventory/inventory_navigation.dart';

class NotificationButton extends StatefulWidget {
  const NotificationButton({super.key, this.onOpen});

  /// Called with an inventory target after the inbox is closed, so the host can switch to the
  /// right tab and open the screen. Without it the inventory link stays a dialog.
  final void Function(InventoryTarget target)? onOpen;

  @override
  State<NotificationButton> createState() => _NotificationButtonState();
}

class _NotificationButtonState extends State<NotificationButton>
    with WidgetsBindingObserver {
  final api = CommerceService();
  Timer? timer;
  RealtimeHandle? _realtime;
  int unread = 0;
  String? error;
  bool loading = false, foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (foreground && !loading) refresh();
    });
    _watchRealtime();
  }

  /// Mirror the web bell's Supabase Postgres Changes invalidation so newly assigned rows and
  /// expiring lots update the badge without waiting for the 30s poll.
  Future<void> _watchRealtime() async {
    final businessId = await AuthService.getActiveBusinessId();
    if (!mounted || businessId == null) return;
    final userId = AuthService.userId;
    final canApproveScrap = AuthService.hasPermission('inventory.scrap.approve');
    final subscriptions = <RealtimeSubscription>[
      const RealtimeSubscription(table: 'product_lot_items', filterColumn: 'business_id'),
      RealtimeSubscription(table: 'stock_audits', filterColumn: 'business_id', filterValue: businessId),
      if (canApproveScrap || AuthService.isOwner)
        RealtimeSubscription(table: 'scrap_orders', filterColumn: 'business_id', filterValue: businessId),
      if (userId != null) ...[
        RealtimeSubscription(table: 'stock_audit_items', filterColumn: 'assigned_to_user_id', filterValue: userId),
        RealtimeSubscription(table: 'stock_audit_items', filterColumn: 'second_counter_user_id', filterValue: userId),
        if (!canApproveScrap) ...[
          RealtimeSubscription(table: 'scrap_orders', filterColumn: 'created_by', filterValue: userId),
          RealtimeSubscription(table: 'scrap_orders', filterColumn: 'second_counter_user_id', filterValue: userId),
        ],
      ],
    ];
    _realtime = RealtimeService.instance.subscribe(
      subscriptions: subscriptions.map((s) => s.filterValue == null
          ? RealtimeSubscription(table: s.table, filterColumn: s.filterColumn, filterValue: businessId)
          : s).toList(),
      onChange: () {
        if (mounted && foreground && !loading) refresh();
      },
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground && !loading) refresh();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    try {
      final result = await api.read('/notifications', {'page': 1});
      if (mounted) {
        setState(() {
          unread = (result['unreadCount'] as num?)?.toInt() ?? 0;
          error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => error = errorLabel(e));
    } finally {
      loading = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    _realtime?.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: error != null ? 'Thông báo: chưa tải được' : 'Thông báo',
    icon: Badge(
      isLabelVisible: error != null || unread > 0,
      backgroundColor: error != null ? AppTheme.accent : null,
      label: Text(error != null ? '!' : unread > 99 ? '99+' : '$unread'),
      child: const Icon(Icons.notifications_outlined),
    ),
    onPressed: () async {
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => NotificationsScreen(api: api, onOpen: widget.onOpen),
        ),
      );
      if (mounted) refresh();
    },
  );
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.api, this.onOpen});

  final CommerceService? api;

  /// Handed an inventory target when a notice links to F07/F08. The host switches tab and opens
  /// the screen; the inbox pops itself first.
  final void Function(InventoryTarget target)? onOpen;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late final api = widget.api ?? CommerceService();
  final List<Json> items = [];
  int page = 0, total = 0, unread = 0;
  bool busy = false, saving = false;
  String? error;
  @override
  void initState() {
    super.initState();
    load(reset: true);
  }

  Future<void> load({bool reset = false}) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final next = reset ? 1 : page + 1;
      final result = await api.read('/notifications', {'page': next});
      if (!mounted) return;
      setState(() {
        if (reset) items.clear();
        final known = items.map((n) => n['id']).toSet();
        items.addAll(
          records(result['items']).where((n) => !known.contains(n['id'])),
        );
        page = next;
        total = (result['total'] as num?)?.toInt() ?? items.length;
        unread = (result['unreadCount'] as num?)?.toInt() ?? 0;
      });
    } catch (e) {
      if (mounted) setState(() => error = errorLabel(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Marks the given items read before navigating. On failure the item stays unread and the row
  /// does not navigate, so a read receipt is never silently lost.
  Future<void> markRead(List<Json> batch, [String? href]) async {
    if (busy || saving) return;
    final ids = batch
        .where((item) => item['readAt'] == null)
        .map((item) => textOf(item['id']))
        .where((id) => id.isNotEmpty)
        .toList();
    setState(() {
      saving = true;
      error = null;
    });
    try {
      for (var start = 0; start < ids.length; start += 100) {
        await api.write('/notifications/read', {
          'ids': ids.sublist(start, (start + 100).clamp(0, ids.length)),
        });
      }
      if (!mounted) return;
      final now = DateTime.now().toIso8601String();
      setState(() {
        for (final item in batch) {
          if (item['readAt'] == null) item['readAt'] = now;
        }
        unread = (unread - ids.length).clamp(0, 1 << 30);
      });
      if (href != null && href.isNotEmpty) {
        await navigate(href, textOf(batch.isNotEmpty ? batch.first['title'] : ''),
            textOf(batch.isNotEmpty ? batch.first['message'] : ''));
      }
    } catch (e) {
      if (mounted) setState(() => error = errorLabel(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> navigate(String href, String title, String message) async {
    // F07/F08 links: the host switches to the right tab and opens the screen, so the inbox
    // closes first and the user lands where the web bell would take them.
    final target = widget.onOpen == null ? null : InventoryTarget.fromHref(href);
    if (target != null) {
      Navigator.of(context).pop();
      widget.onOpen!(target);
      return;
    }
    if (href == '/app/business/payments' && AuthService.isOwner) {
      await Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => BankSettingsScreen(api: api)),
      );
    } else {
      final match = RegExp(r'^/sales/([a-zA-Z0-9-]+)$').firstMatch(href);
      if (match != null && AuthService.hasPermission('orders.read')) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => SaleDetailScreen(
              api: SalesService(dio: api.dio),
              id: match.group(1)!,
            ),
          ),
        );
      } else {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(child: Text(message)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Đóng'),
              ),
            ],
          ),
        );
      }
    }
  }

  Future<void> open(Json item) async {
    if (busy || saving) return;
    await markRead([item], textOf(item['href']));
  }

  /// Marks every unread notification of every page as read.
  ///
  /// The read endpoint takes at most 100 ids per call, so all pages are collected first and
  /// then sent in chunks.
  Future<void> markAllRead() async {
    if (busy || saving) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final ids = <String>[];
      var next = 1;
      var totalPages = 1;
      do {
        final result = await api.read('/notifications', {'page': next});
        final pageSize = (result['pageSize'] as num?)?.toInt() ?? 20;
        final pageTotal = (result['total'] as num?)?.toInt() ?? 0;
        totalPages = pageSize <= 0 ? 1 : ((pageTotal + pageSize - 1) ~/ pageSize).clamp(1, 100000);
        ids.addAll(
          records(result['items'])
              .where((n) => n['readAt'] == null)
              .map((n) => textOf(n['id']))
              .where((id) => id.isNotEmpty),
        );
        next++;
      } while (next <= totalPages);
      for (var start = 0; start < ids.length; start += 100) {
        await api.write('/notifications/read', {
          'ids': ids.sublist(start, (start + 100).clamp(0, ids.length)),
        });
      }
      if (!mounted) return;
      await load(reset: true);
    } catch (e) {
      if (mounted) setState(() => error = errorLabel(e));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Thông báo cửa hàng'),
      actions: [
        TextButton(
          onPressed: busy || saving || unread == 0 ? null : markAllRead,
          child: const Text('Đọc tất cả'),
        ),
        IconButton(
          onPressed: busy ? null : () => load(reset: true),
          tooltip: 'Tải lại',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: RefreshIndicator(
      onRefresh: () => load(reset: true),
      child: ListView(
        padding: const EdgeInsets.all(12),
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          ErrorNotice(error),
          if (busy) const LinearProgressIndicator(),
          if (!busy && error == null && items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('Chưa có thông báo.'),
            ),
          if (items.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Text('$unread chưa đọc', style: const TextStyle(fontSize: 12.5, color: AppTheme.muted)),
                  const Spacer(),
                  TextButton(
                    onPressed: busy || saving || !items.any((item) => item['readAt'] == null)
                        ? null
                        : () => markRead(items),
                    child: const Text('Đọc trang này'),
                  ),
                ],
              ),
            ),
          for (final item in items)
            Card(
              child: ListTile(
                leading: Icon(
                  item['type'] == 'BANK_SETUP_REQUIRED'
                      ? Icons.account_balance_outlined
                      : Icons.notifications_outlined,
                ),
                title: Text(
                  textOf(item['title']),
                  style: TextStyle(
                    fontWeight: item['readAt'] == null
                        ? FontWeight.w700
                        : FontWeight.normal,
                  ),
                ),
                subtitle: Text(
                  '${textOf(item['message'])}\n${textOf(item['occurredAt'])}',
                ),
                trailing: item['readAt'] == null
                    ? TextButton(
                        onPressed: busy || saving ? null : () => markRead([item]),
                        child: const Text('Đánh dấu đã đọc'),
                      )
                    : null,
                isThreeLine: true,
                onTap: busy || saving ? null : () => open(item),
              ),
            ),
          if (items.length < total)
            TextButton(
              onPressed: busy ? null : load,
              child: const Text('Xem thêm'),
            ),
        ],
      ),
    ),
  );
}
