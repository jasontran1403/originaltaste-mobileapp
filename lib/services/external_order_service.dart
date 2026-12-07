// lib/services/external_order_service.dart
//
// REST cho đơn sàn (Grab/Shopee). WebSocket xử lý realtime nằm ở
// external_order_ws_service.dart; service này lo load ban đầu + fallback.

import '../core/constants/api_constants.dart';
import '../data/network/api_result.dart';
import '../data/network/dio_client.dart';
import '../data/models/pos/external_order_model.dart';

class ExternalOrderService {
  ExternalOrderService._();
  static final ExternalOrderService instance = ExternalOrderService._();

  final _dio = DioClient.instance;

  static const String _base = '${ApiConstants.posBase}/external-orders';

  /// Số đơn chờ xử lý từng sàn: { "GRAB_FOOD": 2, "SHOPEE_FOOD": 0 }.
  Future<ApiResult<Map<String, int>>> getCounts() {
    return _dio.get<Map<String, int>>(
      '$_base/counts',
      fromData: (d) {
        final m = <String, int>{};
        (d as Map).forEach((k, v) => m[k as String] = (v as num).toInt());
        return m;
      },
    );
  }

  /// Danh sách đơn chờ xử lý của 1 sàn.
  Future<ApiResult<List<ExternalOrderModel>>> getPending(
      ExternalPlatform platform) {
    return _dio.get<List<ExternalOrderModel>>(
      _base,
      queryParams: {'platform': platform.apiValue},
      fromData: (d) => (d as List)
          .map((e) => ExternalOrderModel.fromJson(
              (e as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  /// Chi tiết đơn (JSON gốc của sàn) → parse sang ExternalOrderDetail.
  Future<ApiResult<ExternalOrderDetail>> getDetail(int id) {
    return _dio.get<ExternalOrderDetail>(
      '$_base/$id/detail',
      fromData: (d) =>
          ExternalOrderDetail.fromGrabJson((d as Map).cast<String, dynamic>()),
    );
  }

  /// Đánh dấu đã xử lý (fallback REST — bình thường dùng WS).
  Future<ApiResult<ExternalOrderModel>> handle(int id) {
    return _dio.post<ExternalOrderModel>(
      '$_base/$id/handle',
      fromData: (d) =>
          ExternalOrderModel.fromJson((d as Map).cast<String, dynamic>()),
    );
  }

  /// Cập nhật cookie (và tùy chọn account/password/loginUrl) cho 1 sàn.
  Future<ApiResult<Map<String, dynamic>>> updateCredential(
    ExternalPlatform platform, {
    String? cookie,
    String? username,
    String? password,
    String? loginUrl,
  }) {
    return _dio.put<Map<String, dynamic>>(
      '$_base/credential/${platform.apiValue}',
      body: {
        if (cookie != null) 'cookie': cookie,
        if (username != null) 'username': username,
        if (password != null) 'password': password,
        if (loginUrl != null) 'loginUrl': loginUrl,
      },
      fromData: (d) => (d as Map).cast<String, dynamic>(),
    );
  }
}
