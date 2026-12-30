import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:abc_app/core/config/app_config.dart';
import 'package:abc_app/core/config/server_address_store.dart';
import 'package:abc_app/core/network/api_error.dart';

void main() {
  group('Danh sách địa chỉ backend dự phòng', () {
    test('Android: địa chỉ đã lưu đứng đầu, có máy ảo và LAN, không trùng', () {
      final list = ServerAddressStore.buildCandidates(
        saved: 'http://192.168.88.168:5000/api/',
        isAndroid: true,
      );

      expect(list.first, 'http://192.168.88.168:5000/api');
      expect(list, contains(AppConfig.apiBaseUrlEmulator));
      expect(list, contains(AppConfig.apiBaseUrlLan));
      expect(list.toSet().length, list.length);
    });

    test('Không phải Android: bỏ địa chỉ máy ảo, ưu tiên localhost', () {
      final list = ServerAddressStore.buildCandidates(isAndroid: false);

      expect(list, isNot(contains(AppConfig.apiBaseUrlEmulator)));
      expect(list.last, AppConfig.apiBaseUrlLocal);
    });
  });

  group('apiErrorMessage', () {
    DioException loi(DioExceptionType type) => DioException(
          requestOptions: RequestOptions(path: '/auth/me'),
          type: type,
        );

    test('Timeout trả câu hướng dẫn thay vì chuỗi lỗi thô', () {
      final message = apiErrorMessage(loi(DioExceptionType.connectionTimeout));

      expect(message, contains('quá thời gian chờ'));
      expect(message, contains('Cài đặt'));
      expect(message, isNot(contains('DioException')));
    });

    test('Mất kết nối báo kiểm tra Wi-Fi', () {
      expect(
        apiErrorMessage(loi(DioExceptionType.connectionError)),
        contains('Không kết nối được máy chủ'),
      );
    });
  });
}
