import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Một bảng cần theo dõi. [filterColumn] + [filterValue] là điều kiện lọc của
/// Postgres Changes, ví dụ `audit_id` / `<id của đợt kiểm kê>`.
class RealtimeSubscription {
  const RealtimeSubscription({
    required this.table,
    this.filterColumn,
    this.filterValue,
  });

  final String table;
  final String? filterColumn;
  final String? filterValue;
}

/// Một lần theo dõi đang mở. Màn hình gọi [dispose] trong `dispose()` của State.
class RealtimeHandle {
  RealtimeHandle._(this._channel);

  final RealtimeChannel _channel;
  Timer? _timer;

  /// Đóng channel và dừng hẹn giờ còn treo.
  Future<void> dispose() async {
    _timer?.cancel();
    _timer = null;
    await Supabase.instance.client.removeChannel(_channel);
  }
}

/// Khoảng lặng gom nhiều sự kiện thành một lần gọi.
///
/// Gán hàng loạt ghi hàng trăm dòng kiểm kê trong một lần, mà mỗi dòng là một sự kiện
/// riêng. Gọi lại API sau mỗi sự kiện sẽ dồn hàng trăm request; gom lại rồi gọi một lần
/// thì không.
const Duration _debounce = Duration(milliseconds: 400);

/// Lớp bọc mỏng quanh Realtime của Supabase.
///
/// Sự kiện không mang dữ liệu để ghi vào state: API backend trả sẵn dữ liệu đã format
/// (tên sản phẩm, người được giao, số liệu đếm), nên sự kiện chỉ là tín hiệu "có thay
/// đổi, hãy tải lại".
class RealtimeService {
  RealtimeService._();

  static final RealtimeService instance = RealtimeService._();

  /// Mở một channel theo dõi [subscriptions] và gọi [onChange] khi có thay đổi.
  RealtimeHandle subscribe({
    required List<RealtimeSubscription> subscriptions,
    required void Function() onChange,
  }) {
    final channel = Supabase.instance.client.channel(
      'realtime:${DateTime.now().microsecondsSinceEpoch}',
    );
    final handle = RealtimeHandle._(channel);

    for (final subscription in subscriptions) {
      final filterColumn = subscription.filterColumn;
      final filterValue = subscription.filterValue;
      final hasFilter = filterColumn != null && filterValue != null;

      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: subscription.table,
        filter: hasFilter
            ? PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: filterColumn,
                value: filterValue,
              )
            : null,
        callback: (_) {
          handle._timer?.cancel();
          handle._timer = Timer(_debounce, onChange);
        },
      );
    }

    channel.subscribe();
    return handle;
  }
}
