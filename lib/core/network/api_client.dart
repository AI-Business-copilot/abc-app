import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/server_address_store.dart';

/// Đánh dấu request đã được ghim vào một địa chỉ cụ thể (đang thử lại).
const String _kLockedBaseUrl = 'abc_locked_base_url';

/// Đánh dấu request là lượt thử lại, không được thử địa chỉ khác nữa.
const String _kSkipFallback = 'abc_skip_fallback';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;

  late final Dio dio;

  /// Địa chỉ đã kết nối được trong phiên chạy này.
  ///
  /// Nhớ lại để các request sau không phải chờ timeout ở địa chỉ sai trước nữa.
  String? _resolvedBaseUrl;

  /// Giá trị người dùng đang lưu, dùng để phát hiện thay đổi trong Cài đặt.
  String? _lastEffectiveBaseUrl;

  ApiClient._internal() {
    // Địa chỉ backend mặc định lúc khởi tạo.
    // Mặc định theo nền tảng, nhưng có thể bị ghi đè lúc chạy bởi giá trị
    // người dùng lưu trong màn hình Cài đặt (xem ServerAddressStore).
    final String baseUrl = ServerAddressStore.defaultBaseUrl;

    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        // Chỉ chờ bắt tay TCP tối đa 5 giây: backend tự thử Supabase tối đa
        // 1,5 giây x 2 địa chỉ (3 giây), nên 5 giây vẫn lớn hơn ngân sách server.
        connectTimeout: const Duration(seconds: 5),
        // Chờ phản hồi phải lớn hơn hẳn ngân sách server để không cắt ngang
        // và nuốt mất thông báo lỗi thật.
        receiveTimeout: const Duration(seconds: 25),
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Địa chỉ backend được xác định lại mỗi request để người dùng đổi
          // trong màn hình Cài đặt là có hiệu lực ngay, không cần build lại app.
          // Request đang thử lại thì giữ nguyên địa chỉ đã ghim.
          if (options.extra[_kLockedBaseUrl] != true) {
            final effective = await ServerAddressStore.effective();

            // Người dùng vừa đổi địa chỉ trong Cài đặt: bỏ địa chỉ đã nhớ.
            if (effective != _lastEffectiveBaseUrl) {
              _lastEffectiveBaseUrl = effective;
              _resolvedBaseUrl = null;
            }

            options.baseUrl = _resolvedBaseUrl ?? effective;
          }

          // Gắn Supabase Access Token nếu user đã login
          final session = Supabase.instance.client.auth.currentSession;
          if (session?.accessToken != null) {
            options.headers['Authorization'] = 'Bearer ${session!.accessToken}';
          }

          // Gắn businessId đang active nếu có
          final prefs = await SharedPreferences.getInstance();
          final businessId = prefs.getString('active_business_id');
          if (businessId != null && businessId.isNotEmpty) {
            options.headers['x-business-id'] = businessId;
          }

          return handler.next(options);
        },
        onError: (DioException error, handler) async {
          // Chỉ thử địa chỉ khác khi lỗi xảy ra trước lúc gửi dữ liệu
          // (connectionTimeout / connectionError) và chỉ với request đọc,
          // để không tạo bản ghi trùng khi POST/PUT bị đứt giữa đường.
          final canRetry = error.requestOptions.extra[_kSkipFallback] != true &&
              _isReadMethod(error.requestOptions.method) &&
              (error.type == DioExceptionType.connectionTimeout ||
                  error.type == DioExceptionType.connectionError);

          if (!canRetry) return handler.next(error);

          final tried = <String>{error.requestOptions.baseUrl};
          for (final candidate in await ServerAddressStore.candidates()) {
            if (tried.contains(candidate)) continue;
            tried.add(candidate);

            try {
              final response = await dio.fetch(
                error.requestOptions.copyWith(
                  baseUrl: candidate,
                  extra: {
                    ...error.requestOptions.extra,
                    _kLockedBaseUrl: true,
                    _kSkipFallback: true,
                  },
                ),
              );
              // Nhớ địa chỉ vừa thành công cho các request sau.
              _resolvedBaseUrl = candidate;
              return handler.resolve(response);
            } catch (_) {
              // Địa chỉ này cũng không dùng được, thử địa chỉ tiếp theo.
            }
          }

          // Không địa chỉ nào dùng được: trả lỗi gốc để tầng UI hiển thị.
          return handler.next(error);
        },
      ),
    );
  }

  /// Chỉ thử lại địa chỉ khác với request đọc dữ liệu.
  ///
  /// Request ghi (POST/PUT/PATCH/DELETE) không thử lại để tránh tạo trùng
  /// bản ghi khi kết nối đứt sau lúc server đã nhận dữ liệu.
  static bool _isReadMethod(String method) {
    final upper = method.toUpperCase();
    return upper == 'GET' || upper == 'HEAD';
  }
}
