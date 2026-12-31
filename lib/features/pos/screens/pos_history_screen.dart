// lib/features/pos/screens/pos_history_screen.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:originaltaste/services/pos_service.dart';
import 'package:originaltaste/data/models/pos/pos_shift_model.dart';
import 'package:originaltaste/data/models/pos/pos_order_model.dart';
import 'package:originaltaste/services/pos_printer_service.dart';

import '../../../services/auth_service.dart';
import '../../../core/enums/user_role.dart';

// ─── Design tokens ──────────────────────────────────────────
class _D {
  static const grab     = Color(0xFF00B14F);
  static const shopee   = Color(0xFFEE4D2D);
  static const takeaway = Color(0xFF0EA5E9);
  static const dineIn   = Color(0xFF0D9488);
  static const xanhSm   = Color(0xFF00B14F);
  static const offline  = Color(0xFF94A3B8);

  static Color srcColor(String src) => switch (src) {
    'TAKE_AWAY'   => takeaway,
    'DINE_IN'     => dineIn,
    'SHOPEE_FOOD' => shopee,
    'GRAB_FOOD'   => grab,
    'XANH_SM'     => xanhSm,
    _             => offline,
  };

  static String srcLabel(String src) => switch (src) {
    'TAKE_AWAY'   => 'Take Away',
    'DINE_IN'     => 'Dine In',
    'SHOPEE_FOOD' => 'Shopee',
    'GRAB_FOOD'   => 'Grab',
    'XANH_SM'     => 'Xanh SM',
    _             => 'Offline',
  };
}

// ═══════════════════════════════════════════════════════════════
// ROOT SCREEN
// ═══════════════════════════════════════════════════════════════

class PosHistoryScreen extends StatefulWidget {
  const PosHistoryScreen({super.key});
  @override
  State<PosHistoryScreen> createState() => _PosHistoryScreenState();
}

class _PosHistoryScreenState extends State<PosHistoryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark       = Theme.of(context).brightness == Brightness.dark;
    final cs           = Theme.of(context).colorScheme;
    final bgColor      = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final surfaceColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor  = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textPrimary  = isDark ? Colors.white : const Color(0xFF0F172A);

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(children: [
        Container(
          color: surfaceColor,
          child: SafeArea(
            bottom: false,
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text('Lịch sử',
                    style: TextStyle(
                      fontSize: 22, fontWeight: FontWeight.w800,
                      letterSpacing: -0.5, color: textPrimary,
                    )),
              ),
              const SizedBox(height: 12),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 20),
                height: 40,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TabBar(
                  controller: _tabs,
                  padding: const EdgeInsets.all(4),
                  indicator: BoxDecoration(
                    color: cs.primary,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: [BoxShadow(color: cs.primary.withOpacity(0.3), blurRadius: 8, offset: const Offset(0, 2))],
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  labelColor: Colors.white,
                  unselectedLabelColor: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
                  labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                  unselectedLabelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                  tabs: const [
                    Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.people_alt_outlined, size: 14), SizedBox(width: 6), Text('Ca làm việc'),
                    ])),
                    Tab(child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.inventory_2_outlined, size: 14), SizedBox(width: 6), Text('Nhập kho'),
                    ])),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Divider(height: 1, color: borderColor),
            ]),
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: [
              _ShiftHistoryTab(isDark: isDark, surfaceColor: surfaceColor, borderColor: borderColor, bgColor: bgColor),
              _StockImportHistoryTab(isDark: isDark, surfaceColor: surfaceColor, borderColor: borderColor),
            ],
          ),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// TAB 1 — Ca làm việc
// ═══════════════════════════════════════════════════════════════

class _ShiftHistoryTab extends StatefulWidget {
  final bool isDark;
  final Color surfaceColor, borderColor, bgColor;
  const _ShiftHistoryTab({
    required this.isDark, required this.surfaceColor,
    required this.borderColor, required this.bgColor,
  });
  @override
  State<_ShiftHistoryTab> createState() => _ShiftHistoryTabState();
}

