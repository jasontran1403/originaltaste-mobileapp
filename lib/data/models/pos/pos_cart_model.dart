// lib/data/models/pos/pos_cart_model.dart

import 'package:originaltaste/data/models/pos/pos_product_model.dart';

class AddonItem {
  final int    ingredientId;
  final String ingredientName;
  final double baseAddonPrice;
  final double discountedAddonPrice;
  final int    quantity;

  const AddonItem({
    required this.ingredientId,
    required this.ingredientName,
    required this.baseAddonPrice,
    required this.discountedAddonPrice,
    required this.quantity,
  });

  AddonItem copyWith({int? quantity}) => AddonItem(
    ingredientId: ingredientId,
    ingredientName: ingredientName,
    baseAddonPrice: baseAddonPrice,
    discountedAddonPrice: discountedAddonPrice,
    quantity: quantity ?? this.quantity,
  );
}

class VariantGroupSelection {
  final int variantId;
  final String groupName;
  final bool isAddonGroup;

  final Map<int, int> selectedIngredients;
  final List<AddonItem>? addonItems;
  final Map<int, List<double>> unitWeightsMap;

  const VariantGroupSelection({
    required this.variantId,
    required this.groupName,
    required this.isAddonGroup,
    required this.selectedIngredients,
    this.addonItems,
    this.unitWeightsMap = const {},
  });

  VariantGroupSelection copyWith({
    Map<int, List<double>>? unitWeightsMap,
  }) =>
      VariantGroupSelection(
        variantId: variantId,
        groupName: groupName,
        isAddonGroup: isAddonGroup,
        selectedIngredients: selectedIngredients,
        addonItems: addonItems,
        unitWeightsMap: unitWeightsMap ?? this.unitWeightsMap,
      );

  double totalWeightFor(int ingredientId, double defaultDeductPerUnit) {
    final weights = unitWeightsMap[ingredientId];
    if (weights != null && weights.isNotEmpty) {
      return weights.fold(0.0, (s, w) => s + w);
    }
    final count = selectedIngredients[ingredientId] ?? 0;
    return count * defaultDeductPerUnit;
  }
}

// ==================== CARTITEM ====================

int _cartLineSeq = 0;

String _newCartLineId() =>
    '${DateTime.now().microsecondsSinceEpoch}_${_cartLineSeq++}';

class CartItem {
  /// ID duy nhất cho dòng giỏ hàng. KHÔNG đổi khi copyWith.
  final String lineId;

  final PosProductModel product;
  final PriceOption selectedPrice;
  final List<VariantGroupSelection> variantSelections;
  final int quantity;
  final String? note;

  /// GIÁ GHI ĐÈ CHO ĐƠN APP (quan trọng nhất)
  final double? overriddenUnitPrice;

  /// Ý 2: bán xé lẻ — dòng này là hàng xé lẻ, giá nhập tay.
  final bool looseSale;

  /// Số lượng xé lẻ theo đơn vị nhỏ nhất (2 miếng / 0.25 kg...).
  final double? looseQuantity;

  /// Đơn vị nhỏ nhất khi xé lẻ ("Miếng" / "Kg"...).
  final String? looseUnit;

  /// Đơn vị chính của nguyên liệu ("Túi" / "Kg"...) — dùng để hiển thị/bill.
  final String? looseMainUnit;

  /// Nguyên liệu được xé lẻ (để cart hiển thị đúng dòng nguyên liệu).
  final int? looseIngredientId;

  /// Phase 6.2 — Lựa chọn hiển thị combo trên hóa đơn (chỉ áp cho món combo).
  /// null = chưa hỏi; sẽ default MERGED khi tạo đơn.
  /// "MERGED" = 1 dòng HĐ kèm "(NL1 x1, NL2 x2, ...)"
  /// "SPLIT"  = N dòng HĐ, mỗi NL 1 dòng (theo template combo)
  final String? comboSplitMode;

  CartItem({
    String? lineId,
    required this.product,
    required this.selectedPrice,
    required this.variantSelections,
    required this.quantity,
    this.note,
    this.overriddenUnitPrice,
    this.looseSale = false,
    this.looseQuantity,
    this.looseUnit,
    this.looseMainUnit,
    this.looseIngredientId,
    this.comboSplitMode,
  }) : lineId = lineId ?? _newCartLineId();

  /// Giá thực tế sẽ gửi lên server
  double get finalUnitPrice {
    if (overriddenUnitPrice != null && overriddenUnitPrice! > 0) {
      return overriddenUnitPrice!;
    }
    return selectedPrice.price;
  }

  double get addonPerUnit {
    double total = 0;
    for (final sel in variantSelections) {
      if (!sel.isAddonGroup || sel.addonItems == null) continue;
      for (final a in sel.addonItems!) {
        total += a.discountedAddonPrice * a.quantity;
      }
    }
    return total;
  }

  double get subtotal => (finalUnitPrice + addonPerUnit) * quantity;

  // ── Ý 2: helper cho hàng xé lẻ ────────────────────────────────

  bool get canEditQuantity => !looseSale;
  bool get canEditWeight => !looseSale;

  static String fmtLooseAmount(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v
        .toStringAsFixed(3)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  String? get looseLabel {
    if (!looseSale || looseQuantity == null || looseQuantity! <= 0) return null;
    final unit = (looseUnit ?? '').trim();
    final amount = fmtLooseAmount(looseQuantity!);
    return unit.isEmpty ? amount : '$amount $unit';
  }

  CartItem copyWith({
    PriceOption? selectedPrice,
    int? quantity,
    String? note,
    List<VariantGroupSelection>? variantSelections,
    double? overriddenUnitPrice,
    bool? looseSale,
    double? looseQuantity,
    String? looseUnit,
    String? looseMainUnit,
    int? looseIngredientId,
    String? comboSplitMode,
  }) =>
      CartItem(
        lineId: lineId,
        product: product,
        selectedPrice: selectedPrice ?? this.selectedPrice,
        variantSelections: variantSelections ?? this.variantSelections,
        quantity: quantity ?? this.quantity,
        note: note ?? this.note,
        overriddenUnitPrice: overriddenUnitPrice ?? this.overriddenUnitPrice,
        looseSale: looseSale ?? this.looseSale,
        looseQuantity: looseQuantity ?? this.looseQuantity,
        looseUnit: looseUnit ?? this.looseUnit,
        looseMainUnit: looseMainUnit ?? this.looseMainUnit,
        looseIngredientId: looseIngredientId ?? this.looseIngredientId,
        comboSplitMode: comboSplitMode ?? this.comboSplitMode,
      );
}
