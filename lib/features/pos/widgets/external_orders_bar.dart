// lib/features/pos/widgets/external_orders_bar.dart
//
// Thanh nút đơn sàn (Grab/Shopee) cho pos_screen:
//  - Chỉ hiện icon sàn nào ĐANG có đơn chờ xử lý, kèm badge số đơn.
//  - Bấm icon → bottom sheet danh sách đơn của sàn đó.
//  - Bấm 1 đơn → chi tiết đơn + nút "Xử lý" (gửi WS, ẩn khỏi màn hình).

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../data/models/pos/external_order_model.dart';
import '../../../services/external_order_service.dart';
import '../controller/external_order_controller.dart';

const _grabColor = Color(0xFF00B14F);
const _shopeeColor = Color(0xFFEE4D2D);
const _appBlue = Color(0xFF2563EB); // nút chung "App"

/// Kết quả đổ đơn Grab vào giỏ.
enum GrabImportResult { imported, comboManual, nothingMatched }

/// Callback đổ 1 đơn Grab vào giỏ (do pos_screen cung cấp).
typedef GrabImportCallback = Future<GrabImportResult> Function(
    ExternalOrderModel order, ExternalOrderDetail detail);

Color _platformColor(ExternalPlatform p) =>
    p == ExternalPlatform.shopeeFood ? _shopeeColor : _grabColor;

IconData _platformIcon(ExternalPlatform p) => Icons.delivery_dining_rounded;

/// Nút tròn floating CHUNG cho mọi sàn — đặt trong Positioned (góc trái dưới).
/// Badge = tổng số đơn chưa xử lý của tất cả sàn (cộng dồn).
/// Bấm → modal (animation) liệt kê các sàn đang có đơn + số lượng.
class ExternalOrdersBar extends ConsumerWidget {
  final GrabImportCallback? onImportGrab;
  const ExternalOrdersBar({super.key, this.onImportGrab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(externalOrderControllerProvider);
    final total = state.counts.values.fold<int>(0, (a, b) => a + b);

    if (total <= 0) return const SizedBox.shrink();

    return _AppFab(
      total: total,
      onTap: () => _showPlatformPicker(context, ref, onImportGrab),
    );
  }
}

/// Nút tròn xanh dương + label "App" + badge tổng đơn.
class _AppFab extends StatelessWidget {
  final int total;
  final VoidCallback onTap;
  const _AppFab({required this.total, required this.onTap});

  static const double _size = 58;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            Material(
              color: _appBlue,
              shape: const CircleBorder(),
              elevation: 6,
              shadowColor: Colors.black45,
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: const SizedBox(
                  width: _size,
                  height: _size,
                  child: Icon(Icons.delivery_dining_rounded,
                      color: Colors.white, size: 30),
                ),
              ),
            ),
            Positioned(
              right: -6,
              top: -6,
              child: Container(
                padding: const EdgeInsets.all(5),
                constraints: const BoxConstraints(minWidth: 22, minHeight: 22),
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                ),
                child: Text(
                  total > 99 ? '99+' : '$total',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      height: 1),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1)),
            ],
          ),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// Modal chọn sàn (animation) — nổi phía trên nút App
// ══════════════════════════════════════════════════════════════════

void _showPlatformPicker(
    BuildContext context, WidgetRef ref, GrabImportCallback? onImportGrab) {
  showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'platform-picker',
    barrierColor: Colors.black.withOpacity(0.15),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, __, ___) => const SizedBox.shrink(),
    transitionBuilder: (ctx, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutBack);
      return Stack(children: [
        Positioned(
          left: 20,
          bottom: 92, // ngay trên nút App
          child: FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: curved,
              alignment: Alignment.bottomLeft,
              child: _PlatformPickerCard(
                onPick: (p) {
                  Navigator.of(ctx).pop();
                  _showOrdersSheet(context, ref, p, onImportGrab);
                },
              ),
            ),
          ),
        ),
      ]);
    },
  );
}

