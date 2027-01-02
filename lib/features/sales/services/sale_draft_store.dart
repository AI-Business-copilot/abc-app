import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/config/server_address_store.dart';
import '../../auth/services/auth_service.dart';
import '../../commerce/models/commerce_models.dart';

/// Chỉ lưu giỏ nháp, không tự gửi đơn hay thanh toán khi có mạng trở lại.
class SaleDraftStore {
  SaleDraftStore._(this._preferences, this._key);
  final SharedPreferences _preferences;
  final String _key;
  Future<void> _pending = Future<void>.value();

  static Future<SaleDraftStore> open() async {
    final preferences = await SharedPreferences.getInstance();
    final business = await AuthService.getActiveBusinessId();
    final user = AuthService.userId;
    final server = await ServerAddressStore.effective();
    if (business == null || business.isEmpty || user == null || user.isEmpty) {
      throw const FormatException('Chưa xác định tài khoản và cửa hàng để lưu nháp.');
    }
    final scope = [server, business, user].map(Uri.encodeComponent).join(':');
    return SaleDraftStore._(preferences, 'sales_cart_v1:$scope');
  }

  Json? load() {
    final raw = _preferences.getString(_key);
    if (raw == null) return null;
    final draft = object(jsonDecode(raw));
    if (draft['version'] != 1 || draft['lines'] is! List) {
      throw const FormatException('Nháp trên máy không hợp lệ. Xóa nháp để bắt đầu lại.');
    }
    return draft;
  }

  Future<void> save(Json? draft) {
    // Chụp dữ liệu ngay và ghi nối tiếp để bản cũ không ghi đè bản mới.
    final encoded = draft == null ? null : jsonEncode(draft);
    final next = _pending.then((_) async {
      final saved = encoded == null ? await _preferences.remove(_key) : await _preferences.setString(_key, encoded);
      if (!saved) throw const FormatException('Không thể lưu giỏ nháp trên điện thoại.');
    });
    _pending = next.then<void>((_) {}, onError: (Object error, StackTrace stack) {});
    return next;
  }
}