class _ShiftHistoryTabState extends State<_ShiftHistoryTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  // 2026-11-20: Xử lý riêng theo TÀI KHOẢN (user id), khớp cấu hình cầu nối HĐ.
  //   • user id 3 (store 6) → mỗi đơn có nút "Sync HĐ" đẩy copy sang store 9.
  //   • user id 16 (store 9) → lịch sử là BẢNG, không ca/ngày/báo cáo, infinity scroll.
  static const int _kSourceUserId = 3;
  static const int _kBridgeUserId = 16;
  int? _userId;
  bool get _isSource => _userId == _kSourceUserId;
  bool get _isBridge => _userId == _kBridgeUserId;

  List<PosShiftModel> _shifts = [];
  PosShiftModel?      _selShift;
  List<PosOrderModel> _orders = [];
  bool   _loadingShifts = true;
  bool   _loadingOrders = false;
  String _search        = '';
  // Phase #15 — chọn theo KHOẢNG ngày (from..to). Mặc định = hôm nay.
  String _fromDate = DateTime.now().toString().substring(0, 10);
  String _toDate   = DateTime.now().toString().substring(0, 10);
  String get _dateLabel =>
      _fromDate == _toDate ? _fromDate : '$_fromDate → $_toDate';
  // Phase #11 — track các order đang trong flow đồng bộ để chống double-click
  // (user bấm "Sync HĐ" 2 lần trước khi BE cập nhật eInvoiceStatus → trùng).
  final Set<int> _syncingIds = <int>{};

  @override
  void initState() {
    super.initState();
    _userId = AuthService.instance.currentUserId;
    if (_isBridge) {
      _loadingShifts = false;   // store cầu nối: dùng bảng riêng (_AllOrdersTable)
    } else {
      _loadShifts();
    }
  }

  // Store nguồn (user 3): đồng bộ 1 đơn sang store xuất hóa đơn (-CP).
  //
  // Luồng 2026-11-28:
  //   bấm "Sync HĐ"
  //     → sheet chi tiết đơn (sửa giá + tỷ suất thuế từng dòng)
  //       → bấm "Xác nhận đồng bộ" → modal xác nhận
  //          • Hủy     : đóng modal, sheet chi tiết GIỮ NGUYÊN để sửa tiếp
  //          • Xác nhận: sheet đóng và trả override → mới gọi API đồng bộ
  //   Đóng sheet bằng nút X / vuốt xuống → overrides == null → không làm gì.
  /// Đơn có phải phát sinh TRONG NGÀY hôm nay không (giờ máy = giờ VN).
  bool _isToday(int createdAtMs) {
    if (createdAtMs <= 0) return false;
    final now = DateTime.now();
    final d = DateTime.fromMillisecondsSinceEpoch(createdAtMs);
    return d.year == now.year && d.month == now.month && d.day == now.day;
  }

  Future<void> _syncOrder(PosOrderModel order) async {
    final messenger = ScaffoldMessenger.of(context);

    // Phase #11 — Guard: đơn đã có eInvoice (ISSUED/QUEUED/ISSUING/DRAFT) hoặc
    // đang trong flow sync → không cho bấm lại.
    final st = order.eInvoiceStatus;
    if (st == 'ISSUED' || st == 'QUEUED' || st == 'ISSUING' || st == 'DRAFT') {
      messenger.showSnackBar(SnackBar(
        content: Text(st == 'ISSUED'
            ? 'Đơn ${order.orderCode} đã có hóa đơn, không thể đồng bộ lại.'
            : 'Đơn ${order.orderCode} đang chờ phát hành, vui lòng chờ.'),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
      return;
    }
    if (_syncingIds.contains(order.id)) return;  // chống double-click

    // Chặn tại client khi đồng hồ đã qua 00:00 (đơn không còn là đơn trong ngày).
    // Hiện lỗi + render lại danh sách để nút sync của các đơn cũ biến mất.
    if (!_isToday(order.createdAt)) {
      if (mounted) setState(() {});
      messenger.showSnackBar(SnackBar(
        content: Text(
          'Chỉ được xuất hóa đơn cho đơn trong ngày. '
              'Đơn ${order.orderCode} đã sang ngày khác, không thể đồng bộ.',
        ),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
      return;
    }

    final lastIssued = await PosService.instance.getLastSyncedInvoiceTime();
    if (!mounted) return;
    if (lastIssued != null && order.createdAt > 0 && order.createdAt < lastIssued) {
      messenger.showSnackBar(SnackBar(
        content: Text(
          'Không thể đồng bộ đơn ${order.orderCode}: giao dịch lúc ${_fmtDT(order.createdAt)} '
              'sớm hơn hóa đơn mới nhất đã phát hành (${_fmtDT(lastIssued)}). '
              'Hóa đơn số sau không được có thời điểm lập sớm hơn số trước.',
        ),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
      return;
    }
    // Phase #24 — sheet trả Map {items, comboSplitMode, removedItemIds}.
    // Phase #35 — thêm invoiceOverride (nếu user bật form override).
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SyncInvoiceSheet(order: order),
    );
    if (result == null) return;
    final items = (result['items'] as List?)?.cast<Map<String, dynamic>>();
    final comboMode = result['comboSplitMode'] as String?;
    final removedIds = (result['removedItemIds'] as List?)?.cast<int>();
    final invoiceOverride = result['invoiceOverride'] as Map<String, dynamic>?;  // Phase #35
    final bakeBillDiscount = result['bakeBillDiscount'] == true;  // Phase #14
    final invoiceTotal = (result['invoiceTotal'] as num?)?.round();  // Phase #20
    // Phase #11 — Mark syncing, disable nút ngay lập tức (optimistic).
    setState(() => _syncingIds.add(order.id));
    try {
      await PosService.instance.syncOrderInvoice(
        order.id,
        items: items,
        comboSplitMode: comboMode,
        removedItemIds: removedIds,  // Phase #24
        invoiceOverride: invoiceOverride,  // Phase #35
        bakeBillDiscount: bakeBillDiscount,  // Phase #14
        invoiceTotal: invoiceTotal,  // Phase #20 — ép tổng HĐ theo sheet
      );
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text('Đã đồng bộ đơn ${order.orderCode} sang hóa đơn'),
        backgroundColor: const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
      final shiftId = _selShift?.id;
      if (shiftId != null) await _loadOrders(shiftId);
    } catch (e) {
      if (!mounted) return;
      // Render lại danh sách: nếu lỗi do đơn đã sang ngày khác (BE chặn),
      // nút sync của các đơn cũ sẽ biến mất sau khi tính lại _isToday.
      setState(() {});
      messenger.showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } finally {
      if (mounted) setState(() => _syncingIds.remove(order.id));
    }
  }

  Future<void> _loadShifts() async {
    setState(() => _loadingShifts = true);
    try {
      final list = await PosService.instance.getShiftsByRange(_fromDate, _toDate);
      // Phase #15 — ca mới nhất lên đầu (ngày mới → cũ, cùng ngày giờ mở mới → cũ).
      list.sort((a, b) {
        final d = b.shiftDate.compareTo(a.shiftDate);
        return d != 0 ? d : b.openTime.compareTo(a.openTime);
      });
      if (mounted) setState(() {
        _shifts        = list;
        _loadingShifts = false;
        if (list.isNotEmpty) { _selShift = list.first; _loadOrders(list.first.id); }
        else                 { _selShift = null; _orders = []; }
      });
    } catch (_) { if (mounted) setState(() => _loadingShifts = false); }
  }

  Future<void> _loadOrders(int shiftId) async {
    setState(() { _loadingOrders = true; _orders = []; });
    try {
      final list = await PosService.instance.getOrdersByShift(shiftId);
      if (mounted) setState(() => _orders = list);
    } catch (_) {
    } finally { if (mounted) setState(() => _loadingOrders = false); }
  }

  // ── Xóa đơn hàng ─────────────────────────────────────────────
  Future<void> _deleteOrder(PosOrderModel order) async {
    // Hiện dialog nhập mật khẩu
    final passcode = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeletePasswordDialog(subtitle: order.orderCode),
    );
    if (passcode == null || !mounted) return;

    // Gọi API xóa — backend validate passcode
    try {
      await PosService.instance.deleteOrder(order.id, passcode);
      if (!mounted) return;
      setState(() => _orders.removeWhere((o) => o.id == order.id));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Text('Đã xóa đơn ${order.orderCode}'),
        ]),
        backgroundColor: Colors.red.shade600,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 3),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Lỗi: $e'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  // ── Toggle payment method ────────────────────────────────────
  Future<void> _togglePayment(PosOrderModel order) async {
    final newMethod = order.paymentMethod == 'CASH' ? 'TRANSFER' : 'CASH';
    final newLabel  = newMethod == 'CASH' ? 'Tiền mặt' : 'Chuyển khoản';
    final cs        = Theme.of(context).colorScheme;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark   = Theme.of(ctx).brightness == Brightness.dark;
        final surface  = widget.surfaceColor;
        final txtPri   = isDark ? Colors.white : const Color(0xFF0F172A);
        final txtSec   = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
        final isToCard = newMethod == 'TRANSFER';
        final color    = isToCard ? const Color(0xFF3B82F6) : const Color(0xFF10B981);
        final icon     = isToCard ? Icons.account_balance_outlined : Icons.payments_outlined;

        return AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          actionsPadding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
          title: Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('Đổi thanh toán',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: txtPri))),
          ]),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 4),
            Text(order.orderCode,
                style: TextStyle(fontSize: 12, color: txtSec)),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              // From badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: (order.paymentMethod == 'CASH'
                      ? const Color(0xFF10B981) : const Color(0xFF3B82F6)).withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: (order.paymentMethod == 'CASH'
                      ? const Color(0xFF10B981) : const Color(0xFF3B82F6)).withOpacity(0.3)),
                ),
                child: Text(
                  order.paymentMethod == 'CASH' ? 'Tiền mặt' : 'Chuyển khoản',
                  style: TextStyle(
                    fontSize: 12, fontWeight: FontWeight.w600,
                    color: order.paymentMethod == 'CASH'
                        ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: txtSec),
              ),
              // To badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: color.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: color.withOpacity(0.4)),
                ),
                child: Text(newLabel,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
              ),
            ]),
            const SizedBox(height: 8),
          ]),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Hủy', style: TextStyle(color: txtSec)),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: color,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              child: Text('Xác nhận', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ),
          ],
        );
      },
    );

    if (confirmed != true || !mounted) return;

    try {
      await PosService.instance.updateOrderPaymentMethod(order.id, newMethod);
      if (!mounted) return;
      // Reload orders list
      if (_selShift != null) _loadOrders(_selShift!.id);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.check_circle_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Text('Đã đổi sang $newLabel'),
        ]),
        backgroundColor: newMethod == 'TRANSFER'
            ? const Color(0xFF3B82F6) : const Color(0xFF10B981),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Lỗi: $e'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  // ═══════════════════════════════════════════════════════════
  // REOPEN SHIFT (admin, cùng ngày, ca đã đóng)
  // ═══════════════════════════════════════════════════════════

  bool get _canReopenSelectedShift {
    final s = _selShift;
    if (s == null) return false;
    if (!s.isClosed) return false;      // Chỉ CLOSED
    if (!s.isToday)  return false;      // Chỉ trong ngày hiện tại
    final role = AuthService.instance.currentRole;
    return role == UserRole.admin || role == UserRole.superAdmin;
  }

  Future<void> _reopenShift(PosShiftModel shift) async {
    final surface = widget.surfaceColor;
    final isDark  = widget.isDark;
    final txtPri  = isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec  = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.orange.withOpacity(0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.lock_open_rounded,
                color: Colors.orange, size: 18),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text('Mở lại ca',
                style: TextStyle(fontSize: 15,
                    fontWeight: FontWeight.w800, color: txtPri)),
          ),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Ca #${shift.id} — ${shift.staffName}',
                  style: TextStyle(fontSize: 13,
                      color: txtPri, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              Text('Ngày ${shift.shiftDate}',
                  style: TextStyle(fontSize: 12, color: txtSec)),
              const SizedBox(height: 12),
              Text(
                'Số liệu kết ca (tiền két, tồn kho) sẽ được LƯU LẠI làm '
                    'snapshot để kiểm toán. Ca sẽ chuyển về OPEN để tạo đơn bù. '
                    'Khi xong, nhớ đóng ca lại với số đếm mới.',
                style: TextStyle(fontSize: 12, color: txtSec, height: 1.4),
              ),
              if (shift.reopenCount > 0) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: Colors.orange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.orange.withOpacity(0.3)),
                  ),
                  child: Text(
                    'Ca này đã được mở lại ${shift.reopenCount} lần trước đó.',
                    style: const TextStyle(fontSize: 11,
                        color: Colors.orange, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Hủy', style: TextStyle(color: txtSec)),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.orange,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
            child: const Text('Mở lại ca',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final newShift = await PosService.instance.reopenShift(shift.id);
      if (!mounted) return;
      // Reload danh sách ca để UI đồng bộ
      await _loadShifts();
      if (mounted) {
        setState(() {
          _selShift = _shifts.firstWhere(
                  (s) => s.id == newShift.id,
              orElse: () => newShift);
        });
        _loadOrders(newShift.id);
      }
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Row(children: [
          const Icon(Icons.lock_open_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Text('Đã mở lại ca #${shift.id}'),
        ]),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Lỗi: $e'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  String _ymd(DateTime d) => d.toString().substring(0, 10);

  // Phase #15 — đặt khoảng ngày rồi load lại ca.
  void _applyRange(DateTime from, DateTime to) {
    setState(() {
      _fromDate = _ymd(from);
      _toDate   = _ymd(to);
    });
    _loadShifts();
  }

  // Phase #15 — chọn khoảng ngày tùy ý (from..to).
  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    DateTime start, end;
    try {
      start = DateTime.parse(_fromDate);
      end   = DateTime.parse(_toDate);
    } catch (_) { start = now; end = now; }
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now,
      initialDateRange: DateTimeRange(start: start, end: end),
    );
    if (picked != null && mounted) _applyRange(picked.start, picked.end);
  }

  // Phase #15 — menu chọn ngày: Hôm nay / Tuần này / Tháng này / khoảng tùy ý.
  Future<void> _pickDate() async {
    final cs      = Theme.of(context).colorScheme;
    final surface = widget.surfaceColor;
    final textPri = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final now     = DateTime.now();

    await showModalBottomSheet(
      context: context,
      backgroundColor: surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        Widget quick(String label, IconData ic, VoidCallback onTap) => ListTile(
          leading: Icon(ic, color: cs.primary, size: 20),
          title: Text(label, style: TextStyle(
              color: textPri, fontSize: 14, fontWeight: FontWeight.w600)),
          onTap: () { Navigator.pop(ctx); onTap(); },
        );
        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(
                color: widget.borderColor,
                borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 6),
            quick('Hôm nay', Icons.today_rounded, () => _applyRange(now, now)),
            quick('Tuần này', Icons.view_week_rounded, () {
              final monday = now.subtract(Duration(days: now.weekday - 1));
              _applyRange(
                  DateTime(monday.year, monday.month, monday.day), now);
            }),
            quick('Tháng này', Icons.calendar_month_rounded,
                    () => _applyRange(DateTime(now.year, now.month, 1), now)),
            Divider(height: 1, color: widget.borderColor),
            quick('Chọn khoảng ngày…', Icons.date_range_rounded, _pickDateRange),
            const SizedBox(height: 8),
          ]),
        );
      },
    );
  }

  String _fmt(double v)    => v.toStringAsFixed(0).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');
  String _fmtTime(int ts)  => ts == 0 ? '—' : DateFormat('HH:mm').format(DateTime.fromMillisecondsSinceEpoch(ts));
  String _fmtDT(int ts)    => ts == 0 ? '—' : DateFormat('HH:mm  dd/MM').format(DateTime.fromMillisecondsSinceEpoch(ts));

  List<PosOrderModel> get _filtered => _search.isEmpty
      ? _orders
      : _orders.where((o) => o.orderCode.toLowerCase().contains(_search.toLowerCase())).toList();

  double get _totalRevenue  => _orders.fold(0, (s, o) => s + o.finalAmount);
  int    get _orderCount    => _orders.length;
  double get _cashTotal     => _orders.where((o) => o.paymentMethod == 'CASH').fold(0, (s, o) => s + o.finalAmount);
  double get _transferTotal => _orders.where((o) => o.paymentMethod != 'CASH').fold(0, (s, o) => s + o.finalAmount);

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs            = Theme.of(context).colorScheme;
    final textPrimary   = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    const topRowH       = 57.0;

    // 2026-11-20: Store cầu nối xuất hóa đơn (user id 16 / store 9): lịch sử là
    //   BẢNG đơn (mới → cũ) + infinity scroll, KHÔNG ca/ngày, KHÔNG báo cáo.
    if (_isBridge) {
      return _AllOrdersTable(
        isDark: widget.isDark,
        surfaceColor: widget.surfaceColor,
        borderColor: widget.borderColor,
        bgColor: widget.bgColor,
        formatMoney: _fmt,
        formatDate: _fmtDT,
        onTapOrder: _showDetail,
      );
    }

    return Row(children: [

      // ══ Sidebar (ẩn với store cầu nối xuất hóa đơn — xem toàn bộ, không ca) ══
      if (!_isBridge) Container(
        width: 190,
        decoration: BoxDecoration(
          color: widget.surfaceColor,
          border: Border(right: BorderSide(color: widget.borderColor)),
        ),
        child: Column(children: [
          InkWell(
            onTap: _pickDate,
            child: SizedBox(
              height: topRowH,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(children: [
                  Icon(Icons.calendar_month_outlined, size: 14, color: cs.primary),
                  const SizedBox(width: 7),
                  Expanded(child: Text(_dateLabel,
                      style: TextStyle(fontSize: 12, color: cs.primary, fontWeight: FontWeight.w700),
                      overflow: TextOverflow.ellipsis)),
                  Icon(Icons.expand_more_rounded, color: cs.primary, size: 16),
                ]),
              ),
            ),
          ),
          Divider(height: 1, color: widget.borderColor),
          Expanded(
            child: _loadingShifts
                ? Center(child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
                : _shifts.isEmpty
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.people_alt_outlined, size: 36, color: textSecondary.withOpacity(0.3)),
              const SizedBox(height: 8),
              Text('Không có ca', style: TextStyle(color: textSecondary, fontSize: 12)),
            ]))
                : ListView.builder(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
              itemCount: _shifts.length,
              itemBuilder: (_, i) {
                final s     = _shifts[i];
                final isSel = _selShift?.id == s.id;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () { setState(() => _selShift = s); _loadOrders(s.id); },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isSel ? cs.primary.withOpacity(widget.isDark ? 0.2 : 0.08) : Colors.transparent,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: isSel ? cs.primary.withOpacity(0.4) : Colors.transparent),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(s.staffName,
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13,
                                  color: isSel ? cs.primary : textPrimary),
                              overflow: TextOverflow.ellipsis)),
                          if (s.isOpen)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: Colors.green.withOpacity(0.15), borderRadius: BorderRadius.circular(20)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Container(width: 5, height: 5, decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle)),
                                const SizedBox(width: 3),
                                const Text('Live', style: TextStyle(fontSize: 9, color: Colors.green, fontWeight: FontWeight.w800)),
                              ]),
                            ),
                          if (s.reopenCount > 0)
                            Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.orange.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.replay_rounded, size: 9, color: Colors.orange),
                                const SizedBox(width: 3),
                                Text('x${s.reopenCount}',
                                    style: const TextStyle(fontSize: 9,
                                        color: Colors.orange,
                                        fontWeight: FontWeight.w800)),
                              ]),
                            ),
                        ]),
                        const SizedBox(height: 5),
                        Row(children: [
                          Icon(Icons.schedule_outlined, size: 11, color: textSecondary),
                          const SizedBox(width: 4),
                          Text('${_fmtTime(s.openTime)} – ${s.closeTime != null ? _fmtTime(s.closeTime!) : "..."}',
                              style: TextStyle(fontSize: 11, color: textSecondary)),
                        ]),
                        const SizedBox(height: 5),
                        // Phase #15 — 2 dòng: trên = doanh thu (sau giảm giá, đã
                        // gồm thuế), dưới = số đơn.
                        Text('${_fmt(s.totalRevenue)}đ',
                            style: TextStyle(fontSize: 14,
                                color: isSel ? cs.primary : textPrimary,
                                fontWeight: FontWeight.w800),
                            overflow: TextOverflow.ellipsis),
                        const SizedBox(height: 2),
                        Row(children: [
                          Icon(Icons.receipt_long_outlined, size: 11, color: textSecondary),
                          const SizedBox(width: 4),
                          Text('${s.totalOrders} đơn',
                              style: TextStyle(fontSize: 11, color: textSecondary)),
                        ]),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
        ]),
      ),

      // ══ Right panel ════════════════════════════════════════
      Expanded(
        child: Container(
          color: widget.bgColor,
          child: Column(children: [
            Container(
              color: widget.surfaceColor,
              height: topRowH,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: _orders.isNotEmpty && (_isBridge || _selShift != null)
                  ? Row(children: [
                _StatCard(label: 'Tổng đơn',     value: '$_orderCount',             valueColor: textPrimary,              isDark: widget.isDark, icon: Icons.receipt_long_outlined),
                const SizedBox(width: 8),
                _StatCard(label: 'Doanh thu',    value: '${_fmt(_totalRevenue)}đ',  valueColor: cs.primary,               isDark: widget.isDark, icon: Icons.trending_up_rounded),
                const SizedBox(width: 8),
                _StatCard(label: 'Tiền mặt',     value: '${_fmt(_cashTotal)}đ',     valueColor: const Color(0xFF10B981),  isDark: widget.isDark, icon: Icons.payments_outlined),
                const SizedBox(width: 8),
                _StatCard(label: 'Chuyển khoản', value: '${_fmt(_transferTotal)}đ', valueColor: const Color(0xFF3B82F6),  isDark: widget.isDark, icon: Icons.account_balance_outlined),
                const SizedBox(width: 8),
                if (_canReopenSelectedShift) ...[
                  _ReopenShiftButton(
                    isDark: widget.isDark,
                    onTap: () => _reopenShift(_selShift!),
                  ),
                  const SizedBox(width: 8),
                ],
                // Store cầu nối xuất hóa đơn: KHÔNG có nút báo cáo.
                if (!_isBridge)
                  _ExportIconButton(
                    isDark: widget.isDark,
                    surfaceColor: widget.surfaceColor,
                    borderColor: widget.borderColor,
                    selectedShift: _selShift,
                  ),
              ])
                  : Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                if (_canReopenSelectedShift) ...[
                  _ReopenShiftButton(
                    isDark: widget.isDark,
                    onTap: () => _reopenShift(_selShift!),
                  ),
                  const SizedBox(width: 8),
                ],
                if (!_isBridge)
                  _ExportIconButton(
                    isDark: widget.isDark,
                    surfaceColor: widget.surfaceColor,
                    borderColor: widget.borderColor,
                    selectedShift: _selShift,
                  ),
              ]),
            ),
            Divider(height: 1, color: widget.borderColor),
            Container(
              color: widget.surfaceColor,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              child: TextField(
                style: TextStyle(fontSize: 13, color: widget.isDark ? Colors.white : const Color(0xFF0F172A)),
                decoration: InputDecoration(
                  hintText: 'Tìm mã đơn hàng...',
                  hintStyle: TextStyle(fontSize: 13, color: textSecondary),
                  prefixIcon: Icon(Icons.search_rounded, size: 18, color: textSecondary),
                  filled: true,
                  fillColor: widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: widget.borderColor)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: cs.primary, width: 1.5)),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            Divider(height: 1, color: widget.borderColor),
            Expanded(
              child: _loadingOrders
                  ? Center(child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
                  : (!_isBridge && _selShift == null)
                  ? _EmptyHint(icon: Icons.touch_app_outlined, message: 'Chọn một ca để xem đơn hàng', isDark: widget.isDark)
                  : _filtered.isEmpty
                  ? _EmptyHint(icon: Icons.receipt_long_outlined, message: 'Không có đơn hàng', isDark: widget.isDark)
                  : ListView.builder(
                padding: EdgeInsets.fromLTRB(14, 12, 14, MediaQuery.of(context).padding.bottom + 12),
                itemCount: _filtered.length,
                itemBuilder: (_, i) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _OrderTile(
                    order: _filtered[i],
                    formatMoney: _fmt,
                    formatDate: _fmtDT,
                    isDark: widget.isDark,
                    surfaceColor: widget.surfaceColor,
                    borderColor: widget.borderColor,
                    onTap: () => _showDetail(_filtered[i]),
                    onDelete: () => _deleteOrder(_filtered[i]),
                    onTogglePayment: () => _togglePayment(_filtered[i]),
                    // 2026-11-20: chỉ store nguồn (vd 6) mới có nút đồng bộ HĐ.
                    // 2026-12-18: chỉ hiện nút sync cho đơn TRONG NGÀY (hôm nay).
                    // Phase #11: ẩn khi đang trong flow sync để chống double-click.
                    onSync: (_isSource && _isToday(_filtered[i].createdAt)
                        && !_syncingIds.contains(_filtered[i].id))
                        ? () => _syncOrder(_filtered[i])
                        : null,
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    ]);
  }

  void _showDetail(PosOrderModel order) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _OrderDetailSheet(
        order: order,
        formatMoney: _fmt,
        formatDate: _fmtDT,
        isDark: widget.isDark,
        surfaceColor: widget.surfaceColor,
        borderColor: widget.borderColor,
        onDelete: () {
          Navigator.pop(context);
          _deleteOrder(order);
        },
        onPrint: () => _printOrderBill(order),
      ),
    );
  }

  // ── In bill từ history ────────────────────────────────────────
  // Flow: fetch store info → kết nối IP → build bill → in
  Future<void> _printOrderBill(PosOrderModel order) async {
    if (!mounted) return;

    final currentUserId = AuthService.instance.currentUserId;

    final isAppOrder  = order.orderSource == 'SHOPEE_FOOD' ||
        order.orderSource == 'GRAB_FOOD' ||
        order.orderSource == 'XANH_SM';
    final appPlatform = order.orderSource;

    // ── Build BillItem (giống autoPrint) ─────────────────────
    final billItems = order.items.map((item) {

      final addons  = <BillAddon>[];
      final options = <BillOption>[];
      for (final variant in item.selectedIngredients) {
        final groupName   = variant['variantGroupName'] as String? ?? '';
        final ingredients = variant['selectedIngredients'] as List<dynamic>? ?? [];
        final isAddonGroup = groupName.toLowerCase().contains('món thêm') ||
            groupName.toLowerCase().contains('addon');
        for (final ing in ingredients) {
          final ingMap     = ing as Map<String, dynamic>;
          final addonPrice = (ingMap['addonPrice'] as num?)?.toDouble();
          final name  = ingMap['ingredientName'] as String? ?? '';
          final rawCount = ingMap['selectedCount']  as int?    ?? 1;
          // Phase #17 — GROUP member × overrideQty (xem _buildOrderItem).
          final comboInvGroup = ingMap['comboInvoiceGroup'] as String?;
          final comboInvQty   = ingMap['comboInvoiceGroupQty'] as int?;
          final int count = (comboInvGroup != null && comboInvGroup.isNotEmpty
              && comboInvQty != null && comboInvQty > 1)
              ? rawCount * comboInvQty
              : rawCount;
          final countPerUnit = item.quantity > 0
              ? (count / item.quantity).round()
              : count;
          if (isAddonGroup || (addonPrice != null && addonPrice > 0)) {
            final price = addonPrice ?? 0.0;
            if (price > 0 && count > 0) {
              addons.add(BillAddon(
                name:      name,
                quantity:  countPerUnit > 0 ? countPerUnit : count,
                unitPrice: price,
              ));
            }
          } else if (!item.looseSale && count > 0) {
            options.add(BillOption(
              name:     name,
              quantity: countPerUnit > 0 ? countPerUnit : count,
            ));
          }
        }
      }

      // unitPrice = (finalUnitPrice × qty + addonAmount) / qty
      // = finalUnitPrice + addonPerUnit
      // giống autoPrint: cartItem.subtotal / cartItem.quantity
      final double addonPerUnit = item.quantity > 0
          ? item.addonAmount / item.quantity
          : 0;

      final double unitPriceToPrint;
      if (isAppOrder) {
        unitPriceToPrint = item.defaultPrice + addonPerUnit;
      } else if (item.discountPercent > 0) {
        // có giảm % → dùng defaultPrice (giá gốc niêm yết) + addon
        unitPriceToPrint = item.defaultPrice + addonPerUnit;
      } else {
        unitPriceToPrint = item.finalUnitPrice + addonPerUnit;
      }

      return BillItem(
        name:             item.productName,
        quantity:         item.quantity,
        unitPrice:        unitPriceToPrint,
        basePricePerUnit: unitPriceToPrint,
        discountPercent:  item.discountPercent,
        options:          options,
        addons:           addons,
        weightLabel:      item.looseLabel,   // ← Ý 2: "2 Miếng"
      );
    }).toList();

    // ── Tính tổng (giống autoPrint) ──────────────────────────
    // billSubTotal = unitPrice (đã bake addon) × qty
    // KHÔNG cộng thêm addon.total vì addon đã bake vào unitPrice rồi
    final billSubTotal = billItems.fold<double>(
        0, (s, i) => s + i.total);

    // Giảm giá — giống autoPrint itemDiscountBaked
    double itemDiscountBaked = 0;
    if (!isAppOrder) {
      for (final item in order.items) {
        if (item.discountPercent > 0) {
          // defaultPrice = giá gốc, finalUnitPrice = giá sau giảm %
          final bakedDiscount =
              (item.defaultPrice - item.finalUnitPrice) * item.quantity;
          itemDiscountBaked += bakedDiscount;
        }
      }
    }
    final billDiscountAmount =
    (order.discountAmount - itemDiscountBaked).clamp(0.0, double.infinity);

    final billFinalAmount = isAppOrder
        ? (billSubTotal - order.discountAmount).clamp(0.0, double.infinity)
        : order.finalAmount;

    // VAT breakdown
    final Map<int, double> vatBreakdown = {};
    for (final item in order.items) {
      if (item.vatPercent > 0 && item.vatAmount > 0) {
        vatBreakdown.update(item.vatPercent, (v) => v + item.vatAmount,
            ifAbsent: () => item.vatAmount);
      }
    }

    final bill = BillData(
      userId: currentUserId,
      orderCode:        order.orderCode,
      printTime:        DateTime.fromMillisecondsSinceEpoch(order.createdAt),
      cashierName:      order.staffName,
      customerPhone:    order.customerPhone,
      customerName:     order.customerName,
      orderSource:      order.orderSource,
      items:            billItems,
      subTotal:         billSubTotal,
      discountAmount:   billDiscountAmount,
      vatAmount:        order.totalVat,
      vatBreakdown:     vatBreakdown,
      finalAmount:      billFinalAmount,
      paymentMethod:    order.paymentMethod,
      platformFee:      0,
      platformRate:     0,
      netRevenue:       0,
      appOrderCode:     order.appOrderCode,
      eVoucherCode:     order.eVoucherCode,
      eVoucherDiscount: order.eVoucherDiscountAmount,
      invoiceToken:     order.invoiceToken,
    );

    // ── DEBUG LOG (giống autoPrint) ──────────────────────────
    debugPrint('========== REPRINT BILL DEBUG ==========');
    debugPrint('orderCode    : ${bill.orderCode}');
    debugPrint('orderSource  : ${bill.orderSource}');
    debugPrint('subTotal     : ${bill.subTotal}');
    debugPrint('discountAmt  : ${bill.discountAmount}');
    debugPrint('vatAmount    : ${bill.vatAmount}');
    debugPrint('vatBreakdown : ${bill.vatBreakdown}');
    debugPrint('finalAmount  : ${bill.finalAmount}');
    debugPrint('eVoucher     : ${bill.eVoucherCode} / -${bill.eVoucherDiscount}');
    debugPrint('---------- ITEMS ----------');
    for (final it in bill.items) {
      debugPrint(
        '  [${it.name}]'
            '  qty=${it.quantity}'
            '  unitPrice=${it.unitPrice}'
            '  basePricePerUnit=${it.basePricePerUnit}'
            '  discountPercent=${it.discountPercent}%'
            '  addonPerUnit=${it.addons.fold(0.0, (s, a) => s + a.unitPrice * a.quantity)}'
            '  total=${it.total}',
      );
      for (final a in it.addons) {
        debugPrint('      addon: ${a.name} x${a.quantity} @ ${a.unitPrice}');
      }
    }
    debugPrint('---------- DISCOUNT BREAKDOWN ----------');
    debugPrint('order.discountAmount (server) : ${order.discountAmount}');
    debugPrint('itemDiscountBaked (% mon bake): $itemDiscountBaked');
    debugPrint('billDiscountAmount (tong bill): $billDiscountAmount');
    debugPrint('---------- TOTALS ----------');
    debugPrint('billSubTotal  : $billSubTotal');
    debugPrint('billFinal     : $billFinalAmount');
    debugPrint('order.finalAmount (server)    : ${order.finalAmount}');
    debugPrint('check (subTotal - discount)   : ${billSubTotal - billDiscountAmount}');
    debugPrint('=========================================');

    // ── Kết nối máy in và in ─────────────────────────────────
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: const Row(children: [
        SizedBox(width: 16, height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
        SizedBox(width: 10),
        Text('Đang kết nối máy in...'),
      ]),
      duration: const Duration(seconds: 10),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ));

    try {
      final storeInfo = await PosService.instance.getStoreInfo();
      final printerIp = storeInfo['printerIp'] as String?;
      if (!mounted) return;
      if (printerIp == null || printerIp.trim().isEmpty) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Không tìm thấy máy in'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
        return;
      }
      final connected = await PosPrinterService.instance.testConnection(printerIp.trim());

      if (!mounted) return;
      if (!connected) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Không kết nối được máy in ($printerIp)'),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
        return;
      }

      final tempProfile = StoreProfile(
        name:       storeInfo['name']      as String? ?? '',
        address:    storeInfo['address']   as String? ?? '',
        phone:      storeInfo['phone']     as String? ?? '',
        printerIp:  printerIp.trim(),
        shopeeRate: (storeInfo['shopeeRate'] as num?)?.toDouble() ?? 0.0,
        grabRate:   (storeInfo['grabRate']   as num?)?.toDouble() ?? 0.0,
        xanhSmRate: (storeInfo['xanhSmRate'] as num?)?.toDouble() ?? 0.0,
      );
      final result =
      await PosPrinterService.instance.printWithProfile(tempProfile, bill);
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      if (result.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Row(children: [
            const Icon(Icons.print_rounded, color: Colors.white, size: 16),
            const SizedBox(width: 8),
            Text('In bill ${order.orderCode} thành công'),
          ]),
          backgroundColor: const Color(0xFF0EA5E9),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 2),
        ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Lỗi in: ${result.errorMessage}'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ));
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Lỗi: $e'),
        backgroundColor: Colors.red,
        behavior: SnackBarBehavior.floating,
      ));
    }
  }
}

