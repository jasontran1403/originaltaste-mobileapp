// lib/features/order_scan/services/order_form_ocr_service.dart
//
// Phase #17 — OCR trên thiết bị (ML Kit) ĐÃ GỠ để giảm dung lượng app.
// OCR sẽ được xử lý qua SERVER (gửi ảnh/PDF lên API, nhận text + boxes).
// Hiện tạm chưa triển khai — recognize() báo lỗi rõ ràng cho tới khi có API.
//
// Khi làm backend OCR:
//   1. Gửi `file` (ảnh hoặc PDF) lên endpoint OCR (vd POST /api/ocr/order-form,
//      multipart file) → nhận JSON { rawText, lines: [{text, left, top, right,
//      bottom}] }.
//   2. Map JSON sang OcrText/OcrLine (giữ nguyên 2 class dưới đây).
//   3. Gọi OrderFormParser.parse(ocrText) để ra ParsedOrderForm (như cũ).

import 'dart:io';
import 'dart:ui' show Rect;

import '../models/parsed_order_form.dart';

/// Kết quả OCR: tất cả text lines đã kèm bounding box (toạ độ pixel).
/// Giữ lại để OrderFormParser và lớp map-từ-server dùng chung.
class OcrText {
  final String rawText;
  final List<OcrLine> lines;
  const OcrText({required this.rawText, required this.lines});
}

class OcrLine {
  final String text;
  final Rect box;
  OcrLine({required this.text, required this.box});

  double get left => box.left;
  double get top => box.top;
  double get right => box.right;
  double get bottom => box.bottom;
  double get cx => box.center.dx;
  double get cy => box.center.dy;
  double get w => box.width;
  double get h => box.height;
}

class OrderFormOcrService {
  OrderFormOcrService._();
  static final instance = OrderFormOcrService._();

  Future<void> dispose() async {}

  /// TODO(OCR-server): thay phần throw bằng gọi API OCR backend rồi
  /// `return OrderFormParser.parse(ocrTextTừServer);`.
  Future<ParsedOrderForm> recognize(File file) async {
    throw UnimplementedError(
      'Tính năng quét phiếu (OCR) đang được chuyển sang xử lý trên máy chủ '
          'và tạm thời chưa khả dụng. Vui lòng nhập đơn thủ công, OCR sẽ bật lại '
          'khi dịch vụ sẵn sàng.',
    );
  }
}
