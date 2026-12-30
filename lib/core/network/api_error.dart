import 'package:dio/dio.dart';

/// Chuyển lỗi API thành câu thông báo hiển thị cho người dùng.
String apiErrorMessage(Object error) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      return data['message'].toString();
    }
    if (data is Map && data['error'] is String) {
      return data['error'] as String;
    }
    if (error.response != null) {
      return 'Lỗi ${error.response!.statusCode} từ máy chủ.';
    }
    // Không có phản hồi: phân biệt rõ lỗi mạng với lỗi thời gian chờ
    // để người dùng biết cần kiểm tra gì.
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return 'Máy chủ không phản hồi (quá thời gian chờ). '
            'Kiểm tra Wi-Fi và địa chỉ máy chủ trong Cài đặt.';
      case DioExceptionType.connectionError:
        return 'Không kết nối được máy chủ. '
            'Kiểm tra Wi-Fi và địa chỉ máy chủ trong Cài đặt.';
      case DioExceptionType.badCertificate:
        return 'Chứng chỉ máy chủ không hợp lệ.';
      case DioExceptionType.cancel:
        return 'Yêu cầu đã bị hủy.';
      case DioExceptionType.unknown:
        return 'Không kết nối được máy chủ. Kiểm tra mạng và thử lại.';
      case DioExceptionType.badResponse:
        return 'Máy chủ trả về lỗi ${error.response?.statusCode}.';
    }
  }
  return error.toString();
}

/// The HTTP status of an API error, or null when it is not an API error.
int? apiErrorStatus(Object error) {
  if (error is DioException) return error.response?.statusCode;
  return null;
}