// ═══════════════════════════════════════════════════════════════
// DELETE PASSWORD DIALOG
// ═══════════════════════════════════════════════════════════════

class _DeletePasswordDialog extends StatefulWidget {
  /// Phase #26 — generic: nhận title/subtitle/warning/confirmLabel để
  /// tái sử dụng cho cả "Xóa đơn hàng" và "Xóa lần nhập kho".
  final String title;
  final String subtitle;
  final String warning;
  final String confirmLabel;

  const _DeletePasswordDialog({
    this.title = 'Xóa đơn hàng',
    required this.subtitle,
    this.warning = 'Hành động này không thể hoàn tác.\n'
        'Đơn hàng sẽ bị xóa vĩnh viễn khỏi hệ thống.',
    this.confirmLabel = 'Xóa vĩnh viễn',
  });

  @override
  State<_DeletePasswordDialog> createState() => _DeletePasswordDialogState();
}

class _DeletePasswordDialogState extends State<_DeletePasswordDialog> {
  final _ctrl    = TextEditingController();
  bool  _obscure = true;
  String? _error;

  @override
  void dispose() { _ctrl.dispose(); super.dispose(); }

  void _confirm() {
    final pass = _ctrl.text.trim();
    if (pass.isEmpty) {
      setState(() => _error = 'Vui lòng nhập mật khẩu');
      return;
    }
    Navigator.pop(context, pass);   // trả về passcode, để backend validate
  }

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final cs      = Theme.of(context).colorScheme;
    final txtPri  = isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec  = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final border  = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final bg      = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return AlertDialog(
      backgroundColor: surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
      actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.delete_forever_rounded, color: Colors.red, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.title,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: txtPri)),
          Text(widget.subtitle,
              style: TextStyle(fontSize: 12, color: txtSec, fontWeight: FontWeight.w500)),
        ])),
      ]),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const SizedBox(height: 4),
        // Warning box
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.06),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.withOpacity(0.2)),
          ),
          child: Row(children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(
              widget.warning,
              style: TextStyle(fontSize: 12, color: Colors.red.shade700, height: 1.4),
            )),
          ]),
        ),
        const SizedBox(height: 16),
        // Password field
        TextField(
          controller: _ctrl,
          obscureText: _obscure,
          autofocus: true,
          keyboardType: TextInputType.number,
          // Phase #29.1 — chỉ số (0-9), max 6 ký tự.
          // FilteringTextInputFormatter.digitsOnly chặn cả paste chữ.
          // LengthLimitingTextInputFormatter(6) chặn cả gõ lẫn paste vượt 6.
          maxLength: 6,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(6),
          ],
          style: TextStyle(fontSize: 16, color: txtPri, letterSpacing: 6, fontWeight: FontWeight.w700),
          onSubmitted: (_) => _confirm(),
          decoration: InputDecoration(
            counterText: '',  // ẩn counter "0/6" mặc định
            labelText: 'Mật khẩu xác nhận',
            hintText: '· · · · · ·',
            hintStyle: TextStyle(letterSpacing: 6, color: txtSec.withOpacity(0.4), fontWeight: FontWeight.w400),
            prefixIcon: Icon(Icons.lock_outline_rounded, size: 18,
                color: _error != null ? Colors.red : txtSec),
            suffixIcon: IconButton(
              icon: Icon(
                  _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                  size: 18, color: txtSec),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
            errorText: _error,
            filled: true,
            fillColor: bg,
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: border)),
            enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(color: _error != null ? Colors.red : border)),
            focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide(
                    color: _error != null ? Colors.red : cs.primary, width: 1.5)),
            errorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red)),
            focusedErrorBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Colors.red, width: 1.5)),
            labelStyle: TextStyle(fontSize: 13, color: txtSec),
          ),
          onChanged: (_) { if (_error != null) setState(() => _error = null); },
        ),
        const SizedBox(height: 8),
      ]),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: Text('Hủy', style: TextStyle(color: txtSec)),
        ),
        FilledButton.icon(
          onPressed: _confirm,
          icon: const Icon(Icons.delete_forever_rounded, size: 16),
          label: Text(widget.confirmLabel,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// EXPORT ICON BUTTON + BOTTOM SHEET
// ═══════════════════════════════════════════════════════════════

class _ExportIconButton extends StatelessWidget {
  final bool isDark;
  final Color surfaceColor, borderColor;
  final PosShiftModel? selectedShift;

  const _ExportIconButton({
    required this.isDark, required this.surfaceColor,
    required this.borderColor, required this.selectedShift,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (_) => _ExportSheet(
          isDark: isDark, surfaceColor: surfaceColor, borderColor: borderColor,
          selectedShift: selectedShift,
        ),
      ),
      child: Container(
        width: 36, height: 36,
        decoration: BoxDecoration(
          color: const Color(0xFF14B8A6).withOpacity(0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0xFF14B8A6).withOpacity(0.3)),
        ),
        child: const Icon(Icons.send_outlined, size: 16, color: Color(0xFF14B8A6)),
      ),
    );
  }
}

class _ExportSheet extends StatefulWidget {
  final bool isDark;
  final Color surfaceColor, borderColor;
  final PosShiftModel? selectedShift;

  const _ExportSheet({
    required this.isDark,
    required this.surfaceColor,
    required this.borderColor,
    required this.selectedShift,
  });

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  bool _loading = false;

  // Chỉ kiểm tra cho ca đang chọn
  bool get _canExportCurrentShift =>
      widget.selectedShift != null && !widget.selectedShift!.isOpen;

  Future<void> _export({int? shiftId, String? from, String? to}) async {
    setState(() => _loading = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      if (shiftId != null) {
        // Kiểm tra ca chưa đóng
        if (widget.selectedShift?.isOpen == true) {
          messenger.showSnackBar(
            SnackBar(
              content: const Text('Không thể export báo cáo vì ca này chưa đóng'),
              backgroundColor: Colors.orange,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
          return;
        }

        await PosService.instance.downloadShiftReport(shiftId, context);
      } else {
        // Export theo khoảng thời gian
        await PosService.instance.downloadRangeReport(
          from: from!,
          to: to!,
          context: context,
        );
      }
    } catch (e) {
      if (!mounted) return;
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: Text('Lỗi: $e'),
          backgroundColor: Colors.red,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pickRange() async {
    if (!mounted) return;
    Navigator.pop(context);   // Đóng bottom sheet trước khi mở dialog chọn ngày

    final result = await showDialog<(DateTime, DateTime)?>(
      context: context,
      barrierDismissible: true,
      builder: (_) => _DateRangePickerDialog(
        isDark: widget.isDark,
        surfaceColor: widget.surfaceColor,
        accentColor: Theme.of(context).colorScheme.primary,
      ),
    );

    if (result != null) {
      final (from, to) = result;
      final f = '${from.year}-${from.month.toString().padLeft(2, '0')}-${from.day.toString().padLeft(2, '0')}';
      final t = '${to.year}-${to.month.toString().padLeft(2, '0')}-${to.day.toString().padLeft(2, '0')}';

      await _export(from: f, to: t);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final txtPri = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec = widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final s = widget.selectedShift;
    const teal = Color(0xFF14B8A6);

    return Container(
      decoration: BoxDecoration(
        color: widget.surfaceColor,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).padding.bottom + 36),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(width: 36, height: 4, decoration: BoxDecoration(color: txtSec.withOpacity(0.3), borderRadius: BorderRadius.circular(2))),
          ),
          const SizedBox(height: 20),

          Row(children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: teal.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
              child: const Icon(Icons.telegram, color: teal, size: 22),
            ),
            const SizedBox(width: 14),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Gửi báo cáo Telegram', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: txtPri)),
                Text('Báo cáo Excel sẽ gửi vào nhóm Telegram', style: TextStyle(fontSize: 12, color: txtSec)),
              ],
            ),
          ]),

          const SizedBox(height: 24),

          // Nút 1: Gửi ca đang chọn (chỉ disable khi ca chưa đóng)
          _ExportOption(
            icon: Icons.receipt_long_outlined,
            title: 'Gửi ca đang chọn',
            subtitle: s != null ? 'Ca #${s.id} · ${s.staffName} · ${s.shiftDate}' : 'Chưa chọn ca nào',
            color: teal,
            enabled: _canExportCurrentShift && !_loading,
            isDark: widget.isDark,
            onTap: () => _export(shiftId: s!.id),
          ),

          const SizedBox(height: 14),

          // Nút 2: Gửi theo khoảng ngày (luôn bật)
          // _ExportOption(
          //   icon: Icons.date_range_outlined,
          //   title: 'Gửi theo khoảng ngày',
          //   subtitle: 'Chọn ngày bắt đầu và kết thúc',
          //   color: const Color(0xFFF97316),
          //   enabled: !_loading,
          //   isDark: widget.isDark,
          //   onTap: _pickRange,
          // ),

          if (_loading)
            const Padding(
              padding: EdgeInsets.only(top: 20),
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: teal)),
                    SizedBox(width: 12),
                    Text('Đang xử lý...', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
            ),

          // Hướng dẫn khi ca chưa đóng
          if (s != null && s.isOpen)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                '• Ca này đang mở (Live). Vui lòng đóng ca trước khi export báo cáo ca.',
                style: TextStyle(fontSize: 12.5, color: Colors.orange.shade700, fontStyle: FontStyle.italic),
              ),
            ),
        ],
      ),
    );
  }
}

class _ExportOption extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final Color color;
  final bool enabled, isDark;
  final VoidCallback onTap;

  const _ExportOption({
    required this.icon, required this.title, required this.subtitle,
    required this.color, required this.enabled, required this.isDark, required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final txtPri = isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final bg     = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: enabled ? color.withOpacity(isDark ? 0.08 : 0.05) : bg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: enabled ? color.withOpacity(0.3) : txtSec.withOpacity(0.15), width: 1.5),
        ),
        child: Row(children: [
          Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
              color: enabled ? color.withOpacity(0.12) : txtSec.withOpacity(0.06),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: enabled ? color : txtSec, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: enabled ? txtPri : txtSec)),
            const SizedBox(height: 2),
            Text(subtitle, style: TextStyle(fontSize: 12, color: txtSec)),
          ])),
          Icon(Icons.chevron_right_rounded, color: enabled ? color : txtSec.withOpacity(0.3), size: 20),
        ]),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// TAB 2 — Nhập kho
// ═══════════════════════════════════════════════════════════════

class _StockImportHistoryTab extends StatefulWidget {
  final bool isDark;
  final Color surfaceColor, borderColor;
  const _StockImportHistoryTab({required this.isDark, required this.surfaceColor, required this.borderColor});
  @override
  State<_StockImportHistoryTab> createState() => _StockImportHistoryTabState();
}

