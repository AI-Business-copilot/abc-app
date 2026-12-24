import 'dart:async';
import 'package:flutter/material.dart';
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
  int unread = 0;
  bool loading = false, foreground = true;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    refresh();
    timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (foreground) refresh();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    foreground = state == AppLifecycleState.resumed;
    if (foreground) refresh();
  }

  Future<void> refresh() async {
    if (loading) return;
    loading = true;
    try {
      final result = await api.read('/notifications', {'page': 1});
      if (mounted) {
        setState(() => unread = (result['unreadCount'] as num?)?.toInt() ?? 0);
      }
    } catch (_) {
      // The inbox exposes errors and retry; background refresh must not interrupt checkout.
    } finally {
      loading = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Thông báo',
    icon: Badge(
      isLabelVisible: unread > 0,
      label: Text(unread > 99 ? '99+' : '$unread'),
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
  bool busy = false;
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

  Future<void> open(Json item) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (item['readAt'] == null) {
        await api.write('/notifications/read', {
          'ids': [item['id']],
        });
        if (!mounted) return;
        setState(() {
          item['readAt'] = DateTime.now().toIso8601String();
          if (unread > 0) unread--;
        });
      }
      if (!mounted) return;
      final href = textOf(item['href']);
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
              title: Text(textOf(item['title'])),
              content: SingleChildScrollView(
                child: Text(textOf(item['message'])),
              ),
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
    } catch (e) {
      if (mounted) setState(() => error = errorLabel(e));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  /// Marks every unread notification of every page as read.
  ///
  /// The read endpoint takes at most 100 ids per call, so all pages are collected first and
  /// then sent in chunks.
  Future<void> markAllRead() async {
    if (busy) return;
    setState(() {
      busy = true;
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
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Thông báo cửa hàng'),
      actions: [
        TextButton(
          onPressed: busy || unread == 0 ? null : markAllRead,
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
                    ? const Icon(Icons.circle, size: 8)
                    : null,
                onTap: busy ? null : () => open(item),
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