/// Thẻ liệt kê các sàn đang có đơn (cập nhật realtime khi mở).
class _PlatformPickerCard extends ConsumerWidget {
  final void Function(ExternalPlatform) onPick;
  const _PlatformPickerCard({required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final state = ref.watch(externalOrderControllerProvider);

    final entries = state.counts.entries
        .where((e) => e.value > 0 && e.key != ExternalPlatform.unknown)
        .toList();

    return Material(
      color: cs.surface,
      elevation: 10,
      borderRadius: BorderRadius.circular(16),
      shadowColor: Colors.black45,
      child: Container(
        width: 264,
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              child: Text('Đơn cần xử lý',
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: cs.onSurface)),
            ),
            if (entries.isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: Text('Không có đơn',
                      style: TextStyle(color: cs.onSurface.withOpacity(0.5))),
                ),
              )
            else
              ...entries.map((e) => _pickerRow(context, e.key, e.value)),
          ],
        ),
      ),
    );
  }

  Widget _pickerRow(BuildContext context, ExternalPlatform p, int count) {
    final cs = Theme.of(context).colorScheme;
    final color = _platformColor(p);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onPick(p),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                  color: color.withOpacity(0.12), shape: BoxShape.circle),
              child: Icon(_platformIcon(p), color: color, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(p.label,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: cs.onSurface)),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                  color: color, borderRadius: BorderRadius.circular(20)),
              child: Text('$count',
                  style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 13)),
            ),
            const SizedBox(width: 4),
            Icon(Icons.chevron_right_rounded,
                color: cs.onSurface.withOpacity(0.4)),
          ]),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// Bottom sheet: danh sách đơn của 1 sàn
// ══════════════════════════════════════════════════════════════════

void _showOrdersSheet(BuildContext context, WidgetRef ref, ExternalPlatform p,
    GrabImportCallback? onImportGrab) {
  // Nạp danh sách mới nhất khi mở.
  ref.read(externalOrderControllerProvider.notifier).loadOrders(p);
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _OrdersSheet(platform: p, onImportGrab: onImportGrab),
  );
}

class _OrdersSheet extends ConsumerWidget {
  final ExternalPlatform platform;
  final GrabImportCallback? onImportGrab;
  const _OrdersSheet({required this.platform, this.onImportGrab});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final color = _platformColor(platform);
    final state = ref.watch(externalOrderControllerProvider);
    final orders = [...(state.orders[platform] ?? const [])]
      ..sort((a, b) => (b.externalCreatedAt ?? 0).compareTo(a.externalCreatedAt ?? 0));

    return DraggableScrollableSheet(
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: cs.onSurface.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(children: [
                Icon(_platformIcon(platform), color: color),
                const SizedBox(width: 10),
                Text('Đơn ${platform.label} chờ xử lý',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800)),
                const Spacer(),
                Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                      color: color.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20)),
                  child: Text('${orders.length}',
                      style: TextStyle(
                          color: color, fontWeight: FontWeight.bold)),
                ),
              ]),
            ),
            const Divider(height: 1),
            Expanded(
              child: orders.isEmpty
                  ? Center(
                  child: Text('Không có đơn chờ xử lý',
                      style: TextStyle(
                          color: cs.onSurface.withOpacity(0.5))))
                  : ListView.separated(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(12),
                itemCount: orders.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) => _OrderTile(
                  order: orders[i],
                  color: color,
                  onTap: () =>
                      _showOrderDetail(context, ref, orders[i], onImportGrab),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  final ExternalOrderModel order;
  final Color color;
  final VoidCallback onTap;
  const _OrderTile(
      {required this.order, required this.color, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: cs.surfaceContainerHighest.withOpacity(0.4),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.12), shape: BoxShape.circle),
              child: Icon(_platformIcon(order.platform), color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Text(order.displayId.isEmpty ? order.externalId : order.displayId,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                    const SizedBox(width: 8),
                    if (order.deliveryStatus != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(6)),
                        child: Text(order.deliveryStatus!,
                            style: TextStyle(
                                fontSize: 10, color: cs.primary)),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    [
                      if (order.customerName != null) order.customerName!,
                      if (order.itemCount != null) '${order.itemCount} món',
                    ].join(' · '),
                    style: TextStyle(
                        fontSize: 12, color: cs.onSurface.withOpacity(0.6)),
                  ),
                  if (order.externalCreatedAt != null) ...[
                    const SizedBox(height: 3),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.schedule_rounded,
                          size: 12, color: cs.onSurface.withOpacity(0.45)),
                      const SizedBox(width: 4),
                      Text(_fmtOrderTime(order.externalCreatedAt),
                          style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurface.withOpacity(0.55))),
                    ]),
                  ],
                ],
              ),
            ),
            Text(
              order.priceDisplay != null ? '${order.priceDisplay}₫' : '',
              style: TextStyle(
                  fontWeight: FontWeight.w800, color: color, fontSize: 15),
            ),
            const Icon(Icons.chevron_right_rounded),
          ]),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// Bottom sheet: chi tiết đơn + nút Xử lý