class _StockImportHistoryTabState extends State<_StockImportHistoryTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  List<Map<String, dynamic>> _records = [];
  bool _loading = true;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await PosService.instance.getStockImportHistory();
      if (mounted) setState(() => _records = list);
    } catch (_) {
    } finally { if (mounted) setState(() => _loading = false); }
  }

  String _fmtDT(dynamic ts) {
    if (ts == null) return '—';
    final ms = (ts as num).toInt();  // đã là ms, không nhân thêm
    return DateFormat('HH:mm  dd/MM/yyyy').format(DateTime.fromMillisecondsSinceEpoch(ms));
  }

  String _fmt(double v) => v.toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '');

  /// Phase 6.2 + #26 — Xóa 1 batch nhập kho (tất cả NL cùng importedAt).
  /// Phase #26: dùng _DeletePasswordDialog giống xóa đơn hàng → bắt nhập
  /// passcode xác nhận. BE validate passcode, khớp rồi mới xóa.
  Future<void> _deleteBatch(dynamic importedAt, int batchIndex) async {
    final passcode = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DeletePasswordDialog(
        title: 'Xóa lần nhập kho',
        subtitle: 'Lần nhập #$batchIndex',
        warning: 'Lần nhập này sẽ bị xóa khỏi ca.\n'
            'Số liệu tồn/báo cáo sẽ tự động tính lại.\n'
            'Thao tác này KHÔNG thể hoàn tác.',
        confirmLabel: 'Xóa vĩnh viễn',
      ),
    );
    if (passcode == null || !mounted) return;

    final messenger = ScaffoldMessenger.of(context);
    try {
      final at = importedAt is int ? importedAt : (importedAt as num).toInt();
      final removed = await PosService.instance.deleteStockImportBatch(at, passcode);
      if (!mounted) return;
      // Phase #28 — phân biệt rõ removed=0 (batch đã bị xóa trước đó / không
      // tìm thấy) với removed>0 (xóa thật). Trước đây toast xanh cho cả 2 case
      // gây hiểu lầm "xóa được mà không cần passcode đúng".
      if (removed <= 0) {
        messenger.showSnackBar(SnackBar(
          content: const Text(
              'Không có mục nào bị xóa. Lần nhập này có thể đã được xóa trước đó.'),
          backgroundColor: const Color(0xFFF59E0B),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      } else {
        messenger.showSnackBar(SnackBar(
          content: Text('Đã xóa $removed mục khỏi lần nhập.'),
          backgroundColor: const Color(0xFF10B981),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(SnackBar(
        content: Text(e.toString().replaceFirst('Exception: ', '')),
        backgroundColor: Colors.orange,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final cs     = Theme.of(context).colorScheme;
    final txtSec = widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final txtPri = widget.isDark ? Colors.white : const Color(0xFF0F172A);

    if (_loading) return Center(child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary));
    if (_records.isEmpty) return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: cs.primary.withOpacity(0.06), shape: BoxShape.circle),
          child: Icon(Icons.inventory_2_outlined, size: 40, color: cs.primary.withOpacity(0.4))),
      const SizedBox(height: 16),
      Text('Chưa có lịch sử nhập kho', style: TextStyle(color: txtSec, fontSize: 14, fontWeight: FontWeight.w500)),
    ]));

    return RefreshIndicator(
      onRefresh: _load, color: cs.primary,
      child: ListView.builder(
        padding: EdgeInsets.fromLTRB(16, 14, 16, MediaQuery.of(context).padding.bottom + 14),
        itemCount: _records.length,
        itemBuilder: (_, i) {
          final r         = _records[i];
          final items     = r['items'] as List<dynamic>? ?? [];
          final note      = r['note'] as String?;
          final staffName = r['staffName'] as String? ?? '—';
          final importedAt = r['importedAt'];

          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: widget.surfaceColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: widget.borderColor),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
                child: Row(children: [
                  Container(padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: cs.primary.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                      child: Icon(Icons.inventory_2_outlined, size: 16, color: cs.primary)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(staffName, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: txtPri)),
                    const SizedBox(height: 2),
                    Row(children: [
                      Icon(Icons.schedule_outlined, size: 11, color: txtSec),
                      const SizedBox(width: 4),
                      Text(_fmtDT(importedAt), style: TextStyle(fontSize: 11, color: txtSec)),
                    ]),
                  ])),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: cs.primary.withOpacity(0.08), borderRadius: BorderRadius.circular(20)),
                    child: Text('${items.length} loại', style: TextStyle(fontSize: 11, color: cs.primary, fontWeight: FontWeight.w700)),
                  ),
                  // Phase 6.2 — nút xóa cả batch
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => _deleteBatch(importedAt, r['batchIndex'] as int? ?? (i + 1)),
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    color: const Color(0xFFEF4444),
                    tooltip: 'Xóa lần nhập này',
                    padding: const EdgeInsets.all(4),
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  ),
                ]),
              ),
              Divider(height: 1, color: widget.borderColor, indent: 14, endIndent: 14),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                child: Wrap(spacing: 6, runSpacing: 6,
                  children: items.map((item) {
                    final m    = item as Map<String, dynamic>;
                    final name = m['ingredientName'] as String? ?? '?';
                    final qty  = (m['packQty'] as num?)?.toDouble() ?? 0;
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: widget.isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: widget.borderColor),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Text(name, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: txtPri)),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(color: const Color(0xFF10B981).withOpacity(0.12), borderRadius: BorderRadius.circular(4)),
                          child: Text('+${_fmt(qty)}', style: const TextStyle(fontSize: 11, color: Color(0xFF10B981), fontWeight: FontWeight.w700)),
                        ),
                      ]),
                    );
                  }).toList(),
                ),
              ),
              if (note != null && note.isNotEmpty) ...[
                Divider(height: 1, color: widget.borderColor, indent: 14, endIndent: 14),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.notes_rounded, size: 13, color: txtSec),
                    const SizedBox(width: 6),
                    Expanded(child: Text(note, style: TextStyle(fontSize: 12, color: txtSec, fontStyle: FontStyle.italic))),
                  ]),
                ),
              ] else const SizedBox(height: 4),
            ]),
          );
        },
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// All-Orders Table (store cầu nối xuất hóa đơn) — bảng + infinity scroll
// ═══════════════════════════════════════════════════════════════

class _AllOrdersTable extends StatefulWidget {
  final bool isDark;
  final Color surfaceColor, borderColor, bgColor;
  final String Function(double) formatMoney;
  final String Function(int)    formatDate;
  final void Function(PosOrderModel) onTapOrder;

  const _AllOrdersTable({
    required this.isDark,
    required this.surfaceColor,
    required this.borderColor,
    required this.bgColor,
    required this.formatMoney,
    required this.formatDate,
    required this.onTapOrder,
  });

  @override
  State<_AllOrdersTable> createState() => _AllOrdersTableState();
}

class _AllOrdersTableState extends State<_AllOrdersTable> {
  static const int _pageSize = 30;
  final ScrollController _sc = ScrollController();
  final List<PosOrderModel> _orders = [];
  int  _page        = 0;
  bool _hasMore     = true;
  bool _loading     = false;   // nạp trang đầu / refresh
  bool _loadingMore = false;   // nạp thêm khi scroll

  @override
  void initState() {
    super.initState();
    _sc.addListener(_onScroll);
    _loadFirst();
  }

  @override
  void dispose() { _sc.removeListener(_onScroll); _sc.dispose(); super.dispose(); }

  void _onScroll() {
    if (!_hasMore || _loadingMore || _loading) return;
    if (_sc.position.pixels >= _sc.position.maxScrollExtent - 320) _loadMore();
  }

  Future<void> _loadFirst() async {
    setState(() { _loading = true; });
    try {
      final r = await PosService.instance.getOrdersPage(0, _pageSize);
      if (!mounted) return;
      setState(() {
        _orders..clear()..addAll(r.orders);
        _hasMore = r.hasMore;
        _page    = 0;
      });
    } catch (_) {} finally { if (mounted) setState(() => _loading = false); }
  }

  Future<void> _loadMore() async {
    setState(() => _loadingMore = true);
    try {
      final next = _page + 1;
      final r = await PosService.instance.getOrdersPage(next, _pageSize);
      if (!mounted) return;
      setState(() {
        _orders.addAll(r.orders);
        _hasMore = r.hasMore;
        _page    = next;
      });
    } catch (_) {} finally { if (mounted) setState(() => _loadingMore = false); }
  }

  TextStyle _h(Color c) => TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c, letterSpacing: 0.3);

  @override
  Widget build(BuildContext context) {
    final cs            = Theme.of(context).colorScheme;
    final textPrimary   = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Container(
      color: widget.bgColor,
      child: Column(children: [
        // Header bảng
        Container(
          color: widget.surfaceColor,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(children: [
            Expanded(flex: 4, child: Text('Mã đơn', style: _h(textSecondary))),
            Expanded(flex: 4, child: Text('Thời gian', style: _h(textSecondary))),
            Expanded(flex: 3, child: Text('Tổng tiền', textAlign: TextAlign.right, style: _h(textSecondary))),
            Expanded(flex: 2, child: Text('T.Toán', textAlign: TextAlign.right, style: _h(textSecondary))),
          ]),
        ),
        Divider(height: 1, color: widget.borderColor),
        Expanded(
          child: _loading
              ? Center(child: CircularProgressIndicator(strokeWidth: 2, color: cs.primary))
              : _orders.isEmpty
              ? _EmptyHint(icon: Icons.receipt_long_outlined, message: 'Chưa có đơn nào', isDark: widget.isDark)
              : RefreshIndicator(
            onRefresh: _loadFirst,
            child: ListView.builder(
              controller: _sc,
              padding: EdgeInsets.only(bottom: MediaQuery.of(context).padding.bottom + 12),
              itemCount: _orders.length + (_hasMore ? 1 : 0),
              itemBuilder: (_, i) {
                if (i >= _orders.length) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2))),
                  );
                }
                final o      = _orders[i];
                final isCash = o.paymentMethod == 'CASH';
                return InkWell(
                  onTap: () => widget.onTapOrder(o),
                  child: Container(
                    decoration: BoxDecoration(
                      color: i.isEven
                          ? Colors.transparent
                          : (widget.isDark ? Colors.white.withOpacity(0.02) : Colors.black.withOpacity(0.015)),
                      border: Border(bottom: BorderSide(color: widget.borderColor.withOpacity(0.5))),
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    child: Row(children: [
                      Expanded(flex: 4, child: Text(o.orderCode,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: textPrimary),
                          overflow: TextOverflow.ellipsis)),
                      Expanded(flex: 4, child: Text(widget.formatDate(o.createdAt),
                          style: TextStyle(fontSize: 11, color: textSecondary))),
                      Expanded(flex: 3, child: Text('${widget.formatMoney(o.finalAmount)}đ',
                          textAlign: TextAlign.right,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.primary))),
                      Expanded(flex: 2, child: Text(isCash ? 'Tiền mặt' : 'CK',
                          textAlign: TextAlign.right,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                              color: isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6)))),
                    ]),
                  ),
                );
              },
            ),
          ),
        ),
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// Order Tile
// ═══════════════════════════════════════════════════════════════

class _OrderTile extends StatelessWidget {
  final PosOrderModel order;
  final String Function(double) formatMoney;
  final String Function(int) formatDate;
  final VoidCallback onTap;
  final VoidCallback onDelete;
  final VoidCallback onTogglePayment;
  final VoidCallback? onSync;   // 2026-11-20: store nguồn (vd 6) → nút đồng bộ HĐ
  final bool isDark;
  final Color surfaceColor, borderColor;

  const _OrderTile({
    required this.order, required this.formatMoney, required this.formatDate,
    required this.onTap, required this.onDelete, required this.onTogglePayment,
    this.onSync,
    required this.isDark, required this.surfaceColor, required this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final cs     = Theme.of(context).colorScheme;
    final c      = _D.srcColor(order.orderSource);
    final txtPri = isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final isCash = order.paymentMethod == 'CASH';

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor),
        ),
        child: Row(children: [
          // Source icon
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(10)),
            child: Center(child: Text(_D.srcLabel(order.orderSource)[0],
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c))),
          ),
          const SizedBox(width: 12),

          // Info
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Text(order.orderCode, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: txtPri)),
              const SizedBox(width: 7),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: c.withOpacity(0.12), borderRadius: BorderRadius.circular(6)),
                child: Text(_D.srcLabel(order.orderSource),
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c)),
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.fastfood_outlined, size: 11, color: txtSec), const SizedBox(width: 4),
              Text('${order.items.length} món', style: TextStyle(fontSize: 11, color: txtSec)),
              const SizedBox(width: 10),
              Icon(Icons.schedule_outlined, size: 11, color: txtSec), const SizedBox(width: 4),
              Text(formatDate(order.createdAt), style: TextStyle(fontSize: 11, color: txtSec)),
            ]),
          ])),

          // Amount + payment + delete
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            // ── Đơn App: hiển thị giá gốc gạch ngang + phí + tiền cuối ──
            if (order.isAppOrder) ...[
              // Giá gốc (gạch ngang)
              Text(
                '${formatMoney(order.totalAmount)}đ',
                style: TextStyle(
                  fontSize: 12,
                  color: txtSec,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: txtSec,
                ),
              ),
              // Phí sàn màu đỏ
              Text(
                '-${formatMoney(order.platformFeeAmount)}đ phí sàn',
                style: TextStyle(
                  fontSize: 10,
                  color: Colors.red.shade400,
                  fontWeight: FontWeight.w600,
                ),
              ),
              // Tiền cuối (thực nhận)
              Text(
                '${formatMoney(order.finalAmount)}đ',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: cs.primary,
                ),
              ),
            ] else ...[
              // Đơn offline: giữ nguyên
              Text(
                '${formatMoney(order.finalAmount)}đ',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                  color: cs.primary,
                ),
              ),
            ],
            const SizedBox(height: 4),
            Row(mainAxisSize: MainAxisSize.min, children: [
              // Payment badge
              GestureDetector(
                onTap: onTogglePayment,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: (isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6)).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: (isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6)).withOpacity(0.25),
                    ),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(isCash ? Icons.payments_outlined : Icons.account_balance_outlined,
                        size: 10, color: isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6)),
                    const SizedBox(width: 3),
                    Text(isCash ? 'Tiền mặt' : 'CK',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                            color: isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6))),
                  ]),
                ),
              ),
              const SizedBox(width: 6),
              // Nút đồng bộ sang hóa đơn (chỉ store nguồn, vd store 6).
              // 4 trạng thái theo PosOrderModel.syncButtonState:
              //   idle    → "Sync HĐ"            (tím, bấm → mở modal)
              //   pending → "Đang phát hành"     (vàng, disabled, không mở modal)
              //   issued  → "HĐ <số hóa đơn>"    (xám, disabled, không mở modal)
              //   error   → "HĐ lỗi — thử lại"   (đỏ, bấm → mở modal retry)
              if (onSync != null) ...[
                _SyncInvoiceChip(
                  state:   order.syncButtonState,
                  invoiceNo: order.eInvoiceNo,
                  onTap:   onSync!,
                ),
                const SizedBox(width: 6),
              ],
              // Delete button
              GestureDetector(
                onTap: onDelete,
                child: Container(
                  width: 26, height: 26,
                  decoration: BoxDecoration(
                    color: Colors.red.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(7),
                    border: Border.all(color: Colors.red.withOpacity(0.2)),
                  ),
                  child: const Icon(Icons.delete_outline_rounded, size: 14, color: Colors.red),
                ),
              ),
            ]),
          ]),
        ]),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// SYNC INVOICE CHIP — 4 trạng thái cho nút Sync HĐ
// ═══════════════════════════════════════════════════════════════
//
// idle    → "Sync HĐ"          (tím, bấm mở modal đồng bộ)
// pending → "Đang phát hành"   (vàng, disabled, không mở modal)
// issued  → "HĐ <số>"          (xám, disabled, không mở modal)
// error   → "HĐ lỗi — thử lại" (đỏ, bấm mở modal retry)
//
// Dùng ở _OrderTile, chỉ hiển thị khi onSync != null (user có quyền sync).

class _SyncInvoiceChip extends StatelessWidget {
  final PosSyncButtonState state;
  final String? invoiceNo;
  final VoidCallback onTap;
  const _SyncInvoiceChip({
    required this.state,
    required this.invoiceNo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (Color fg, IconData icon, String label, bool clickable) = switch (state) {
      PosSyncButtonState.issued => (
      const Color(0xFF64748B),
      Icons.check_circle_outline_rounded,
      'HĐ ${invoiceNo ?? '-'}',
      false,
      ),
      PosSyncButtonState.pending => (
      const Color(0xFFD97706),
      Icons.hourglass_bottom_rounded,
      'Đang phát hành',
      false,
      ),
      PosSyncButtonState.error => (
      const Color(0xFFDC2626),
      Icons.error_outline_rounded,
      'HĐ lỗi — thử lại',
      true,
      ),
      PosSyncButtonState.idle => (
      const Color(0xFF6366F1),
      Icons.sync_rounded,
      'Sync HĐ',
      true,
      ),
    };

    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
      decoration: BoxDecoration(
        color:        fg.withOpacity(0.10),
        borderRadius: BorderRadius.circular(7),
        border:       Border.all(color: fg.withOpacity(0.25)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 13, color: fg),
        const SizedBox(width: 3),
        Text(label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
      ]),
    );

    // Pending / issued: không gắn GestureDetector → bấm cũng không ra modal.
    return clickable ? GestureDetector(onTap: onTap, child: chip) : chip;
  }
}

// ═══════════════════════════════════════════════════════════════
// Order Detail Sheet — UPDATED: 85% height + addon display
// ═══════════════════════════════════════════════════════════════

class _OrderDetailSheet extends StatelessWidget {
  final PosOrderModel order;
  final String Function(double) formatMoney;
  final String Function(int) formatDate;
  final bool isDark;
  final Color surfaceColor, borderColor;
  final VoidCallback onDelete;
  final VoidCallback onPrint;

  const _OrderDetailSheet({
    required this.order, required this.formatMoney, required this.formatDate,
    required this.isDark, required this.surfaceColor, required this.borderColor,
    required this.onDelete,
    required this.onPrint,
  });

