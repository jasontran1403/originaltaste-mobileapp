// lib/features/pos/controller/external_order_controller.dart
//
// Quản lý state đơn sàn cho pos_screen: badge counts + danh sách chờ xử lý,
// cập nhật realtime qua WebSocket, load ban đầu qua REST.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/models/pos/external_order_model.dart';
import '../../../services/external_order_service.dart';
import '../../../services/external_order_ws_service.dart';

class ExternalOrderState {
  /// Số đơn chờ xử lý từng sàn (badge).
  final Map<ExternalPlatform, int> counts;

  /// Danh sách đơn chờ xử lý đã load (lazy theo sàn khi mở sheet).
  final Map<ExternalPlatform, List<ExternalOrderModel>> orders;

  final bool connected;

  const ExternalOrderState({
    this.counts = const {},
    this.orders = const {},
    this.connected = false,
  });

  int countOf(ExternalPlatform p) => counts[p] ?? 0;

  ExternalOrderState copyWith({
    Map<ExternalPlatform, int>? counts,
    Map<ExternalPlatform, List<ExternalOrderModel>>? orders,
    bool? connected,
  }) =>
      ExternalOrderState(
        counts: counts ?? this.counts,
        orders: orders ?? this.orders,
        connected: connected ?? this.connected,
      );
}

final externalOrderControllerProvider =
    NotifierProvider<ExternalOrderController, ExternalOrderState>(
        ExternalOrderController.new);

class ExternalOrderController extends Notifier<ExternalOrderState> {
  final _ws = ExternalOrderWsService.instance;
  final _api = ExternalOrderService.instance;
  StreamSubscription<ExternalOrderWsEvent>? _sub;

  @override
  ExternalOrderState build() {
    // Kết nối WS + lắng nghe realtime.
    _ws.connect();
    _sub = _ws.stream.listen(_onWsEvent);
    ref.onDispose(() {
      _sub?.cancel();
      // Giữ WS sống suốt phiên app; không disconnect ở đây để tránh rớt khi
      // widget rebuild. Nếu muốn ngắt hẳn, gọi _ws.disconnect() nơi logout.
    });

    // Load badge ban đầu.
    Future.microtask(refreshCounts);
    return const ExternalOrderState();
  }

  // ── WS events ────────────────────────────────────────────────

  void _onWsEvent(ExternalOrderWsEvent e) {
    switch (e.type) {
      case ExternalWsType.newOrder:
        _applyCounts(e.counts);
        final o = e.order;
        if (o != null) _upsertOrder(o);
        break;
      case ExternalWsType.handled:
        _applyCounts(e.counts);
        final o = e.order;
        if (o != null) _removeOrder(o.platform, o.id);
        break;
      case ExternalWsType.counts:
        _applyCounts(e.counts);
        break;
    }
  }

  void _applyCounts(Map<String, int> raw) {
    if (raw.isEmpty) return;
    final m = <ExternalPlatform, int>{};
    raw.forEach((k, v) => m[ExternalPlatformX.fromApi(k)] = v);
    state = state.copyWith(counts: m, connected: _ws.isConnected);
  }

  void _upsertOrder(ExternalOrderModel o) {
    final map = {...state.orders};
    final list = [...(map[o.platform] ?? const <ExternalOrderModel>[])];
    final idx = list.indexWhere((x) => x.id == o.id);
    if (idx >= 0) {
      list[idx] = o;
    } else {
      list.insert(0, o);
    }
    map[o.platform] = list;
    state = state.copyWith(orders: map);
  }

  void _removeOrder(ExternalPlatform p, int id) {
    final map = {...state.orders};
    final list = [...(map[p] ?? const <ExternalOrderModel>[])];
    list.removeWhere((x) => x.id == id);
    map[p] = list;
    state = state.copyWith(orders: map);
  }

  // ── REST ─────────────────────────────────────────────────────

  Future<void> refreshCounts() async {
    final res = await _api.getCounts();
    if (res.isSuccess && res.data != null) {
      _applyCounts(res.data!);
    }
    state = state.copyWith(connected: _ws.isConnected);
  }

  /// Load danh sách đơn chờ xử lý của 1 sàn (gọi khi mở sheet).
  Future<void> loadOrders(ExternalPlatform p) async {
    final res = await _api.getPending(p);
    if (res.isSuccess && res.data != null) {
      final map = {...state.orders};
      map[p] = res.data!;
      state = state.copyWith(orders: map);
    }
  }

  List<ExternalOrderModel> ordersOf(ExternalPlatform p) =>
      state.orders[p] ?? const [];

  /// Bấm "Xử lý": gửi WS + gỡ lạc quan khỏi list (server sẽ broadcast lại).
  void handle(ExternalOrderModel o) {
    _removeOrder(o.platform, o.id);
    // Giảm badge lạc quan.
    final m = {...state.counts};
    final cur = m[o.platform] ?? 0;
    if (cur > 0) m[o.platform] = cur - 1;
    state = state.copyWith(counts: m);

    _ws.sendHandle(o.id);
    // Fallback nếu WS chưa kết nối.
    if (!_ws.isConnected) {
      _api.handle(o.id).then((_) => refreshCounts());
    }
  }
}
