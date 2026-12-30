// lib/features/order_scan/screens/order_scan_camera_screen.dart
//
// Camera chụp PHIẾU ĐẶT HÀNG.
//
// Phase #17 — ĐÃ GỠ phân tích text on-device (ML Kit) để giảm dung lượng app.
// Giờ màn hình chỉ chụp ảnh và trả File về; việc OCR sẽ do SERVER xử lý sau
// (gửi ảnh lên API). Vì vậy KHÔNG còn cơ chế "chỉ cho chụp khi nhận đủ text" —
// nút Chụp luôn bật, user tự canh phiếu vào khung guideline rồi chụp.
//
// UX giữ nguyên: dọc (portrait), preview aspect-fit (letterbox), khung guideline.

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Trả về [File] ảnh đã chụp, hoặc `null` nếu user thoát.
class OrderScanCameraScreen extends StatefulWidget {
  const OrderScanCameraScreen({super.key});

  @override
  State<OrderScanCameraScreen> createState() => _OrderScanCameraScreenState();
}

class _OrderScanCameraScreenState extends State<OrderScanCameraScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  late final Future<void> _initFuture;

  bool _busy = false;

  static const double _boxWidthFrac = 0.82;
  static const double _boxHeightFrac = 0.68;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _initFuture = _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ]);
    super.dispose();
  }

  Future<void> _initCamera() async {
    final cams = await availableCameras();
    if (cams.isEmpty) throw Exception('Không tìm thấy camera trên thiết bị');
    final back = cams.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cams.first,
    );
    final ctrl = CameraController(
      back,
      ResolutionPreset.high,
      enableAudio: false,
    );
    await ctrl.initialize();
    if (!mounted) {
      await ctrl.dispose();
      return;
    }
    _controller = ctrl;
    setState(() {});
  }

  Future<void> _capture() async {
    if (_busy) return;
    final ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;

    setState(() => _busy = true);
    try {
      final xfile = await ctrl.takePicture();
      if (!mounted) return;
      Navigator.of(context).pop(File(xfile.path));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Không chụp được: $e')));
      setState(() => _busy = false);
    }
  }

  // ═══════════════════════════════════════════════════════════
  //  BUILD
  // ═══════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snap) {
        if (snap.hasError) {
          return Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(backgroundColor: Colors.black),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Lỗi camera: ${snap.error}',
                    style: const TextStyle(color: Colors.white)),
              ),
            ),
          );
        }
        if (_controller == null || !_controller!.value.isInitialized) {
          return const Scaffold(
              backgroundColor: Colors.black,
              body: Center(
                  child: CircularProgressIndicator(color: Colors.white)));
        }

        return Scaffold(
          backgroundColor: Colors.black,
          body: Stack(children: [
            // Camera preview + guideline (aspect-fit, letterbox)
            Positioned.fill(child: _cameraStack()),

            // Top bar
            Positioned(
              top: 0, left: 0, right: 0,
              child: SafeArea(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  IconButton(
                    icon: const Icon(Icons.close, color: Colors.white, size: 28),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                  const Expanded(child: Text(
                    'Đưa phiếu đặt hàng vào khung',
                    style: TextStyle(color: Colors.white, fontSize: 15,
                        fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                  )),
                  const SizedBox(width: 48),
                ]),
              )),
            ),

            // Status text
            Positioned(
              bottom: 150, left: 0, right: 0,
              child: Center(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.55),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Text(
                  'Canh phiếu vào khung rồi bấm chụp',
                  style: TextStyle(color: Colors.white, fontSize: 13,
                      fontWeight: FontWeight.w600),
                ),
              )),
            ),

            // Capture button — luôn bật (OCR xử lý ở server sau)
            Positioned(
              bottom: 40, left: 0, right: 0,
              child: SafeArea(child: Center(
                child: _CaptureButton(
                  enabled: !_busy,
                  busy: _busy,
                  onPressed: _capture,
                ),
              )),
            ),
          ]),
        );
      },
    );
  }

  /// Camera preview + guideline overlay (aspect-fit, letterbox).
  Widget _cameraStack() {
    final ctrl = _controller!;
    final portraitAspect = 1 / ctrl.value.aspectRatio;

    return LayoutBuilder(builder: (ctx, constraints) {
      final container = constraints.biggest;
      final previewSize = _fitInside(portraitAspect, container);

      final previewOffset = Offset(
        (container.width - previewSize.width) / 2,
        (container.height - previewSize.height) / 2,
      );
      final previewRect = previewOffset & previewSize;

      return Stack(children: [
        Positioned.fromRect(
          rect: previewRect,
          child: CameraPreview(ctrl),
        ),
        Positioned.fromRect(
          rect: previewRect,
          child: IgnorePointer(child: CustomPaint(
            painter: _GuidelinePainter(
              widthFrac: _boxWidthFrac,
              heightFrac: _boxHeightFrac,
            ),
          )),
        ),
      ]);
    });
  }

  /// Fit portrait-aspect vào container (aspect-fit).
  Size _fitInside(double aspect, Size container) {
    final containerAspect = container.width / container.height;
    if (aspect > containerAspect) {
      return Size(container.width, container.width / aspect);
    } else {
      return Size(container.height * aspect, container.height);
    }
  }
}