  @override
  Widget build(BuildContext context) {
    final cs     = Theme.of(context).colorScheme;
    final txtPri = isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final c      = _D.srcColor(order.orderSource);
    final isCash = order.paymentMethod == 'CASH';
    final screenHeight = MediaQuery.of(context).size.height;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Container(
      height: screenHeight * 0.85,  // ← 85% chiều cao màn hình
      decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
      child: Column(children: [
        // ══ Handle bar ══
        Container(
          margin: const EdgeInsets.symmetric(vertical: 12),
          width: 36,
          height: 4,
          decoration: BoxDecoration(
            color: txtSec.withOpacity(0.3),
            borderRadius: BorderRadius.circular(2),
          ),
        ),

        // ══ Header (fixed) ══
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Column(children: [
            Row(children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: c.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _D.srcLabel(order.orderSource)[0],
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(order.orderCode,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: txtPri)),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: c.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(_D.srcLabel(order.orderSource),
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c)),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: (isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6))
                          .withOpacity(0.1),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(isCash ? 'Tiền mặt' : 'Chuyển khoản',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: isCash ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
                        )),
                  ),
                ]),
              ])),

              // Print button
              IconButton(
                onPressed: onPrint,
                icon: const Icon(Icons.print_rounded, color: Color(0xFF0EA5E9), size: 20),
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF0EA5E9).withOpacity(0.08),
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(34, 34),
                ),
                tooltip: 'In bill',
              ),
              const SizedBox(width: 4),
              // Delete button
              IconButton(
                onPressed: onDelete,
                icon: const Icon(Icons.delete_forever_rounded, color: Colors.red, size: 20),
                style: IconButton.styleFrom(
                  backgroundColor: Colors.red.withOpacity(0.08),
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(34, 34),
                ),
                tooltip: 'Xóa đơn hàng',
              ),
              const SizedBox(width: 4),
              // Close button
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: txtSec),
                style: IconButton.styleFrom(
                  backgroundColor: txtSec.withOpacity(0.08),
                  padding: const EdgeInsets.all(6),
                  minimumSize: const Size(32, 32),
                ),
              ),
            ]),
            if ((order.orderSource == 'SHOPEE_FOOD'
                || order.orderSource == 'GRAB_FOOD'
                || order.orderSource == 'XANH_SM') &&
                order.appOrderCode != null && order.appOrderCode!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: _D.srcColor(order.orderSource).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: _D.srcColor(order.orderSource).withOpacity(0.3)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.tag_rounded, size: 10,
                        color: _D.srcColor(order.orderSource)),
                    const SizedBox(width: 3),
                    Text(order.appOrderCode!,
                        style: TextStyle(
                          fontSize: 11, fontWeight: FontWeight.w700,
                          color: _D.srcColor(order.orderSource),
                          letterSpacing: 0.5,
                        )),
                  ]),
                ),
              ]),
            ],
            const SizedBox(height: 4),
            Row(children: [
              Icon(Icons.schedule_outlined, size: 12, color: txtSec),
              const SizedBox(width: 5),
              Text(formatDate(order.createdAt), style: TextStyle(fontSize: 12, color: txtSec)),
            ]),
            const SizedBox(height: 16),
            Divider(color: borderColor, height: 1),
          ]),
        ),

        // ══ Scrollable content ══
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(children: [
              // Items list
              ...order.items.map((item) => _buildOrderItem(
                item: item,
                formatMoney: formatMoney,
                cs: cs,
                txtPri: txtPri,
                txtSec: txtSec,
                borderColor: borderColor,
              )),
              const SizedBox(height: 12),
            ]),
          ),
        ),

        // ══ Footer (fixed) ══
        Container(
          padding: EdgeInsets.fromLTRB(20, 14, 20, bottomPadding + 20),
          decoration: BoxDecoration(
            color: surfaceColor,
            border: Border(top: BorderSide(color: borderColor)),
          ),
          child: Column(children: [
            // ── Tạm tính ────────────────────────────────────────────
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Tạm tính', style: TextStyle(fontSize: 13, color: txtSec)),
              Text(
                '${formatMoney(order.items.fold(0.0, (s, i) => s + calculateItemSubtotal(i)))}đ',
                style: TextStyle(fontSize: 13, color: txtSec, fontWeight: FontWeight.w600),
              ),
            ]),
            // ── Giảm giá App (nếu có) ───────────────────────────────
            if (order.isAppOrder && order.discountAmount > 0) ...[
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  Icon(Icons.local_offer_rounded, size: 13,
                      color: _D.srcColor(order.orderSource)),
                  const SizedBox(width: 5),
                  Text('Khuyến mãi',
                      style: TextStyle(fontSize: 13,
                          color: _D.srcColor(order.orderSource),
                          fontWeight: FontWeight.w600)),
                ]),
                Text('-${formatMoney(order.discountAmount)}đ',
                    style: TextStyle(fontSize: 13,
                        color: _D.srcColor(order.orderSource),
                        fontWeight: FontWeight.w700)),
              ]),
            ],

// ── Giảm giá Offline (loyalty/manual) ───────────────────
// 2026-12-30 (Phase #6) — hiển thị giảm = tạm tính − tổng cộng − e-voucher
// (đã gồm cả phần làm tròn lên nghìn) để: tạm tính − giảm = tổng cộng KHỚP
// tuyệt đối với số khách trả, không còn lệch (vd 47.689 → 47.000).
            if (!order.isAppOrder &&
                (order.totalAmount - order.finalAmount - order.eVoucherDiscountAmount) > 0) ...[
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Giảm giá',
                    style: TextStyle(fontSize: 13, color: Colors.blueAccent)),
                Text('-${formatMoney(order.totalAmount - order.finalAmount - order.eVoucherDiscountAmount)}đ',
                    style: const TextStyle(fontSize: 13,
                        color: Colors.blueAccent, fontWeight: FontWeight.w600)),
              ]),
            ],

// ── E-Voucher ────────────────────────────────────────────
            if (order.eVoucherDiscountAmount > 0) ...[
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  const Icon(Icons.confirmation_num_rounded,
                      size: 13, color: Color(0xFF0284C7)),
                  const SizedBox(width: 5),
                  const Text('E-Voucher',
                      style: TextStyle(fontSize: 13,
                          color: Color(0xFF0284C7), fontWeight: FontWeight.w600)),
                  if (order.eVoucherCode != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0284C7).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(order.eVoucherCode!,
                          style: const TextStyle(fontSize: 10,
                              color: Color(0xFF0284C7),
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.5)),
                    ),
                  ],
                ]),
                Text('-${formatMoney(order.eVoucherDiscountAmount)}đ',
                    style: const TextStyle(fontSize: 13,
                        color: Color(0xFF0284C7), fontWeight: FontWeight.w700)),
              ]),
            ],

// ── VAT (chỉ đơn offline) ───────────────────────────────
            if (!order.isAppOrder && order.totalVat > 0) ...[
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('VAT (đã bao gồm)',
                    style: TextStyle(fontSize: 13, color: Colors.orange)),
                Text('${formatMoney(order.totalVat)}đ',
                    style: const TextStyle(fontSize: 13,
                        color: Colors.orange, fontWeight: FontWeight.w600)),
              ]),
              ...() {
                final Map<int, double> breakdown = {};
                for (final item in order.items) {
                  if (item.vatPercent > 0 && item.vatAmount > 0) {
                    breakdown.update(item.vatPercent, (v) => v + item.vatAmount,
                        ifAbsent: () => item.vatAmount);
                  }
                }
                final sorted = breakdown.entries.toList()
                  ..sort((a, b) => a.key.compareTo(b.key));
                return sorted.map((e) => Padding(
                  padding: const EdgeInsets.only(top: 3, left: 12),
                  child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                    Text('• ${e.key}%',
                        style: const TextStyle(fontSize: 11, color: Colors.orange)),
                    Text('${formatMoney(e.value)}đ',
                        style: const TextStyle(fontSize: 11, color: Colors.orange)),
                  ]),
                ));
              }(),
            ],

// ── Phí sàn (chỉ đơn App) ───────────────────────────────
            if (order.isAppOrder && order.platformFeeAmount > 0) ...[
              const SizedBox(height: 6),
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Row(children: [
                  Text('Phí sàn', style: TextStyle(fontSize: 13, color: Colors.red.shade400)),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.red.withOpacity(0.2)),
                    ),
                    child: Text(
                      '${(order.platformRate * 100).toStringAsFixed(2)}%',
                      style: TextStyle(fontSize: 10,
                          fontWeight: FontWeight.w700, color: Colors.red.shade400),
                    ),
                  ),
                ]),
                Text('-${formatMoney(order.platformFeeAmount)}đ',
                    style: TextStyle(fontSize: 13,
                        color: Colors.red.shade400, fontWeight: FontWeight.w600)),
              ]),
            ],

            const SizedBox(height: 10),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 10),

            // ── Tổng cộng ────────────────────────────────────────────
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              Text('Tổng cộng',
                  style: TextStyle(fontSize: 15,
                      fontWeight: FontWeight.w700, color: cs.primary)),
              Text('${formatMoney(order.finalAmount)}đ',
                  style: TextStyle(fontSize: 18,
                      fontWeight: FontWeight.w800, color: cs.primary)),
            ]),
          ]),
        ),
      ]),
    );
  }

  // Trong _OrderDetailSheet class, sửa method _buildOrderItem và phần footer

  double calculateItemSubtotal(PosOrderItemModel item) {
    final isAppOrder = order.orderSource == 'SHOPEE_FOOD' ||
        order.orderSource == 'GRAB_FOOD' ||
        order.orderSource == 'XANH_SM';
    final isTakeAwayOrDineIn = order.orderSource == 'TAKE_AWAY' ||
        order.orderSource == 'DINE_IN';

    // Tính addon total
    double addonTotal = 0.0;
    for (final variant in item.selectedIngredients) {
      final variantGroupName = variant['variantGroupName'] as String? ?? '';
      final ingredients = variant['selectedIngredients'] as List<dynamic>? ?? [];
      final isAddonGroup = variantGroupName.toLowerCase().contains('món thêm') ||
          variantGroupName.toLowerCase().contains('addon');

      for (final ing in ingredients) {
        final ingMap = ing as Map<String, dynamic>;
        final addonPrice = (ingMap['addonPrice'] as num?)?.toDouble() ?? 0.0;
        final selectedCount = ingMap['selectedCount'] as int? ?? 1;

        if (isAddonGroup || addonPrice > 0) {
          addonTotal += addonPrice * selectedCount;
        }
      }
    }

    // Kiểm tra bán theo định lượng
    bool hasWeightBased = false;
    double totalWeightAmount = 0.0;

    for (final variant in item.selectedIngredients) {
      final ingredients = variant['selectedIngredients'] as List<dynamic>? ?? [];
      for (final ing in ingredients) {
        final ingMap = ing as Map<String, dynamic>;
        final unitWeights = ingMap['unitWeights'] as List<dynamic>?;
        if (unitWeights != null && unitWeights.isNotEmpty) {
          hasWeightBased = true;
          for (final w in unitWeights) {
            totalWeightAmount += (w as num).toDouble();
          }
        }
      }
    }

    if (isAppOrder) {
      return item.defaultPrice * item.quantity + addonTotal;
    } else if (isTakeAwayOrDineIn && hasWeightBased && totalWeightAmount > 0) {
      // Phase #39 — món bán theo định lượng: giá thực tế đã đc weight sheet
      //            tính = basePrice × actualWeight / defaultDeduct, lưu vào
      //            finalUnitPrice. Dùng finalUnitPrice × quantity (= actual paid).
      //            Công thức cũ `defaultPrice × totalWeight` sai ở chỗ thiếu
      //            chia cho defaultDeduct → ra 50.000 thay vì 100.000 cho 0.2kg.
      return item.finalUnitPrice * item.quantity + addonTotal;
    } else {
      return item.defaultPrice * item.quantity + addonTotal;
    }
  }

  Widget _buildOrderItem({
    required PosOrderItemModel item,
    required String Function(double) formatMoney,
    required ColorScheme cs,
    required Color txtPri,
    required Color txtSec,
    required Color borderColor,
  }) {
    final variantIngredients = <Map<String, dynamic>>[];
    final addons = <Map<String, dynamic>>[];

    for (final variant in item.selectedIngredients) {
      final variantGroupName = variant['variantGroupName'] as String? ?? '';
      final ingredients = variant['selectedIngredients'] as List<dynamic>? ?? [];
      final isAddonGroup = variantGroupName.toLowerCase().contains('món thêm') ||
          variantGroupName.toLowerCase().contains('addon');

      for (final ing in ingredients) {
        final ingMap = ing as Map<String, dynamic>;
        final ingredientName = ingMap['ingredientName'] as String? ?? '';
        final rawCount = ingMap['selectedCount'] as int? ?? 1;
        final addonPrice = (ingMap['addonPrice'] as num?)?.toDouble() ?? 0.0;
        final unitWeights = ingMap['unitWeights'] as List<dynamic>?;
        // Phase #17 — Nếu NL thuộc GROUP template (có comboInvoiceGroup non-blank
        // + comboInvoiceGroupQty > 1) → nhân selectedCount × overrideQty để hiển
        // thị TỔNG NL đúng. DB lưu per × orderQty (chưa × overrideQty).
        final comboInvGroup = ingMap['comboInvoiceGroup'] as String?;
        final comboInvQty   = ingMap['comboInvoiceGroupQty'] as int?;
        final int selectedCount = (comboInvGroup != null && comboInvGroup.isNotEmpty
            && comboInvQty != null && comboInvQty > 1)
            ? rawCount * comboInvQty
            : rawCount;

        double? totalWeight;
        if (unitWeights != null && unitWeights.isNotEmpty) {
          totalWeight = unitWeights.fold<double>(0.0, (s, w) => s + (w as num).toDouble());
        }

        if (isAddonGroup || addonPrice > 0) {
          addons.add({
            'name': ingredientName,
            'selectedCount': selectedCount,
            'addonPrice': addonPrice,
          });
        } else {
          variantIngredients.add({
            'name': ingredientName,
            'selectedCount': selectedCount,
            'totalWeight': totalWeight,
            'unitWeights': unitWeights,
          });
        }
      }
    }

    final bool isAppOrder = order.orderSource == 'SHOPEE_FOOD' ||
        order.orderSource == 'GRAB_FOOD' ||
        order.orderSource == 'XANH_SM';

    final bool isTakeAwayOrDineIn = order.orderSource == 'TAKE_AWAY' ||
        order.orderSource == 'DINE_IN';

    double? totalItemWeight;
    for (final ing in variantIngredients) {
      final w = ing['totalWeight'] as double?;
      if (w != null && w > 0) {
        totalItemWeight = (totalItemWeight ?? 0) + w;
      }
    }

    String? weightLabel;
    if (totalItemWeight != null && totalItemWeight > 0) {
      if (totalItemWeight >= 1) {
        final s = totalItemWeight.toStringAsFixed(3)
            .replaceAll(RegExp(r'0+$'), '')
            .replaceAll(RegExp(r'\.$'), '');
        weightLabel = '${s}kg';
      } else {
        weightLabel = '${(totalItemWeight * 1000).round()}g';
      }
    }

    final double defaultPrice = item.defaultPrice;
    final double basePrice = item.basePrice;
    final double finalUnit = item.finalUnitPrice;

    // ═══════════════════════════════════════════════════════════════
    // SỬA 1: Tính tạm tính cho món TAKE_AWAY/DINE_IN theo định lượng
    // ═══════════════════════════════════════════════════════════════

    // Kiểm tra có bán theo định lượng không (có unitWeights)
    bool hasWeightBased = false;
    double totalWeightAmount = 0.0;

    for (final ing in variantIngredients) {
      final weights = ing['unitWeights'] as List<dynamic>?;
      if (weights != null && weights.isNotEmpty) {
        hasWeightBased = true;
        // Tính tổng kg (đã có totalWeight ở trên hoặc tính lại)
        for (final w in weights) {
          totalWeightAmount += (w as num).toDouble();
        }
      }
    }

    // Tổng tiền addon của món — hiển thị RIÊNG, KHÔNG gộp vào giá món.
    // Tách rời để báo cáo doanh thu phân biệt được doanh thu món và doanh thu
    // addon (dòng phụ addon trong sheet Doanh Thu cũng dựa trên nguyên tắc này).
    final double addonTotal = addons.fold(
        0.0, (s, a) => s + (a['addonPrice'] as double) * (a['selectedCount'] as int));

    // Tạm tính RIÊNG của món (chưa gồm addon)
    double displayItemTotal;

    if (isAppOrder) {
      displayItemTotal = defaultPrice * item.quantity;
    } else if (isTakeAwayOrDineIn && hasWeightBased && totalWeightAmount > 0) {
      // Phase #39 — món bán theo định lượng: dùng finalUnitPrice (đã là tiền
      //            thực trả, weight sheet đã nhân weight/deduct). Công thức
      //            cũ `defaultPrice × totalWeight` thiếu / defaultDeduct nên
      //            ra 50.000 thay vì 100.000 cho 0.2kg (deduct chuẩn 0.5kg).
      displayItemTotal = item.finalUnitPrice * item.quantity;
    } else if (isTakeAwayOrDineIn && item.discountPercent > 0) {
      // TAKE_AWAY/DINE_IN có giảm giá
      displayItemTotal = defaultPrice * item.quantity;
    } else {
      // TAKE_AWAY/DINE_IN bán thường
      // Dùng basePrice (giá gốc), không bị ảnh hưởng bởi giảm giá
      displayItemTotal = item.basePrice * item.quantity;
    }

    // Giá hiển thị trên dòng món
    final double displayUnitPrice = isAppOrder
        ? defaultPrice
        : (isTakeAwayOrDineIn && hasWeightBased && totalWeightAmount > 0)
        ? defaultPrice  // Định lượng: hiển thị giá theo kg
        : (item.discountPercent > 0 ? defaultPrice : finalUnit);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

        // ── Dòng chính: tên | qty | tổng ──────────────────────
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 6, height: 6,
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
                color: cs.primary.withOpacity(0.6), shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),

          // Tên + giá chi tiết nếu có giảm %
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(item.productName,
                      style: TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 14, color: txtPri)),
                ),
                // Thêm badge "Theo kg" nếu bán định lượng
                if (isTakeAwayOrDineIn && hasWeightBased && totalWeightAmount > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0EA5E9).withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: const Color(0xFF0EA5E9).withOpacity(0.3)),
                    ),
                    child: const Text('Theo kg',
                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w700, color: Color(0xFF0EA5E9))),
                  ),
                ],
              ]),

              // Hiển thị gạch ngang + badge + giá sau giảm (chỉ offline có discount%)
              if (!isAppOrder && item.discountPercent > 0) ...[
                const SizedBox(height: 3),
                Row(children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Colors.red.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                    ),
                    child: Text(
                      '-${item.discountPercent}%',
                      style: const TextStyle(
                          fontSize: 10,
                          color: Colors.red,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Giá sau giảm ${formatMoney(finalUnit)}đ',
                    style: TextStyle(
                        fontSize: 12,
                        color: Colors.red.shade600,
                        fontWeight: FontWeight.w600),
                  ),
                ]),
              ],
            ]),
          ),

          // Số lượng / khối lượng
          // if (isTakeAwayOrDineIn && hasWeightBased && totalWeightAmount > 0) ...[
          //   // Hiển thị khối lượng
          //   Container(
          //     padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          //     decoration: BoxDecoration(
          //       color: txtSec.withOpacity(0.08),
          //       borderRadius: BorderRadius.circular(6),
          //     ),
          //     child: Text(weightLabel ?? '${totalWeightAmount.toStringAsFixed(2)}kg',
          //         style: TextStyle(
          //             color: txtSec, fontSize: 12, fontWeight: FontWeight.w600)),
          //   ),
          // ] else ...[
          //   // Hiển thị số lượng bình thường
          //   Container(
          //     padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          //     decoration: BoxDecoration(
          //       color: txtSec.withOpacity(0.08),
          //       borderRadius: BorderRadius.circular(6),
          //     ),
          //     child: Text('×${item.quantity}',
          //         style: TextStyle(
          //             color: txtSec, fontSize: 12, fontWeight: FontWeight.w600)),
          //   ),
          // ],

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: txtSec.withOpacity(0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text('×${item.quantity}',
                style: TextStyle(
                    color: txtSec, fontSize: 12, fontWeight: FontWeight.w600)),
          ),

          const SizedBox(width: 8),

          // Tổng tiền
          Text(
            '${formatMoney(displayItemTotal)}đ',
            style: TextStyle(
                fontSize: 14, fontWeight: FontWeight.w700, color: cs.primary),
          ),
        ]),

        // ── Nguyên liệu chính ────────────────────────────────
        if (variantIngredients.isNotEmpty) ...[
          const SizedBox(height: 8),
          ...variantIngredients.map((ing) {
            final weights = ing['unitWeights'] as List<dynamic>?;
            final hasWeights = weights != null && weights.isNotEmpty;

            return Padding(
              padding: const EdgeInsets.only(left: 16, bottom: 3),
              child: hasWeights
                  ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: weights.map((w) {
                  final kg = (w as num).toDouble();
                  final label = kg >= 1
                      ? '${kg.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '')}kg'
                      : '${(kg * 1000).round()}g';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Row(children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 5, vertical: 1),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0EA5E9).withOpacity(0.1),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(label,
                            style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF0EA5E9),
                                fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 8),
                      Text(ing['name'] as String,
                          style: TextStyle(fontSize: 12.5, color: txtSec)),
                    ]),
                  );
                }).toList(),
              )
                  : Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: txtSec.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('×${ing['selectedCount']}',
                      style: TextStyle(fontSize: 11, color: txtSec)),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(ing['name'] as String,
                    style: TextStyle(fontSize: 12.5, color: txtSec))),
              ]),
            );
          }),
        ],

        // ── Món thêm ─────────────────────────────────────────
        if (addons.isNotEmpty) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFFBBF24).withOpacity(isDark ? 0.08 : 0.05),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFFBBF24).withOpacity(0.25)),
            ),
            child: Column(children: [
              Row(children: [
                const Icon(Icons.add_circle_outline,
                    size: 13, color: Color(0xFFFBBF24)),
                const SizedBox(width: 6),
                Text('Addon (Món thêm)',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: isDark
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFFD97706),
                    )),
                const Spacer(),
                // Tổng tiền addon — TÍNH RIÊNG, không nằm trong giá món ở trên
                Text('${formatMoney(addonTotal)}đ',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: isDark
                          ? const Color(0xFFFBBF24)
                          : const Color(0xFFD97706),
                    )),
              ]),
              const SizedBox(height: 8),
              ...addons.map((a) {
                final total =
                    (a['addonPrice'] as double) * (a['selectedCount'] as int);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Row(children: [
                    Expanded(child: Text(a['name'] as String,
                        style: TextStyle(fontSize: 12.5, color: txtPri))),
                    Text(
                      '×${a['selectedCount']}   ${formatMoney(total)}đ',
                      style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFFFBBF24),
                          fontWeight: FontWeight.w600),
                    ),
                  ]),
                );
              }),
            ]),
          ),
        ],
      ]),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// Date Range Picker Dialog
