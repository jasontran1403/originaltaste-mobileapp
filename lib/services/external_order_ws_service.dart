// lib/services/external_order_ws_service.dart
//
// WebSocket (STOMP) realtime cho đơn sàn.
// Backend: endpoint native /ws-native, topic /topic/pos/external-orders,
//          gửi lệnh tới /app/pos/external-order/handle.
//
// Cần thêm dependency vào pubspec.yaml:
//   stomp_dart_client: ^2.0.0

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:stomp_dart_client/stomp_dart_client.dart';

import '../core/constants/api_constants.dart';
import '../data/models/pos/external_order_model.dart';

enum ExternalWsType { newOrder, handled, counts }

class ExternalOrderWsEvent {
  final ExternalWsType type;
  final ExternalOrderModel? order;
  final Map<String, int> counts;

  const ExternalOrderWsEvent({
    required this.type,
    this.order,
    this.counts = const {},
  });

  factory ExternalOrderWsEvent.fromJson(Map<String, dynamic> j) {
    final counts = <String, int>{};
    final c = j['counts'];
    if (c is Map) {
      c.forEach((k, v) => counts[k as String] = (v as num).toInt());
    }
    ExternalWsType type;
    switch (j['type'] as String?) {
      case 'NEW_ORDER':
        type = ExternalWsType.newOrder;
        break;
      case 'HANDLED':
        type = ExternalWsType.handled;
        break;
      default:
        type = ExternalWsType.counts;
    }
    final o = j['order'];
    return ExternalOrderWsEvent(
      type: type,
      order: (o is Map)
          ? ExternalOrderModel.fromJson(o.cast<String, dynamic>())
          : null,
      counts: counts,
    );
  }
}

class ExternalOrderWsService {
  ExternalOrderWsService._();
  static final ExternalOrderWsService instance = ExternalOrderWsService._();

  static const String _topic = '/topic/pos/external-orders';
  static const String _handleDest = '/app/pos/external-order/handle';

  StompClient? _client;
  bool _connected = false;

  final _controller = StreamController<ExternalOrderWsEvent>.broadcast();
  Stream<ExternalOrderWsEvent> get stream => _controller.stream;
  bool get isConnected => _connected;

  /// ws URL suy từ baseUrl REST: http(s)://host:port → ws(s)://host:port/ws-native
  static String get _wsUrl {
    var base = ApiConstants.baseUrl;
    base = base.replaceFirst('https://', 'wss://');
    base = base.replaceFirst('http://', 'ws://');
    if (base.endsWith('/')) base = base.substring(0, base.length - 1);
    return '$base/ws-native';
  }

  void connect() {
    if (_client != null) return; // đã kết nối / đang kết nối
    _client = StompClient(
      config: StompConfig(
        url: _wsUrl,
        onConnect: _onConnect,
        onWebSocketError: (dynamic e) {
          _connected = false;
          if (kDebugMode) debugPrint('[ExternalWS] ws error: $e');
        },
        onStompError: (frame) {
          if (kDebugMode) debugPrint('[ExternalWS] stomp error: ${frame.body}');
        },
        onDisconnect: (_) => _connected = false,
        reconnectDelay: const Duration(seconds: 5),
        heartbeatOutgoing: const Duration(seconds: 10),
        heartbeatIncoming: const Duration(seconds: 10),
      ),
    );
    _client!.activate();
  }

  void _onConnect(StompFrame frame) {
    _connected = true;
    if (kDebugMode) debugPrint('[ExternalWS] connected → $_wsUrl');
    _client!.subscribe(
      destination: _topic,
      callback: (StompFrame f) {
        if (f.body == null) return;
        try {
          final json = jsonDecode(f.body!) as Map<String, dynamic>;
          _controller.add(ExternalOrderWsEvent.fromJson(json));
        } catch (e) {
          if (kDebugMode) debugPrint('[ExternalWS] parse error: $e');
        }
      },
    );
  }

  /// Gửi lệnh "đã xử lý" đơn tới server qua WS.
  void sendHandle(int id) {
    final c = _client;
    if (c == null || !_connected) {
      if (kDebugMode) debugPrint('[ExternalWS] chưa kết nối — không gửi handle.');
      return;
    }
    c.send(destination: _handleDest, body: jsonEncode({'id': id}));
  }

  void disconnect() {
    _client?.deactivate();
    _client = null;
    _connected = false;
  }
}
