// lib/data/models/pos/external_order_model.dart
//
// Model đơn sàn (Grab/Shopee) lấy từ backend.
//  - ExternalOrderModel      : tóm tắt (list + badge + payload WS).
//  - ExternalOrderDetail     : parse JSON chi tiết gốc của Grab để render màn chi tiết.

/// Sàn hỗ trợ. Khớp enum AppPlatform phía backend.
enum ExternalPlatform { grabFood, shopeeFood, unknown }

extension ExternalPlatformX on ExternalPlatform {
  String get apiValue {
    switch (this) {
      case ExternalPlatform.grabFood:
        return 'GRAB_FOOD';
      case ExternalPlatform.shopeeFood:
        return 'SHOPEE_FOOD';
      case ExternalPlatform.unknown:
        return 'UNKNOWN';
    }
  }

  String get label {
    switch (this) {
      case ExternalPlatform.grabFood:
        return 'GrabFood';
      case ExternalPlatform.shopeeFood:
        return 'ShopeeFood';
      case ExternalPlatform.unknown:
        return 'Khác';
    }
  }

  static ExternalPlatform fromApi(String? v) {
    switch (v) {
      case 'GRAB_FOOD':
        return ExternalPlatform.grabFood;
      case 'SHOPEE_FOOD':
        return ExternalPlatform.shopeeFood;
      default:
        return ExternalPlatform.unknown;
    }
  }
}

class ExternalOrderModel {
  final int id;
  final ExternalPlatform platform;
  final String externalId;
  final String displayId;
  final String? bookingCode;
  final String? deliveryStatus;
  final String? priceDisplay;
  final int? earningsAmount;
  final String? customerName;
  final int? itemCount;
  final int? externalCreatedAt; // epoch millis
  final bool posProcessed;

  const ExternalOrderModel({
    required this.id,
    required this.platform,
    required this.externalId,
    required this.displayId,
    this.bookingCode,
    this.deliveryStatus,
    this.priceDisplay,
    this.earningsAmount,
    this.customerName,
    this.itemCount,
    this.externalCreatedAt,
    this.posProcessed = false,
  });

  factory ExternalOrderModel.fromJson(Map<String, dynamic> j) => ExternalOrderModel(
        id: (j['id'] as num).toInt(),
        platform: ExternalPlatformX.fromApi(j['platform'] as String?),
        externalId: j['externalId'] as String? ?? '',
        displayId: j['displayId'] as String? ?? '',
        bookingCode: j['bookingCode'] as String?,
        deliveryStatus: j['deliveryStatus'] as String?,
        priceDisplay: j['priceDisplay'] as String?,
        earningsAmount: (j['earningsAmount'] as num?)?.toInt(),
        customerName: j['customerName'] as String?,
        itemCount: (j['itemCount'] as num?)?.toInt(),
        externalCreatedAt: (j['externalCreatedAt'] as num?)?.toInt(),
        posProcessed: j['posProcessed'] as bool? ?? false,
      );
}

// ══════════════════════════════════════════════════════════════════
// Chi tiết đơn (parse từ JSON gốc Grab: { "order": { ... } })
// ══════════════════════════════════════════════════════════════════

class ExternalOrderDetail {
  final String displayId;
  final String? bookingCode;
  final String? state;
  final String? paymentMethod;
  final String? eaterName;
  final String? driverName;
  final List<ExternalOrderItem> items;
  final String? subTotalDisplay;
  final String? promotionDisplay;
  final String? deliveryFeeDisplay;
  final String? totalDisplay;
  final String currencySymbol;

  const ExternalOrderDetail({
    required this.displayId,
    this.bookingCode,
    this.state,
    this.paymentMethod,
    this.eaterName,
    this.driverName,
    this.items = const [],
    this.subTotalDisplay,
    this.promotionDisplay,
    this.deliveryFeeDisplay,
    this.totalDisplay,
    this.currencySymbol = '₫',
  });

  /// Parse từ response GET /api/pos/external-orders/{id}/detail
  /// (chính là JSON gốc Grab: { "order": {...} }).
  factory ExternalOrderDetail.fromGrabJson(Map<String, dynamic> root) {
    final order = (root['order'] as Map?)?.cast<String, dynamic>() ?? const {};
    final eater = (order['eater'] as Map?)?.cast<String, dynamic>();
    final driver = (order['driver'] as Map?)?.cast<String, dynamic>();
    final itemInfo = (order['itemInfo'] as Map?)?.cast<String, dynamic>();
    final fare = (order['fare'] as Map?)?.cast<String, dynamic>();

    final rawItems = (itemInfo?['items'] as List?) ?? const [];
    final items = rawItems
        .whereType<Map>()
        .map((e) => ExternalOrderItem.fromGrabJson(e.cast<String, dynamic>()))
        .toList();

    return ExternalOrderDetail(
      displayId: order['displayID'] as String? ?? '',
      bookingCode: order['bookingCode'] as String?,
      state: order['state'] as String?,
      paymentMethod: order['paymentMethod'] as String?,
      eaterName: eater?['name'] as String?,
      driverName: driver?['name'] as String?,
      items: items,
      subTotalDisplay: fare?['subTotalDisplay'] as String?,
      promotionDisplay: fare?['promotionDisplay'] as String?,
      deliveryFeeDisplay: fare?['deliveryFeeDisplay'] as String?,
      totalDisplay: fare?['totalDisplay'] as String?,
      currencySymbol: fare?['currencySymbol'] as String? ?? '₫',
    );
  }
}

class ExternalOrderItem {
  final String name;
  final int quantity;
  final String? priceDisplay;
  final String? comment;
  final List<String> modifiers;
  final List<String> discounts;

  const ExternalOrderItem({
    required this.name,
    required this.quantity,
    this.priceDisplay,
    this.comment,
    this.modifiers = const [],
    this.discounts = const [],
  });

  factory ExternalOrderItem.fromGrabJson(Map<String, dynamic> j) {
    final fare = (j['fare'] as Map?)?.cast<String, dynamic>();

    final mods = <String>[];
    for (final g in (j['modifierGroups'] as List? ?? const [])) {
      if (g is! Map) continue;
      for (final m in (g['modifiers'] as List? ?? const [])) {
        if (m is Map && m['modifierName'] != null) {
          mods.add(m['modifierName'] as String);
        }
      }
    }

    final discounts = <String>[];
    for (final d in (j['discountInfo'] as List? ?? const [])) {
      if (d is Map && d['discountName'] != null) {
        discounts.add(d['discountName'] as String);
      }
    }

    return ExternalOrderItem(
      name: j['name'] as String? ?? '',
      quantity: (j['quantity'] as num?)?.toInt() ?? 1,
      priceDisplay: fare?['priceDisplay'] as String?,
      comment: (j['comment'] as String?)?.isEmpty == true
          ? null
          : j['comment'] as String?,
      modifiers: mods,
      discounts: discounts,
    );
  }
}