// ═══════════════════════════════════════════════════════════════

class _DateRangePickerDialog extends StatefulWidget {
  final bool isDark;
  final Color surfaceColor, accentColor;
  const _DateRangePickerDialog({
    required this.isDark, required this.surfaceColor, required this.accentColor,
  });
  @override
  State<_DateRangePickerDialog> createState() => _DateRangePickerDialogState();
}

class _DateRangePickerDialogState extends State<_DateRangePickerDialog> {
  static const teal = Color(0xFF14B8A6);

  DateTime?  _from;
  DateTime?  _to;
  late DateTime _displayMonth;

  @override
  void initState() {
    super.initState();
    _displayMonth = DateTime(DateTime.now().year, DateTime.now().month);
    _from = DateTime.now().subtract(const Duration(days: 6));
    _to   = DateTime.now();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _inRange(DateTime d) {
    if (_from == null || _to == null) return false;
    final day = DateTime(d.year, d.month, d.day);
    final f   = DateTime(_from!.year, _from!.month, _from!.day);
    final t   = DateTime(_to!.year, _to!.month, _to!.day);
    return day.isAfter(f) && day.isBefore(t);
  }

  bool _isFrom(DateTime d)  => _from != null && _isSameDay(d, _from!);
  bool _isTo(DateTime d)    => _to   != null && _isSameDay(d, _to!);
  bool _isToday(DateTime d) => _isSameDay(d, DateTime.now());

  void _onTap(DateTime d) {
    final today = DateTime.now();
    if (d.isAfter(today)) return;
    setState(() {
      if (_from == null || (_from != null && _to != null)) {
        _from = d; _to = null;
      } else {
        if (d.isBefore(_from!)) { _to = _from; _from = d; }
        else                    { _to = d; }
      }
    });
  }

  String _fmtHeader(DateTime d) {
    const months = ['Tháng 1','Tháng 2','Tháng 3','Tháng 4','Tháng 5','Tháng 6',
      'Tháng 7','Tháng 8','Tháng 9','Tháng 10','Tháng 11','Tháng 12'];
    return '${months[d.month - 1]} ${d.year}';
  }

  String _fmtDisp(DateTime d) =>
      '${d.day.toString().padLeft(2,'0')}/${d.month.toString().padLeft(2,'0')}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final txtPri  = widget.isDark ? Colors.white : const Color(0xFF0F172A);
    final txtSec  = widget.isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final divider = widget.isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final days    = (_from != null && _to != null)
        ? _to!.difference(_from!).inDays + 1
        : null;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      backgroundColor: widget.surfaceColor,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(children: [
              Container(padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: teal.withOpacity(0.1), borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.date_range, color: teal, size: 18)),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Chọn khoảng ngày',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: txtPri)),
                Text(
                  (_from == null) ? 'Chọn ngày bắt đầu'
                      : (_to == null) ? 'Chọn ngày kết thúc'
                      : '${_fmtDisp(_from!)}  →  ${_fmtDisp(_to!)}',
                  style: TextStyle(fontSize: 12,
                      color: _from != null && _to != null ? teal : txtSec,
                      fontWeight: _from != null && _to != null ? FontWeight.w600 : FontWeight.normal),
                ),
              ])),
              if (days != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: teal.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
                  child: Text('$days ngày', style: const TextStyle(fontSize: 12, color: teal, fontWeight: FontWeight.w700)),
                ),
            ]),
          ),
          const SizedBox(height: 16),
          Divider(height: 1, color: divider),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
            child: Row(children: [
              IconButton(
                icon: Icon(Icons.chevron_left_rounded, color: txtSec),
                onPressed: () => setState(() =>
                _displayMonth = DateTime(_displayMonth.year, _displayMonth.month - 1)),
              ),
              Expanded(child: Center(child: Text(_fmtHeader(_displayMonth),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: txtPri)))),
              IconButton(
                icon: Icon(Icons.chevron_right_rounded,
                    color: _displayMonth.year == DateTime.now().year &&
                        _displayMonth.month == DateTime.now().month
                        ? txtSec.withOpacity(0.3) : txtSec),
                onPressed: _displayMonth.year == DateTime.now().year &&
                    _displayMonth.month == DateTime.now().month
                    ? null
                    : () => setState(() =>
                _displayMonth = DateTime(_displayMonth.year, _displayMonth.month + 1)),
              ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(children: ['T2','T3','T4','T5','T6','T7','CN'].map((d) =>
                Expanded(child: Center(child: Text(d,
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: txtSec))))
            ).toList()),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _buildGrid(txtPri, txtSec),
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: divider),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                onPressed: () => Navigator.pop(context, null),
                child: Text('Hủy', style: TextStyle(color: txtSec)),
              ),
              const SizedBox(width: 8),
              ElevatedButton.icon(
                icon: const Icon(Icons.telegram, size: 16),
                label: const Text('Gửi Telegram'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: teal,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: teal.withOpacity(0.3),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: _from != null && _to != null
                    ? () => Navigator.pop(context, (_from!, _to!))
                    : null,
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _buildGrid(Color txtPri, Color txtSec) {
    final today     = DateTime.now();
    final firstDay  = DateTime(_displayMonth.year, _displayMonth.month, 1);
    final startWd   = (firstDay.weekday - 1) % 7;
    final daysInMo  = DateUtils.getDaysInMonth(_displayMonth.year, _displayMonth.month);
    final totalCells = startWd + daysInMo;
    final rows      = (totalCells / 7).ceil();

    return Column(
      children: List.generate(rows, (row) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Row(children: List.generate(7, (col) {
          final idx    = row * 7 + col;
          final dayNum = idx - startWd + 1;
          if (dayNum < 1 || dayNum > daysInMo) return const Expanded(child: SizedBox(height: 38));
          final d        = DateTime(_displayMonth.year, _displayMonth.month, dayNum);
          final future   = d.isAfter(today);
          final isFrom   = _isFrom(d);
          final isTo     = _isTo(d);
          final inRange  = _inRange(d);
          final isToday  = _isToday(d);
          final selected = isFrom || isTo;

          return Expanded(child: GestureDetector(
            onTap: future ? null : () => _onTap(d),
            child: SizedBox(
              height: 38,
              child: Stack(alignment: Alignment.center, children: [
                if (inRange || isFrom || isTo)
                  Positioned.fill(child: Row(children: [
                    Expanded(child: Container(
                      color: (isFrom && !isTo) ? Colors.transparent : const Color(0xFF14B8A6).withOpacity(0.12),
                    )),
                    Expanded(child: Container(
                      color: (isTo && !isFrom) ? Colors.transparent : const Color(0xFF14B8A6).withOpacity(0.12),
                    )),
                  ])),
                if (selected)
                  Container(width: 34, height: 34,
                      decoration: const BoxDecoration(color: Color(0xFF14B8A6), shape: BoxShape.circle)),
                if (isToday && !selected)
                  Container(width: 34, height: 34,
                      decoration: BoxDecoration(shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF14B8A6).withOpacity(0.5), width: 1.5))),
                Text('$dayNum', style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w800 : isToday ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white
                      : future ? txtSec.withOpacity(0.25)
                      : inRange ? const Color(0xFF14B8A6)
                      : txtPri,
                )),
              ]),
            ),
          ));
        })),
      )),
    );
  }
}

// ═══════════════════════════════════════════════════════════════
// Shared widgets
// ═══════════════════════════════════════════════════════════════

// ═══════════════════════════════════════════════════════════════
// REOPEN SHIFT BUTTON
// ═══════════════════════════════════════════════════════════════

class _ReopenShiftButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onTap;
  const _ReopenShiftButton({
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Mở lại ca (chỉ admin, trong ngày)',
      child: Material(
        color: Colors.orange.withOpacity(isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.orange.withOpacity(0.35)),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: const [
              Icon(Icons.lock_open_rounded, size: 14, color: Colors.orange),
              SizedBox(width: 6),
              Text('Mở lại ca',
                  style: TextStyle(
                    fontSize: 12,
                    color: Colors.orange,
                    fontWeight: FontWeight.w700,
                  )),
            ]),
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label, value;
  final Color valueColor;
  final bool isDark;
  final IconData icon;
  const _StatCard({required this.label, required this.value, required this.valueColor, required this.isDark, required this.icon});

  @override
  Widget build(BuildContext context) {
    final txtSec    = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final bgColor   = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final borderCol = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    return Expanded(child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(color: bgColor, borderRadius: BorderRadius.circular(10), border: Border.all(color: borderCol)),
      child: Row(children: [
        Icon(icon, size: 14, color: valueColor.withOpacity(0.6)),
        const SizedBox(width: 8),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(fontSize: 10, color: txtSec, fontWeight: FontWeight.w500)),
          const SizedBox(height: 2),
          Text(value, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: valueColor), overflow: TextOverflow.ellipsis),
        ])),
      ]),
    ));
  }
}

class _EmptyHint extends StatelessWidget {
  final IconData icon;
  final String message;
  final bool isDark;
  const _EmptyHint({required this.icon, required this.message, required this.isDark});

  @override
  Widget build(BuildContext context) {
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 40, color: txtSec.withOpacity(0.25)),
      const SizedBox(height: 10),
      Text(message, style: TextStyle(color: txtSec, fontSize: 13)),
    ]));
  }
}
class _SyncInvoiceSheet extends StatefulWidget {
  final PosOrderModel order;
  const _SyncInvoiceSheet({required this.order});

  @override
  State<_SyncInvoiceSheet> createState() => _SyncInvoiceSheetState();
}

class _SyncInvoiceSheetState extends State<_SyncInvoiceSheet> {
  final _fmt = NumberFormat.decimalPattern('vi_VN');
  late final List<TextEditingController> _ctrls;
  late final List<int> _vatPcts;
  // Phase #45 — controller cho ô nhập thuế tự do 0..15% mỗi dòng.
  late final List<TextEditingController> _vatCtrls;

  // Phase #24 — bỏ "Giữ nguyên", chỉ còn 'MERGED' / 'SPLIT', default = 'SPLIT'.
  String _bulkComboMode = 'SPLIT';

  // Phase #24 — ids item user đã bỏ khỏi giỏ (set của index trong widget.order.items).
  final Set<int> _removedIndices = <int>{};

  // ─────────────────────────────────────────────────────────────────
  // Phase #35 — Override thông tin xuất hóa đơn
  // ─────────────────────────────────────────────────────────────────
  //   - Mặc định tắt (toggle off) → BE dùng info từ source (customer đã lưu).
  //   - Bật toggle → 4 input hiện, prefill từ đơn gốc (nếu có):
  //       + buyerName     ← customerName (tên khách POS)
  //       + taxCode       ← invoiceTaxCode
  //       + companyName   ← invoiceCompanyName
  //       + companyAddress← invoiceCompanyAddress
  //   - Nếu toggle on + taxCode có giá trị → HĐ B2B theo override.
  //   - Nếu toggle on + taxCode blank → HĐ khách lẻ (clear override).
  //   - Toggle off → giữ hành vi cũ (source hoặc populate từ customer).
  bool _invoiceOverrideOn = false;
  // Phase #14 — bỏ dòng "Chiết khấu hóa đơn", phân bổ CK vào giá từng món.
  // Chỉ có ý nghĩa khi đơn có CK tổng bill (_billDiscount > 0).
  bool _bakeBillDiscount = false;
  late final TextEditingController _ovBuyerCtrl;
  late final TextEditingController _ovTaxCtrl;
  late final TextEditingController _ovCompanyCtrl;
  late final TextEditingController _ovAddrCtrl;

  @override
  void initState() {
    super.initState();
    // Phase #44 — Price field hiển thị basePrice (giá 1 phần mặc định):
    //   - Non-looseSale: basePrice = finalUnitPrice (giá đã là per phần).
    //   - LooseSale override: basePrice = finalUnitPrice × defaultDeduct / looseQty
    //     (reverse-derive). VD 125k × 0.5 / 0.25 = 250k (giá 1 phần 0.5kg).
    //     Thành tiền sẽ = basePrice × looseQty / defaultDeduct = 125k (giữ invariant).
    _ctrls = widget.order.items
        .map((it) => TextEditingController(
        text: _fmt.format(_basePriceOf(it).round())))
        .toList();
    // Phase #45 — thuế suất mặc định LẤY THEO MÓN (vatPercent thật trên order
    // item), KHÔNG đoán theo tên nữa. Khi tạo đơn UI đã ra đúng (vd 5%) nên
    // đồng bộ phải khớp. Clamp 0..15 cho khớp cấu hình free VAT.
    _vatPcts = widget.order.items
        .map((it) => it.vatPercent.clamp(0, 15))
        .toList();
    _vatCtrls = _vatPcts
        .map((p) => TextEditingController(text: '$p'))
        .toList();

    // Phase #35 — prefill form override từ đơn gốc. Nếu đơn gốc đã có invoice
    // info (khách có công ty) → bật toggle ngay để user thấy luôn.
    _ovBuyerCtrl   = TextEditingController(text: widget.order.customerName ?? '');
    _ovTaxCtrl     = TextEditingController(text: widget.order.invoiceTaxCode ?? '');
    _ovCompanyCtrl = TextEditingController(text: widget.order.invoiceCompanyName ?? '');
    _ovAddrCtrl    = TextEditingController(text: widget.order.invoiceCompanyAddress ?? '');
    _invoiceOverrideOn = widget.order.hasInvoiceInfo;
  }

  @override
  void dispose() {
    for (final c in _ctrls) c.dispose();
    for (final c in _vatCtrls) c.dispose();
    _ovBuyerCtrl.dispose();
    _ovTaxCtrl.dispose();
    _ovCompanyCtrl.dispose();
    _ovAddrCtrl.dispose();
    super.dispose();
  }