// ═══════════════════════════════════════════════════════════
//  Guideline painter
// ═══════════════════════════════════════════════════════════

class _GuidelinePainter extends CustomPainter {
  final double widthFrac;
  final double heightFrac;
  _GuidelinePainter({required this.widthFrac, required this.heightFrac});

  @override
  void paint(Canvas canvas, Size size) {
    final boxW = size.width * widthFrac;
    final boxH = size.height * heightFrac;
    final left = (size.width - boxW) / 2;
    final top = (size.height - boxH) / 2;
    final rect = Rect.fromLTWH(left, top, boxW, boxH);
    final rr = RRect.fromRectAndRadius(rect, const Radius.circular(16));

    final overlay = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addRRect(rr)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(overlay, Paint()..color = Colors.black.withOpacity(0.55));

    const borderColor = Colors.white;
    canvas.drawRRect(rr, Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5);

    final cornerPaint = Paint()
      ..color = borderColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    const cLen = 26.0;
    canvas.drawLine(Offset(left, top + cLen), Offset(left, top), cornerPaint);
    canvas.drawLine(Offset(left, top), Offset(left + cLen, top), cornerPaint);
    canvas.drawLine(Offset(left + boxW - cLen, top), Offset(left + boxW, top), cornerPaint);
    canvas.drawLine(Offset(left + boxW, top), Offset(left + boxW, top + cLen), cornerPaint);
    canvas.drawLine(Offset(left, top + boxH - cLen), Offset(left, top + boxH), cornerPaint);
    canvas.drawLine(Offset(left, top + boxH), Offset(left + cLen, top + boxH), cornerPaint);
    canvas.drawLine(Offset(left + boxW - cLen, top + boxH), Offset(left + boxW, top + boxH), cornerPaint);
    canvas.drawLine(Offset(left + boxW, top + boxH), Offset(left + boxW, top + boxH - cLen), cornerPaint);
  }

  @override
  bool shouldRepaint(covariant _GuidelinePainter old) =>
      old.widthFrac != widthFrac || old.heightFrac != heightFrac;
}

// ═══════════════════════════════════════════════════════════
//  Nút chụp
// ═══════════════════════════════════════════════════════════

class _CaptureButton extends StatelessWidget {
  final bool enabled;
  final bool busy;
  final VoidCallback onPressed;
  const _CaptureButton({required this.enabled, required this.busy, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onPressed : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        width: 76, height: 76,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: enabled ? const Color(0xFF22C55E) : Colors.white54,
            width: 4,
          ),
        ),
        child: Center(child: Container(
          width: 58, height: 58,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: busy
                ? Colors.grey
                : (enabled ? const Color(0xFF22C55E) : Colors.white24),
          ),
          child: busy
              ? const Padding(
            padding: EdgeInsets.all(14),
            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3),
          )
              : null,
        )),
      ),
    );
  }
}
