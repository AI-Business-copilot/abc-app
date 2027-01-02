import 'package:abc_app/features/commerce/support/commerce_formatters.dart';
import 'package:material_ui/material_ui.dart';

/// Serializes user actions and keeps errors visible without discarding form input.
mixin CommerceActions<T extends StatefulWidget> on State<T> {
  bool busy = false;
  String? actionError;
  Future<bool> act(Future<void> Function() action) async {
    if (busy) return false;
    setState(() {
      busy = true;
      actionError = null;
    });
    try {
      await action();
      return true;
    } catch (error) {
      if (mounted) setState(() => actionError = errorLabel(error));
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}