  // Phase #35 — Build payload override cho BE. null nghĩa là không override
  // (BE giữ hành vi cũ: populate từ customer nếu source trống).
  Map<String, dynamic>? _buildInvoiceOverride() {
    if (!_invoiceOverrideOn) return null;
    return {
      'enabled': true,
      'buyerName':       _ovBuyerCtrl.text.trim(),
      'taxCode':         _ovTaxCtrl.text.trim(),
      'companyName':     _ovCompanyCtrl.text.trim(),
      'companyAddress':  _ovAddrCtrl.text.trim(),
    };
  }

  // Phase #35 — snapshot info HĐ sẽ hiển thị trên popup xác nhận.
  // Priority: override on → dùng text của user; override off → dùng từ đơn gốc.
  Map<String, String> _effectiveInvoiceInfo() {
    if (_invoiceOverrideOn) {
      return {
        'buyerName':       _ovBuyerCtrl.text.trim(),
        'taxCode':         _ovTaxCtrl.text.trim(),
        'companyName':     _ovCompanyCtrl.text.trim(),
        'companyAddress':  _ovAddrCtrl.text.trim(),
      };
    }
    return {
      'buyerName':       widget.order.customerName ?? '',
      'taxCode':         widget.order.invoiceTaxCode ?? '',
      'companyName':     widget.order.invoiceCompanyName ?? '',
      'companyAddress':  widget.order.invoiceCompanyAddress ?? '',
    };
  }

  // Phase #24 — helper check item còn active không
  bool _isRemoved(int i) => _removedIndices.contains(i);
  bool _isActive(int i) => !_isRemoved(i);
  List<int> get _activeIndices => [
    for (int i = 0; i < widget.order.items.length; i++)
      if (_isActive(i)) i
  ];
  bool get _hasActiveCombo =>
      _activeIndices.any((i) => widget.order.items[i].isCombo == true);

  double _priceAt(int i) {
    final raw = _ctrls[i].text.replaceAll('.', '').replaceAll(',', '').trim();
    return double.tryParse(raw) ?? _basePriceOf(widget.order.items[i]);
  }

  double _qtyAt(int i) {
    final it = widget.order.items[i];
    if (it.looseSale && it.looseQuantity != null) return it.looseQuantity!;
    return it.quantity.toDouble();
  }

  /// Phase #44 — defaultDeductPerUnit của NL chính (vd 0.5 kg mặc định 1 phần).
  /// Tìm trong selectedIngredients: NL non-addon đầu tiên có defaultDeductPerUnit > 0.
  double? _defaultDeductOf(PosOrderItemModel it) {
    for (final variant in it.selectedIngredients) {
      final ings = variant['selectedIngredients'] as List<dynamic>? ?? [];
      for (final ing in ings) {
        final m = ing as Map<String, dynamic>;
        final addonPrice = (m['addonPrice'] as num?)?.toDouble() ?? 0;
        if (addonPrice > 0) continue;
        final dd = (m['defaultDeductPerUnit'] as num?)?.toDouble() ?? 0;
        if (dd > 0) return dd;
      }
    }
    return null;
  }

  /// Phase #44 — "Đơn giá" hiển thị trong sheet sync HĐ:
  ///   - LooseSale override: basePrice = finalUnitPrice × deduct / looseQty
  ///     (reverse-derive từ dữ liệu đã lưu). Giữ invariant Thành tiền = finalUnitPrice.
  ///   - Khác: finalUnitPrice (giá đã là per phần).
  double _basePriceOf(PosOrderItemModel it) {
    if (!it.looseSale || it.looseQuantity == null || it.looseQuantity! <= 0) {
      return it.finalUnitPrice;
    }
    final dd = _defaultDeductOf(it);
    if (dd == null || dd <= 0) return it.finalUnitPrice;
    return it.finalUnitPrice * dd / it.looseQuantity!;
  }

  /// Phase #44 — Thành tiền của 1 dòng trên sheet.
  ///   - LooseSale override: price × looseQty / defaultDeduct + addon
  ///     (= finalUnitPrice × quantity sau rewrite ở BE). Vd 250k × 0.25 / 0.5 = 125k.
  ///   - Khác: price × qty + addon (như cũ).
  double _lineGrossAt(int i) {
    final it = widget.order.items[i];
    double gross;
    if (it.looseSale && it.looseQuantity != null && it.looseQuantity! > 0) {
      final dd = _defaultDeductOf(it) ?? 1;
      gross = _priceAt(i) * it.looseQuantity! / dd;
    } else {
      gross = _priceAt(i) * _qtyAt(i);
    }
    return gross + it.addonAmount;
  }

  /// Phase #44 — quy đổi "Đơn giá" (basePrice) user nhập về finalUnitPrice thực
  /// để gửi BE. BE lưu nguyên số này vào copy.finalUnitPrice. Vd basePrice 250k
  /// + looseQty 0.25 + deduct 0.5 → finalUnitPrice 125k.
  double _finalUnitPriceForBE(int i) {
    final it = widget.order.items[i];
    if (!it.looseSale || it.looseQuantity == null || it.looseQuantity! <= 0) {
      return _priceAt(i);
    }
    final dd = _defaultDeductOf(it) ?? 1;
    return _priceAt(i) * it.looseQuantity! / dd;
  }

  /// Phase #42 — Detect món theo định lượng cho sheet sync HĐ.
  /// 3 case tương ứng ViettelEInvoiceService.resolveLineUnitAndQty:
  ///   1) Override xé lẻ (unitWeights populated) → "Kg, sum(unitWeights)"
  ///   2) NL có looseUnit nhưng không override → "Túi (main unit), poi.quantity"
  ///   3) NL không có looseUnit → null (sheet fallback "SL ${quantity}")
  ({double quantity, String unit})? _detectWeightBased(PosOrderItemModel it) {
    bool isWeightUnit(String u) {
      final s = u.trim().toLowerCase();
      return s == 'kg' || s == 'gr' || s == 'g' || s == 'lít' || s == 'lit' || s == 'ml';
    }

    // Flow A — cờ cứng looseSale (pos_loose_sale_sheet)
    if (it.looseSale && it.looseQuantity != null && it.looseQuantity! > 0) {
      final u = (it.looseUnit ?? '').trim();
      return (quantity: it.looseQuantity!, unit: u.isEmpty ? 'Kg' : u);
    }
    if (it.isCombo) return null;

    // Tìm NL chính duy nhất (non-addon)
    Map<String, dynamic>? mainIng;
    int count = 0;
    for (final variant in it.selectedIngredients) {
      final ings = variant['selectedIngredients'] as List<dynamic>? ?? [];
      for (final ing in ings) {
        final m = ing as Map<String, dynamic>;
        final addonPrice = (m['addonPrice'] as num?)?.toDouble() ?? 0;
        if (addonPrice > 0) continue;
        mainIng = m;
        count++;
        if (count > 1) return null;
      }
    }
    if (count != 1 || mainIng == null) return null;

    final weights = mainIng['unitWeights'] as List<dynamic>?;
    final hasWeights = weights != null && weights.isNotEmpty;
    final looseU = (mainIng['ingredientLooseUnit'] as String?)?.trim();
    final mainU  = (mainIng['ingredientUnit'] as String?)?.trim();

    if (hasWeights) {
      // Case 1: override xé lẻ → Kg mode
      final totalWeight = weights.fold<double>(
          0, (s, w) => s + (w as num).toDouble());
      String unit;
      if (looseU != null && looseU.isNotEmpty && isWeightUnit(looseU)) {
        unit = looseU;
      } else if (mainU != null && mainU.isNotEmpty && isWeightUnit(mainU)) {
        unit = mainU;
      } else {
        unit = 'Kg';
      }
      return (quantity: totalWeight, unit: unit);
    } else if (looseU != null && looseU.isNotEmpty
        && mainU != null && mainU.isNotEmpty) {
      // Case 2: NL bán lẻ nhưng không override → main unit (Túi), poi.quantity
      return (quantity: it.quantity.toDouble(), unit: mainU);
    }
    return null;   // Case 3: fallback "SL N"
  }