// ══════════════════════════════════════════════════════════════════

void _showOrderDetail(BuildContext context, WidgetRef ref,
    ExternalOrderModel order, GrabImportCallback? onImportGrab) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _OrderDetailSheet(order: order, onImportGrab: onImportGrab),
  );
}

class _OrderDetailSheet extends ConsumerStatefulWidget {
  final ExternalOrderModel order;
  final GrabImportCallback? onImportGrab;
  const _OrderDetailSheet({required this.order, this.onImportGrab});

  @override
  ConsumerState<_OrderDetailSheet> createState() => _OrderDetailSheetState();
}

class _OrderDetailSheetState extends ConsumerState<_OrderDetailSheet> {
  late Future<ExternalOrderDetail?> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  ExternalOrderDetail? _loadedDetail;

  Future<ExternalOrderDetail?> _load() async {
    final res = await ExternalOrderService.instance.getDetail(widget.order.id);
    _loadedDetail = res.isSuccess ? res.data : null;
    return _loadedDetail;
  }

  bool get _canImport =>
      widget.onImportGrab != null &&
          widget.order.platform == ExternalPlatform.grabFood;

  Future<void> _onProcess() async {
    final notifier = ref.read(externalOrderControllerProvider.notifier);
    // Grab + có callback đổ giỏ → thử đổ vào giỏ.
    if (_canImport && _loadedDetail != null) {
      final result = await widget.onImportGrab!(widget.order, _loadedDetail!);
      if (!mounted) return;
      switch (result) {
        case GrabImportResult.imported:
        case GrabImportResult.comboManual:
          notifier.handle(widget.order); // đánh dấu đã xử lý + gỡ khỏi list
          Navigator.pop(context);
          break;
        case GrabImportResult.nothingMatched:
        // Giữ đơn trong list để xử lý tay; chỉ đóng sheet.
          Navigator.pop(context);
          break;
      }
      return;
    }
    // Mặc định (Shopee, hoặc chưa tải được chi tiết): đánh dấu xử lý như cũ.
    notifier.handle(widget.order);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = _platformColor(widget.order.platform);

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.5,
      maxChildSize: 0.97,
      expand: false,
      builder: (context, scrollCtrl) => Container(
        decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                  color: cs.onSurface.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(2)),
            ),
            Expanded(
              child: FutureBuilder<ExternalOrderDetail?>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final d = snap.data;
                  if (d == null) {
                    return Center(
                        child: Text('Không tải được chi tiết đơn',
                            style: TextStyle(
                                color: cs.onSurface.withOpacity(0.5))));
                  }
                  return _buildDetail(context, d, color, scrollCtrl);
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: color,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    icon: Icon(_canImport
                        ? Icons.add_shopping_cart_rounded
                        : Icons.check_circle_outline_rounded),
                    label: Text(_canImport ? 'Đưa vào giỏ' : 'Xử lý',
                        style: const TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w800)),
                    onPressed: _onProcess,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetail(BuildContext context, ExternalOrderDetail d, Color color,
      ScrollController scrollCtrl) {
    final cs = Theme.of(context).colorScheme;
    return ListView(
      controller: scrollCtrl,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      children: [
        Row(children: [
          Icon(_platformIcon(widget.order.platform), color: color, size: 28),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.displayId.isEmpty ? widget.order.externalId : d.displayId,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              // Phase #26 — thời gian đặt món ngay dưới mã GF/SPX.
              if (widget.order.externalCreatedAt != null) ...[
                const SizedBox(height: 2),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.schedule_rounded,
                      size: 13, color: cs.onSurface.withOpacity(0.55)),
                  const SizedBox(width: 4),
                  Text(_fmtOrderTime(widget.order.externalCreatedAt),
                      style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: cs.onSurface.withOpacity(0.65))),
                ]),
              ],
            ]),
          ),
          if (d.state != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(20)),
              child: Text(d.state!,
                  style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            ),
        ]),
        const SizedBox(height: 12),
        _infoRow('Khách', d.eaterName ?? '—', cs),
        if (d.bookingCode != null) _infoRow('Mã booking', d.bookingCode!, cs),
        if (d.paymentMethod != null)
          _infoRow('Thanh toán', d.paymentMethod!, cs),
        if (d.driverName != null) _infoRow('Tài xế', d.driverName!, cs),
        const SizedBox(height: 16),
        Text('Món (${d.items.length})',
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
        const SizedBox(height: 8),
        ...d.items.map((it) => _itemRow(it, d.currencySymbol, cs)),
        const SizedBox(height: 16),
        const Divider(),
        if (d.subTotalDisplay != null)
          _moneyRow('Tạm tính', '${d.subTotalDisplay}${d.currencySymbol}', cs),
        if (d.promotionDisplay != null)
          _moneyRow('Khuyến mãi', '-${d.promotionDisplay}${d.currencySymbol}', cs),
        if (d.deliveryFeeDisplay != null)
          _moneyRow('Phí giao', '${d.deliveryFeeDisplay}${d.currencySymbol}', cs),
        if (d.totalDisplay != null)
          _moneyRow('Tổng', '${d.totalDisplay}${d.currencySymbol}', cs,
              bold: true, color: color),
      ],
    );
  }

  Widget _infoRow(String label, String value, ColorScheme cs) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      SizedBox(
          width: 110,
          child: Text(label,
              style: TextStyle(color: cs.onSurface.withOpacity(0.55)))),
      Expanded(
          child: Text(value,
              style: const TextStyle(fontWeight: FontWeight.w600))),
    ]),
  );

  Widget _itemRow(ExternalOrderItem it, String sym, ColorScheme cs) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Container(
        margin: const EdgeInsets.only(top: 2),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
            color: cs.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(6)),
        child: Text('${it.quantity}x',
            style: TextStyle(
                color: cs.primary, fontWeight: FontWeight.bold)),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(it.name,
                style: const TextStyle(fontWeight: FontWeight.w600)),
            if (it.modifiers.isNotEmpty)
              Text(it.modifiers.join(', '),
                  style: TextStyle(
                      fontSize: 12,
                      color: cs.onSurface.withOpacity(0.6))),
            if (it.comment != null)
              Text('Ghi chú: ${it.comment}',
                  style: TextStyle(
                      fontSize: 12,
                      fontStyle: FontStyle.italic,
                      color: cs.onSurface.withOpacity(0.6))),
            for (final dsc in it.discounts)
              Text('🏷 $dsc',
                  style: const TextStyle(
                      fontSize: 11, color: Colors.green)),
          ],
        ),
      ),
      if (it.priceDisplay != null)
        Text('${it.priceDisplay}$sym',
            style: const TextStyle(fontWeight: FontWeight.w600)),
    ]),
  );

  Widget _moneyRow(String label, String value, ColorScheme cs,
      {bool bold = false, Color? color}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Text(label,
              style: TextStyle(
                  color: cs.onSurface.withOpacity(0.7),
                  fontWeight: bold ? FontWeight.w800 : FontWeight.normal,
                  fontSize: bold ? 16 : 14)),
          const Spacer(),
          Text(value,
              style: TextStyle(
                  fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
                  fontSize: bold ? 17 : 14,
                  color: color)),
        ]),
      );
}

// Giữ import intl để format sau nếu cần (createdAt…).
// ignore: unused_element
String _fmtTime(int? ms) {
  if (ms == null) return '';
  return DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ms));
}

/// Giờ đặt đơn: "HH:mm" nếu hôm nay, ngược lại "HH:mm dd/MM".
String _fmtOrderTime(int? ms) {
  if (ms == null) return '';
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  final now = DateTime.now();
  final sameDay = d.year == now.year && d.month == now.month && d.day == now.day;
  return DateFormat(sameDay ? 'HH:mm' : 'HH:mm dd/MM').format(d);
}
