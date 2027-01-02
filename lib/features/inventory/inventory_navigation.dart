import 'package:material_ui/material_ui.dart';
import 'package:abc_app/features/auth/services/auth_service.dart';
import 'package:abc_app/features/audits/screens/audit_detail_screen.dart';
import 'package:abc_app/features/scrap/screens/scrap_detail_screen.dart';

/// What a notification wants opened inside the F07/F08 screens.
///
/// Mirrors the web router ([demo/abc-frontend/src/app/router.tsx]): a notification carries an
/// href such as `/inventory/audit/:id`, `/inventory/audit/:id/items/:itemId`,
/// `/inventory/lots?focus=:id` or `/inventory/scrap/:id`, and the bell navigates to it.
class InventoryTarget {
  const InventoryTarget._({
    this.auditId,
    this.itemId,
    this.scrapId,
    this.lotsFocusId,
    required this.tab,
  });

  const InventoryTarget.audit(String id, {String? itemId})
      : this._(auditId: id, itemId: itemId, tab: 2);
  const InventoryTarget.lots(String? focusId) : this._(lotsFocusId: focusId, tab: 3);
  const InventoryTarget.scrap(String id) : this._(scrapId: id, tab: 3);

  final String? auditId;
  final String? itemId;
  final String? scrapId;
  final String? lotsFocusId;
  /// The bottom tab that hosts the target in improved_UI_flutter: 3 = Lô & Hủy hàng.
  /// Audits (2) are opened as a pushed screen, because tab 2 here is Hóa đơn.
  final int tab;

  /// The screen for an href, or null when the href is not an inventory link the app opens.
  ///
  /// The permission gates are the ones the target screen itself checks, so a member who may not
  /// see the screen keeps the plain notification dialog instead.
  static InventoryTarget? fromHref(String href) {
    if (AuthService.hasPermission(AppPermissions.auditCount) ||
        AuthService.hasPermission(AppPermissions.auditCreate) ||
        AuthService.hasPermission(AppPermissions.auditApproveItem)) {
      final item = RegExp(r'^/inventory/audit/([a-zA-Z0-9-]+)/items/([a-zA-Z0-9-]+)$')
          .firstMatch(href);
      if (item != null) {
        return InventoryTarget.audit(item.group(1)!, itemId: item.group(2)!);
      }
      final audit = RegExp(r'^/inventory/audit/([a-zA-Z0-9-]+)$').firstMatch(href);
      if (audit != null) return InventoryTarget.audit(audit.group(1)!);
    }
    final scrap = RegExp(r'^/inventory/scrap/([a-zA-Z0-9-]+)$').firstMatch(href);
    if (scrap != null && AuthService.hasPermission(AppPermissions.lotRead)) {
      return InventoryTarget.scrap(scrap.group(1)!);
    }
    if (AuthService.hasPermission(AppPermissions.lotRead)) {
      final lots = RegExp(r'^/inventory/lots(?:\?.*)?$').firstMatch(href);
      if (lots != null) {
        final focus = Uri.tryParse(href)?.queryParameters['focus'];
        return InventoryTarget.lots(
          focus != null && RegExp(r'^[a-zA-Z0-9-]+$').hasMatch(focus) ? focus : null,
        );
      }
    }
    return null;
  }

  /// Opens the target on top of the current screen.
  Future<void> open(BuildContext context) async {
    final screen = auditId != null
        ? AuditDetailScreen(auditId: auditId!, initialItemId: itemId)
        : scrapId != null
            ? ScrapDetailScreen(scrapOrderId: scrapId!)
            : null;
    if (screen == null) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }
}