  /// Phase #38 — Format số lượng: 0.5 → "0.5", 1.0 → "1", 0.250 → "0.25".
  String _fmtQty(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v.toStringAsFixed(3).replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  // Phase #24 — total/vat chỉ tính item còn active
  double get _total {
    double t = 0;
    for (final i in _activeIndices) {
      // Phase #44 — dùng _lineGrossAt để công thức đúng cho looseSale override.
      t += _lineGrossAt(i);
    }
    return t;
  }

  // 2026-12-30 (Phase #6) — Giảm giá tổng bill = tổng hàng − số khách đã trả.
  // Lấy từ đơn gốc (đã làm tròn lúc tạo đơn) để tổng trên sheet KHỚP với chi
  // tiết đơn + hóa đơn. App order không áp (hóa đơn app dùng giá gross).
  double get _billDiscount {
    if (widget.order.isAppOrder) return 0;
    final d = widget.order.totalAmount - widget.order.finalAmount;
    return d > 0 ? d : 0;
  }

  // Phase #14 — "Bỏ giảm giá": khi bật toggle, giảm giá tổng bill bị bỏ (=0),
  // tổng = tổng giá các món (user tự set lại giá). Khi tắt: giữ giảm giá gốc.
  double get _effectiveBillDiscount => _bakeBillDiscount ? 0 : _billDiscount;

  // Tổng hiển thị = tổng hàng (sau khi bỏ món) − giảm giá tổng bill (nếu còn áp).
  double get _displayTotal {
    final t = _total - _effectiveBillDiscount;
    return t > 0 ? t : 0;
  }

  double get _totalVat {
    double v = 0;
    for (final i in _activeIndices) {
      final gross = _lineGrossAt(i);   // Phase #44
      final p = _vatPcts[i];
      if (p > 0) v += gross * p / (100 + p);
    }
    return v;
  }

  // Phase #24 — chỉ gửi overrides của item còn active.
  // Phase #44 — gửi finalUnitPrice (đã quy đổi từ basePrice user nhập + looseQty
  //             + defaultDeduct) để BE lưu nguyên vào copy.finalUnitPrice.
  List<Map<String, dynamic>> _buildOverrides() => [
    for (final i in _activeIndices)
      {
        'itemId': widget.order.items[i].id,
        'unitPrice': _finalUnitPriceForBE(i),
        'vatPercent': _vatPcts[i],
      },
  ];

  // Phase #24 — ids item đã bỏ, gửi BE để skip
  List<int> _buildRemovedIds() => [
    for (int i = 0; i < widget.order.items.length; i++)
      if (_isRemoved(i)) widget.order.items[i].id,
  ];

  // Phase #24 — xóa 1 món (có confirm)
  Future<void> _removeItem(int i) async {
    final it = widget.order.items[i];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final isDark = Theme.of(ctx).brightness == Brightness.dark;
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Row(children: const [
            Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 22),
            SizedBox(width: 8),
            Text('Bỏ món khỏi giỏ'),
          ]),
          content: Text(
            'Bạn có chắc muốn bỏ "${it.productName}" khỏi hóa đơn đồng bộ?\n'
                'Đơn gốc không bị ảnh hưởng, chỉ đơn copy không chứa món này.',
            style: TextStyle(
              color: isDark ? const Color(0xFFE2E8F0) : const Color(0xFF334155),
              fontSize: 13,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(backgroundColor: Colors.red),
              child: const Text('Bỏ'),
            ),
          ],
        );
      },
    );
    if (ok != true || !mounted) return;
    setState(() => _removedIndices.add(i));
  }

  Future<void> _confirm() async {
    // Phase #24 — chặn nếu đã bỏ hết món
    final activeCount = _activeIndices.length;
    if (activeCount == 0) return;

    // Phase #11 — Dialog Stateful với toggle Gộp/Tách khi đơn có combo active.
    // Phase #35 — Pass invoice info effective (override hoặc từ đơn gốc) để
    //            popup xác nhận hiển thị thông tin xuất HĐ.
    final hasCombo = _hasActiveCombo;
    final invInfo = _effectiveInvoiceInfo();
    final result = await showDialog<_SyncConfirmResult>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _SyncConfirmDialog(
        orderCode: widget.order.orderCode,
        itemCount: activeCount,
        total: _displayTotal,   // 2026-12-30 (Phase #6) — tổng sau giảm giá
        totalVat: _totalVat,
        fmt: _fmt,
        hasCombo: hasCombo,
        initialMode: hasCombo ? _bulkComboMode : null,
        // Phase #35
        invoiceBuyerName:      invInfo['buyerName'] ?? '',
        invoiceTaxCode:        invInfo['taxCode'] ?? '',
        invoiceCompanyName:    invInfo['companyName'] ?? '',
        invoiceCompanyAddress: invInfo['companyAddress'] ?? '',
        isOverride: _invoiceOverrideOn,
      ),
    );
    if (result == null || !result.confirmed) return;
    if (!mounted) return;
    Navigator.of(context).pop(<String, dynamic>{
      'items': _buildOverrides(),
      'comboSplitMode': hasCombo ? (result.comboSplitMode ?? _bulkComboMode) : null,
      'removedItemIds': _buildRemovedIds(),  // Phase #24
      'invoiceOverride': _buildInvoiceOverride(),  // Phase #35 — null nếu toggle off
      // Phase #14 — chỉ gửi true khi đơn có CK tổng bill và user chọn giảm vào món.
      'bakeBillDiscount': _billDiscount > 0 && _bakeBillDiscount,
      // Phase #20 — tổng HĐ chính thức = tổng đang hiển thị trên sheet (đã gồm
      // sửa giá món). BE ép finalAmount bản copy = số này, không về giá gốc.
      'invoiceTotal': _displayTotal.round(),
    });
  }

  /// Phase #35 — Section form override thông tin xuất HĐ.
  /// Toggle off (mặc định khi đơn không có khách công ty) → BE giữ hành vi cũ.
  /// Toggle on + nhập đủ thông tin → bản copy xuất HĐ GTGT theo override.
  /// Toggle on + để trống → bản copy xuất HĐ khách lẻ (clear invoice info).
  Widget _buildInvoiceOverrideSection({
    required bool isDark,
    required Color txt,
    required Color txtSec,
    required Color border,
    required Color field,
  }) {
    final hasSourceInfo = widget.order.hasInvoiceInfo;
    final accent = const Color(0xFF6366F1);

    Widget inputField(String label, TextEditingController ctrl, {
      TextInputType? keyboard,
      int maxLines = 1,
    }) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: TextStyle(color: txtSec, fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        TextField(
          controller: ctrl,
          keyboardType: keyboard ?? TextInputType.text,
          maxLines: maxLines,
          onChanged: (_) => setState(() {}),
          style: TextStyle(color: txt, fontSize: 13, fontWeight: FontWeight.w500),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: field,
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: accent, width: 1.5),
            ),
          ),
        ),
      ]);
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _invoiceOverrideOn
            ? accent.withOpacity(0.06)
            : field,
        border: Border.all(
            color: _invoiceOverrideOn ? accent.withOpacity(0.4) : border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.receipt_long_rounded, size: 16,
              color: _invoiceOverrideOn ? accent : txtSec),
          const SizedBox(width: 6),
          Expanded(
            child: Text('Thông tin xuất hóa đơn',
                style: TextStyle(
                    color: txt, fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          Transform.scale(
            scale: 0.85,
            child: Switch.adaptive(
              value: _invoiceOverrideOn,
              activeColor: accent,
              onChanged: (v) => setState(() => _invoiceOverrideOn = v),
            ),
          ),
        ]),
        const SizedBox(height: 2),
        Text(
          _invoiceOverrideOn
              ? (_ovTaxCtrl.text.trim().isEmpty
              ? 'Để trống MST → xuất HĐ khách lẻ.'
              : 'Xuất HĐ GTGT cho công ty theo thông tin dưới đây.')
              : (hasSourceInfo
              ? 'Đơn gốc có thông tin khách công ty — sẽ xuất HĐ GTGT. '
              'Bật toggle để override.'
              : 'Đơn gốc không có thông tin công ty — sẽ xuất HĐ khách lẻ. '
              'Bật toggle để override.'),
          style: TextStyle(color: txtSec, fontSize: 11, height: 1.35),
        ),
        if (_invoiceOverrideOn) ...[
          const SizedBox(height: 10),
          inputField('Tên người mua hàng', _ovBuyerCtrl),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(flex: 2, child: inputField('Mã số thuế', _ovTaxCtrl,
                keyboard: TextInputType.number)),
            const SizedBox(width: 8),
            Expanded(flex: 3, child: inputField('Tên công ty', _ovCompanyCtrl)),
          ]),
          const SizedBox(height: 8),
          inputField('Địa chỉ công ty', _ovAddrCtrl, maxLines: 2),
        ],
      ]),
    );
  }

  /// Phase 6.2 — chip chọn mode Gộp/Tách/Giữ nguyên trong sync sheet.
  Widget _comboModeChip({
    required String label,
    required bool sel,
    required VoidCallback onTap,
    required Color border, required Color field, required Color txt, required Color txtSec,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: sel ? const Color(0xFF10B981) : field,
          border: Border.all(color: sel ? const Color(0xFF10B981) : border),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(label, style: TextStyle(
            color: sel ? Colors.white : txt,
            fontSize: 12, fontWeight: FontWeight.w700)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0F172A) : Colors.white;
    final txt = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final field = isDark ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        // Phase #35 — tăng maxHeight 0.92 → 0.95 để có chỗ cho form override
        // thông tin xuất hóa đơn (user yêu cầu sheet cao hơn ~40% không gian
        // hiện tại; bị giới hạn bởi màn hình nên cap ở 95%).
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.95),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(
                color: txtSec.withOpacity(0.3), borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Đồng bộ hóa đơn', style: TextStyle(
                      color: txt, fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text('Đơn ${widget.order.orderCode}', style: TextStyle(
                      color: txtSec, fontSize: 12)),
                ])),
                IconButton(onPressed: () => Navigator.pop(context),
                    icon: Icon(Icons.close, color: txtSec)),
              ]),
            ),
            const SizedBox(height: 4),
            // Phase #24 — Combo section chỉ hiện khi có combo CÒN ACTIVE
            // (bỏ "Giữ nguyên", chỉ còn Gộp/Tách, default SPLIT)
            if (_hasActiveCombo) Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: field,
                  border: Border.all(color: border),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Icon(Icons.call_split_rounded, size: 14, color: txtSec),
                    const SizedBox(width: 6),
                    Text('Combo trên hóa đơn',
                        style: TextStyle(color: txt, fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(child: _comboModeChip(
                      label: 'Gộp',
                      sel: _bulkComboMode == 'MERGED',
                      onTap: () => setState(() => _bulkComboMode = 'MERGED'),
                      border: border, field: field, txt: txt, txtSec: txtSec,
                    )),
                    const SizedBox(width: 6),
                    Expanded(child: _comboModeChip(
                      label: 'Tách',
                      sel: _bulkComboMode == 'SPLIT',
                      onTap: () => setState(() => _bulkComboMode = 'SPLIT'),
                      border: border, field: field, txt: txt, txtSec: txtSec,
                    )),
                  ]),
                  const SizedBox(height: 6),
                  Text(
                    _bulkComboMode == 'MERGED'
                        ? 'Gộp tất cả combo thành 1 dòng, tên kèm "(NL...)"'
                        : 'Tách mỗi NL của combo thành 1 dòng HĐ riêng',
                    style: TextStyle(color: txtSec, fontSize: 11, height: 1.3),
                  ),
                ]),
              ),
            ),
            // Phase #35 — Section override thông tin xuất HĐ
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
              child: _buildInvoiceOverrideSection(
                isDark: isDark,
                txt: txt,
                txtSec: txtSec,
                border: border,
                field: field,
              ),
            ),
            // Phase #14 — Toggle: bỏ dòng "Chiết khấu hóa đơn", phân bổ CK vào
            // giá từng món. Chỉ hiện khi đơn có CK tổng bill.
            if (_billDiscount > 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 4, 8, 4),
                  decoration: BoxDecoration(
                    color: field,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: Row(children: [
                    Icon(Icons.receipt_long_rounded, size: 18, color: txtSec),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text('Bỏ giảm giá — tự set giá món',
                              style: TextStyle(
                                  color: txt, fontSize: 13,
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(height: 2),
                          Text(
                            _bakeBillDiscount
                                ? 'Đã bỏ giảm giá ${_fmt.format(_billDiscount.round())}đ. '
                                'Tự chỉnh giá từng món; HĐ không có dòng chiết khấu, '
                                'tổng = tổng giá các món.'
                                : 'Đơn gốc có giảm giá ${_fmt.format(_billDiscount.round())}đ. '
                                'Bật để bỏ giảm giá và tự đặt lại giá từng món.',
                            style: TextStyle(
                                color: txtSec, fontSize: 11, height: 1.3),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: _bakeBillDiscount,
                      activeColor: const Color(0xFF10B981),
                      onChanged: (v) => setState(() => _bakeBillDiscount = v),
                    ),
                  ]),
                ),
              ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: widget.order.items.length,
                separatorBuilder: (_, idx) {
                  // Phase #24 — ẩn separator nếu item trước/sau đã bị xóa
                  if (_isRemoved(idx) || _isRemoved(idx + 1)) {
                    return const SizedBox.shrink();
                  }
                  return const SizedBox(height: 10);
                },
                itemBuilder: (_, i) {
                  // Phase #24 — ẩn item đã xóa
                  if (_isRemoved(i)) return const SizedBox.shrink();
                  final it = widget.order.items[i];
                  // Phase #38 — hiển thị "0.2 Kg" cho món bán theo định lượng
                  //            (cả flow looseSale lẫn chỉnh định lượng unitWeights).
                  final weight = _detectWeightBased(it);
                  final qtyLabel = weight != null
                      ? '${_fmtQty(weight.quantity)} ${weight.unit}'
                      : 'SL ${it.quantity}';
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      border: Border.all(color: border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(
                              child: Text(it.productName, maxLines: 2, overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: txt, fontSize: 14, fontWeight: FontWeight.w600)),
                            ),
                            // Phase #24 — nút xóa món khỏi giỏ
                            InkWell(
                              onTap: () => _removeItem(i),
                              borderRadius: BorderRadius.circular(16),
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                child: Icon(Icons.delete_outline_rounded,
                                    size: 18, color: Colors.red.shade400),
                              ),
                            ),
                          ]),
                          const SizedBox(height: 2),
                          Text(qtyLabel, style: TextStyle(color: txtSec, fontSize: 12)),
                        ])),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 120,
                          child: TextField(
                            controller: _ctrls[i],
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.right,
                            inputFormatters: [_ThousandsFormatter()],
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(color: txt, fontSize: 14, fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: field,
                              suffixText: 'đ',
                              suffixStyle: TextStyle(color: txtSec, fontSize: 12),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: border),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 96,
                          child: Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
                            Text('Thành tiền', style: TextStyle(color: txtSec, fontSize: 11)),
                            const SizedBox(height: 2),
                            // Phase #44 — dùng _lineGrossAt (đúng cho looseSale override)
                            Text('${_fmt.format(_lineGrossAt(i).round())} đ',
                                textAlign: TextAlign.right,
                                style: TextStyle(color: txt, fontSize: 14, fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Row(children: [
                        Text('Thuế suất', style: TextStyle(color: txtSec, fontSize: 12)),
                        const Spacer(),
                        // Phase #45 — nhập thuế tự do 0..15%, mặc định đã lấy theo
                        // món (vatPercent). Gõ số sẽ clamp về [0,15].
                        SizedBox(
                          width: 92,
                          child: TextField(
                            controller: _vatCtrls[i],
                            keyboardType: TextInputType.number,
                            textAlign: TextAlign.center,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(2),
                            ],
                            style: TextStyle(
                                color: txt, fontSize: 13, fontWeight: FontWeight.w700),
                            decoration: InputDecoration(
                              isDense: true,
                              suffixText: '%',
                              suffixStyle: TextStyle(color: txtSec, fontSize: 13),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 8),
                              filled: true,
                              fillColor: field,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: BorderSide(color: border),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(
                                    color: Color(0xFF10B981), width: 1.4),
                              ),
                            ),
                            onChanged: (v) {
                              var n = int.tryParse(v.trim()) ?? 0;
                              if (n > 15) {
                                n = 15;
                                _vatCtrls[i].value = const TextEditingValue(
                                  text: '15',
                                  selection: TextSelection.collapsed(offset: 2),
                                );
                              }
                              setState(() => _vatPcts[i] = n);
                            },
                          ),
                        ),
                      ]),
                    ]),
                  );
                },
              ),
            ),
            // Phase #24 — empty state khi xóa hết món
            if (_activeIndices.isEmpty)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(children: [
                  Icon(Icons.remove_shopping_cart_outlined,
                      size: 40, color: Colors.red.shade300),
                  const SizedBox(height: 8),
                  Text('Đã bỏ hết món khỏi giỏ',
                      style: TextStyle(color: txt, fontSize: 14, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Text('Đóng sheet hoặc giữ lại ít nhất 1 món để đồng bộ.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: txtSec, fontSize: 12)),
                ]),
              ),
            Container(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).padding.bottom),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: border)),
              ),
              child: Row(children: [
                Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text('Thuế VAT: ${_fmt.format(_totalVat.round())} đ',
                      style: TextStyle(color: txtSec, fontSize: 12)),
                  // 2026-12-30 (Phase #6) — hiển thị GIẢM GIÁ (tổng bill) để tổng
                  // khớp số khách đã trả, không còn lấy nguyên 888.000.
                  if (_effectiveBillDiscount > 0) ...[
                    const SizedBox(height: 2),
                    Text('Giảm giá: -${_fmt.format(_effectiveBillDiscount.round())} đ',
                        style: const TextStyle(color: Color(0xFFEF4444), fontSize: 12)),
                  ],
                  const SizedBox(height: 2),
                  Text('Tổng tiền', style: TextStyle(color: txtSec, fontSize: 12)),
                  const SizedBox(height: 2),
                  Text('${_fmt.format(_displayTotal.round())} đ', style: TextStyle(
                      color: txt, fontSize: 18, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    // Phase #24 — disable khi đã xóa hết món
                    onPressed: _activeIndices.isEmpty ? null : _confirm,
                    icon: const Icon(Icons.sync, size: 18),
                    label: const Text('Xác nhận đồng bộ'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF10B981),
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFCBD5E1),
                      disabledForegroundColor: Colors.white70,
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

/// Phase #11 — Kết quả dialog Xác nhận đồng bộ.
class _SyncConfirmResult {
  final bool confirmed;
  final String? comboSplitMode; // "MERGED" | "SPLIT" | null (không có combo)
  _SyncConfirmResult(this.confirmed, this.comboSplitMode);
}

/// Modal xác nhận trước khi thực sự gọi API đồng bộ.
///   • "Đồng bộ ngay" → pop(_SyncConfirmResult(true, mode))  → sheet đóng, gọi API.
///   • "Hủy"          → pop(null) → chỉ đóng modal này, sheet chi tiết
///                      vẫn mở nguyên trạng để user sửa tiếp.
/// Phase #11 — Stateful để toggle combo Gộp/Tách khi đơn có món combo.
///   Default = SPLIT theo yêu cầu user. Bấm lại chip → đổi sang MERGED, lại SPLIT.
class _SyncConfirmDialog extends StatefulWidget {
  final String orderCode;
  final int itemCount;
  final double total;
  final double totalVat;
  final NumberFormat fmt;
  final bool hasCombo;
  final String? initialMode;

  // Phase #35 — snapshot info HĐ (đã resolve priority override > source).
  final String invoiceBuyerName;
  final String invoiceTaxCode;
  final String invoiceCompanyName;
  final String invoiceCompanyAddress;
  final bool   isOverride;

  const _SyncConfirmDialog({
    required this.orderCode,
    required this.itemCount,
    required this.total,
    required this.totalVat,
    required this.fmt,
    required this.hasCombo,
    this.initialMode,
    // Phase #35
    required this.invoiceBuyerName,
    required this.invoiceTaxCode,
    required this.invoiceCompanyName,
    required this.invoiceCompanyAddress,
    required this.isOverride,
  });

  @override
  State<_SyncConfirmDialog> createState() => _SyncConfirmDialogState();
}

class _SyncConfirmDialogState extends State<_SyncConfirmDialog> {
  late String _mode;

  @override
  void initState() {
    super.initState();
    // Default theo yêu cầu: SPLIT (user tự đổi sang MERGED nếu cần)
    _mode = (widget.initialMode == 'MERGED') ? 'MERGED' : 'SPLIT';
  }

  // Phase #35 — Block "Thông tin xuất HĐ" trong popup xác nhận đồng bộ.
  //   Nếu invoice.taxCode có giá trị → hiển thị card B2B (badge "HĐ GTGT").
  //   Nếu không có → hiển thị "Bán cho người tiêu dùng" (badge "Khách lẻ").
  //   Nếu isOverride=true → thêm badge nhỏ "Override" cạnh badge chính.
  Widget _buildInvoiceInfoBlock(BuildContext context, bool isDark,
      Color txt, Color txtSec, Color border) {
    final taxCode = widget.invoiceTaxCode.trim();
    final isB2B   = taxCode.isNotEmpty;
    final accent  = isB2B ? const Color(0xFF6366F1) : const Color(0xFF64748B);

    Widget kv(String label, String value) {
      if (value.trim().isEmpty) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 92,
            child: Text(label, style: TextStyle(color: txtSec, fontSize: 11.5)),
          ),
          Expanded(
            child: Text(value, style: TextStyle(
                color: txt, fontSize: 12.5, fontWeight: FontWeight.w600,
                height: 1.3)),
          ),
        ]),
      );
    }

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.06),
        border: Border.all(color: accent.withOpacity(0.35)),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(isB2B ? Icons.business_rounded : Icons.person_rounded,
              size: 16, color: accent),
          const SizedBox(width: 6),
          Text('Thông tin xuất HĐ',
              style: TextStyle(color: txt, fontSize: 12.5, fontWeight: FontWeight.w700)),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: accent,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(isB2B ? 'HĐ GTGT' : 'Khách lẻ',
                style: const TextStyle(
                    color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
          ),
          if (widget.isOverride) ...[
            const SizedBox(width: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.orange,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Text('Override',
                  style: TextStyle(
                      color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
            ),
          ],
        ]),
        if (!isB2B)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              'Bán cho người tiêu dùng',
              style: TextStyle(color: txt, fontSize: 12.5, fontStyle: FontStyle.italic),
            ),
          )
        else ...[
          kv('Người mua',  widget.invoiceBuyerName),
          kv('MST',        taxCode),
          kv('Tên công ty', widget.invoiceCompanyName),
          kv('Địa chỉ',    widget.invoiceCompanyAddress),
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final txt    = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    Widget row(String label, String value, {bool strong = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(color: txtSec, fontSize: 13)),
          Text(value,
              style: TextStyle(
                color: strong ? const Color(0xFF10B981) : txt,
                fontSize: strong ? 17 : 13,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
              )),
        ],
      ),
    );

    final isMerged = _mode == 'MERGED';

    return AlertDialog(
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF10B981).withOpacity(0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.sync_rounded, color: Color(0xFF10B981), size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text('Xác nhận đồng bộ',
              style: TextStyle(color: txt, fontSize: 17, fontWeight: FontWeight.w800)),
        ),
      ]),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Đơn sẽ được đẩy một bản sao sang cửa hàng xuất hóa đơn. '
                'Hành động này không thể hoàn tác từ màn hình này.',
            style: TextStyle(color: txtSec, fontSize: 13, height: 1.45),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              border: Border.all(color: border),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(children: [
              row('Mã đơn', widget.orderCode),
              row('Số dòng hàng', '${widget.itemCount}'),
              row('Thuế VAT', '${widget.fmt.format(widget.totalVat.round())} đ'),
              Divider(color: border, height: 14),
              row('Tổng tiền', '${widget.fmt.format(widget.total.round())} đ', strong: true),
            ]),
          ),
          // Phase #35 — Khối thông tin xuất HĐ (nếu có công ty → B2B, nếu
          // không → "Bán cho người tiêu dùng"). Đọc info đã resolve ở sheet
          // (override hoặc từ source).
          const SizedBox(height: 10),
          _buildInvoiceInfoBlock(context, isDark, txt, txtSec, border),
          // Phase #11 — Toggle Gộp/Tách chỉ hiện khi đơn có món combo.
          if (widget.hasCombo) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isMerged
                    ? const Color(0xFF6366F1).withOpacity(0.08)
                    : const Color(0xFFFF8A00).withOpacity(0.08),
                border: Border.all(
                    color: isMerged
                        ? const Color(0xFF6366F1).withOpacity(0.35)
                        : const Color(0xFFFF8A00).withOpacity(0.35)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(
                      isMerged ? Icons.view_stream_rounded : Icons.view_module_rounded,
                      size: 18,
                      color: isMerged
                          ? const Color(0xFF6366F1)
                          : const Color(0xFFFF8A00)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                        isMerged ? 'Combo: GỘP 1 dòng' : 'Combo: TÁCH thành nhiều dòng',
                        style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isMerged
                                ? const Color(0xFF6366F1)
                                : const Color(0xFFFF8A00))),
                  ),
                  // Toggle button — bấm để đổi mode.
                  InkWell(
                    onTap: () => setState(() => _mode = isMerged ? 'SPLIT' : 'MERGED'),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1E293B) : Colors.white,
                        border: Border.all(color: border),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.swap_horiz_rounded, size: 14, color: txtSec),
                        const SizedBox(width: 4),
                        Text(isMerged ? 'Đổi sang Tách' : 'Đổi sang Gộp',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w600, color: txt)),
                      ]),
                    ),
                  ),
                ]),
                const SizedBox(height: 6),
                Text(
                  isMerged
                      ? 'Mỗi món combo gộp thành 1 dòng trên hóa đơn theo tên combo.'
                      : 'Mỗi món combo tách thành nhiều dòng theo từng nguyên liệu.',
                  style: TextStyle(fontSize: 11.5, color: txtSec, height: 1.4),
                ),
              ]),
            ),
          ],
        ],
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          style: TextButton.styleFrom(
            foregroundColor: txtSec,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          ),
          child: const Text('Hủy', style: TextStyle(fontWeight: FontWeight.w600)),
        ),
        ElevatedButton.icon(
          onPressed: () => Navigator.pop(
              context,
              _SyncConfirmResult(true, widget.hasCombo ? _mode : null)),
          icon: const Icon(Icons.check_rounded, size: 18),
          label: const Text('Đồng bộ ngay'),
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ],
    );
  }
}

class _ThousandsFormatter extends TextInputFormatter {
  final NumberFormat _fmt = NumberFormat.decimalPattern('vi_VN');

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) {
      return const TextEditingValue(text: '', selection: TextSelection.collapsed(offset: 0));
    }
    final formatted = _fmt.format(int.parse(digits));
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
