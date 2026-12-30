// lib/features/pos/screens/pos_screen.dart
import 'package:flutter/material.dart';
import 'package:originaltaste/features/pos/screens/pos_product_grid_screen.dart';
import 'package:originaltaste/features/pos/screens/pos_history_screen.dart';

/// /pos route — màn hình bán hàng chính
///
/// FIX 2026-12-29: Trước đây đây là StatelessWidget — khi xoay ngang/dọc,
/// `build()` chạy lại với 1 `PosProductGridScreen` MỚI (không có key), state
/// cũ (discount, app đang chọn, món đã giảm giá, flag offline) bị huỷ theo.
///
/// Dùng StatefulWidget + IndexedStack để KEEP alive cả 2 nhánh:
///   - PosProductGridScreen luôn tồn tại trong cây widget → state không mất
///     khi màn hình đi ngang về dọc rồi dọc về ngang.
///   - IndexedStack chỉ paint 1 nhánh tại 1 thời điểm, nên khi dọc user vẫn
///     thấy prompt xoay máy như cũ.
class PosScreen extends StatefulWidget {
  const PosScreen({super.key});

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  @override
  Widget build(BuildContext context) {
    final isPortrait = MediaQuery.of(context).orientation == Orientation.portrait;
    return IndexedStack(
      index: isPortrait ? 0 : 1,
      children: const [
        _RotatePrompt(),
        PosProductGridScreen(),
      ],
    );
  }
}

/// /pos-history route
class PosHistoryRouteScreen extends StatelessWidget {
  const PosHistoryRouteScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const PosHistoryScreen();
  }
}

class _RotatePrompt extends StatelessWidget {
  const _RotatePrompt();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      body: Center(
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(Icons.screen_rotation_alt, size: 80, color: cs.primary),
          const SizedBox(height: 24),
          Text('Vui lòng xoay ngang thiết bị',
              style: Theme.of(context)
                  .textTheme
                  .headlineMedium
                  ?.copyWith(fontWeight: FontWeight.bold),
              textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text('Ứng dụng POS được thiết kế tối ưu cho chế độ ngang',
              style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                color: cs.onSurface.withOpacity(0.55),
              ),
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}
