// lib/data/models/pos/pos_draft_models.dart
//
// THAY ĐỔI:
//  - Thêm ingredientDeductMap vào VariantGroupDraft
//  - Giá addon RIÊNG của từng nguyên liệu trong món này, TÁCH THEO KÊNH BÁN:
//    ingredientAddonPriceMap        → giá tại quán
//    ingredientAddonPriceShopeeMap  → giá ShopeeFood
//    ingredientAddonPriceGrabMap    → giá GrabFood
//    ingredientAddonPriceXanhSmMap  → giá Xanh SM Ngon
//    Không có key = chưa set, server sẽ fallback về giá tại quán rồi giá NL.

import 'package:originaltaste/data/models/pos/pos_product_model.dart';
import 'package:originaltaste/data/models/pos/combo_line_template_model.dart';

// ── VariantGroupDraft ─────────────────────────────────────────────────────────

class VariantGroupDraft {
  final String           name;
  final num              minSelect;
  final num              maxSelect;
  final bool             allowRepeat;
  final List<int>        ingredientIds;
  final Map<int, num>?   ingredientQuantities;

  /// Định lượng mặc định (stockDeductPerUnit) cho từng ingredient.
  /// Key = ingredientId, Value = deductPerUnit (VD: 0.2 cho 200g/miếng).
  /// null = tất cả dùng 1.0.
  final Map<int, double>? ingredientDeductMap;

  /// Giá addon TẠI QUÁN cho từng ingredient TRONG món này.
  /// Key = ingredientId, Value = giá bán (cho phép 0 = tặng kèm).
  /// Chỉ có ý nghĩa với nhóm addon.
  final Map<int, double>? ingredientAddonPriceMap;

  /// Giá addon bán trên ShopeeFood.
  final Map<int, double>? ingredientAddonPriceShopeeMap;

  /// Giá addon bán trên GrabFood.
  final Map<int, double>? ingredientAddonPriceGrabMap;

  /// Giá addon bán trên Xanh SM Ngon.
  final Map<int, double>? ingredientAddonPriceXanhSmMap;

  /// COMBO — giá tính hóa đơn OFFLINE (tại quán) của từng lựa chọn (trọng số).
  /// Key = ingredientId, Value = giá. Không có key / 0 = đi kèm, không ra dòng HĐ.
  final Map<int, double>? ingredientComboPriceMap;

  /// COMBO — giá tính hóa đơn theo kênh app (nếu món bán kênh đó).
  final Map<int, double>? ingredientComboPriceShopeeMap;
  final Map<int, double>? ingredientComboPriceGrabMap;
  final Map<int, double>? ingredientComboPriceXanhSmMap;

  /// COMBO — nhóm hóa đơn cho từng lựa chọn.
  /// Key = ingredientId, Value = tên nhóm. Các lựa chọn cùng value → gộp 1 dòng HĐ.
  /// Không có key / rỗng = dòng HĐ riêng biệt. Báo cáo dùng tên gốc.
  final Map<int, String>? ingredientComboInvoiceGroupMap;

  /// COMBO — số phần hiển thị trên dòng HĐ gộp.
  /// Key = ingredientId, Value = qty. Tất cả ingredient cùng group sẽ cùng giá trị.
  final Map<int, int>? ingredientComboInvoiceGroupQtyMap;

  /// Phase 6 — Combo template refs. Key = ingredientId.
  final Map<int, int>? ingredientTemplateIdMap;
  final Map<int, int>? ingredientTemplateMemberIdMap;

  /// Phase 6.1 — Nếu set, gửi slot thay vì ingredient (combo).
  final List<VariantTemplateSlotDraft>? templateSlots;

  final int? existingId;

  const VariantGroupDraft({
    required this.name,
    required this.minSelect,
    required this.maxSelect,
    required this.allowRepeat,
    required this.ingredientIds,
    this.ingredientQuantities,
    this.ingredientDeductMap,
    this.ingredientAddonPriceMap,
    this.ingredientAddonPriceShopeeMap,
    this.ingredientAddonPriceGrabMap,
    this.ingredientAddonPriceXanhSmMap,
    this.ingredientComboPriceMap,
    this.ingredientComboPriceShopeeMap,
    this.ingredientComboPriceGrabMap,
    this.ingredientComboPriceXanhSmMap,
    this.ingredientComboInvoiceGroupMap,
    this.ingredientComboInvoiceGroupQtyMap,
    this.ingredientTemplateIdMap,
    this.ingredientTemplateMemberIdMap,
    this.templateSlots,
    this.existingId,
  });

  /// Build body gửi lên server khi tạo / update variant
  Map<String, dynamic> toBody({required int productId}) {
    return {
      'productId':    productId,
      'groupName':    name,
      'minSelect':    minSelect,
      'maxSelect':    maxSelect,
      'allowRepeat':  allowRepeat,
      'isAddonGroup': false,
      // Phase 6.1 — ưu tiên templateSlots nếu có
      if (templateSlots != null && templateSlots!.isNotEmpty)
        'templateSlots': templateSlots!.map((s) => s.toJson()).toList(),
      'ingredients':  ingredientIds.map((id) {
        final qty         = ingredientQuantities?[id] ?? 1;
        final deductPerUnit = ingredientDeductMap?[id] ?? 1.0;
        final comboPrice  = ingredientComboPriceMap?[id];
        final comboShopee = ingredientComboPriceShopeeMap?[id];
        final comboGrab   = ingredientComboPriceGrabMap?[id];
        final comboXanhSm = ingredientComboPriceXanhSmMap?[id];
        final comboInvGroup = ingredientComboInvoiceGroupMap?[id]?.trim();
        final comboInvGroupQty = ingredientComboInvoiceGroupQtyMap?[id];
        final templateId = ingredientTemplateIdMap?[id];
        final templateMemberId = ingredientTemplateMemberIdMap?[id];
        return {
          'ingredientId':       id,
          'maxSelectableCount': qty,
          'stockDeductPerUnit': deductPerUnit,
          if (comboPrice != null) 'comboPrice': comboPrice,
          if (comboShopee != null) 'comboPriceShopee': comboShopee,
          if (comboGrab != null) 'comboPriceGrab': comboGrab,
          if (comboXanhSm != null) 'comboPriceXanhSm': comboXanhSm,
          // Chỉ gửi group khi có giá offline > 0 và tên nhóm không rỗng.
          if (comboPrice != null && comboPrice > 0 &&
              comboInvGroup != null && comboInvGroup.isNotEmpty) ...<String, dynamic>{
            'comboInvoiceGroup': comboInvGroup,
            if (comboInvGroupQty != null && comboInvGroupQty > 0)
              'comboInvoiceGroupQty': comboInvGroupQty,
          },
          // Phase 6: nếu có template, BE sẽ auto-override các field HĐ ở trên
          if (templateId != null) 'templateId': templateId,
          if (templateMemberId != null) 'templateMemberId': templateMemberId,
        };
      }).toList(),
    };
  }

  /// Tạo từ PosVariantModel (khi edit)
  static VariantGroupDraft fromModel(PosVariantModel v) {
    return VariantGroupDraft(
      name:         v.groupName,
      minSelect:    v.minSelect,
      maxSelect:    v.maxSelect,
      allowRepeat:  v.allowRepeat,
      ingredientIds: v.ingredients.map((vi) => vi.ingredientId).toList(),
      ingredientQuantities: {
        for (final vi in v.ingredients)
          vi.ingredientId: vi.maxSelectableCount ?? 1,
      },
      ingredientDeductMap: {
        for (final vi in v.ingredients)
          vi.ingredientId: vi.stockDeductPerUnit,
      },
      ingredientAddonPriceMap: {
        for (final vi in v.ingredients)
          if (vi.addonPriceOverride != null)
            vi.ingredientId: vi.addonPriceOverride!,
      },
      ingredientAddonPriceShopeeMap: {
        for (final vi in v.ingredients)
          if (vi.addonPriceShopee != null)
            vi.ingredientId: vi.addonPriceShopee!,
      },
      ingredientAddonPriceGrabMap: {
        for (final vi in v.ingredients)
          if (vi.addonPriceGrab != null)
            vi.ingredientId: vi.addonPriceGrab!,
      },
      ingredientAddonPriceXanhSmMap: {
        for (final vi in v.ingredients)
          if (vi.addonPriceXanhSm != null)
            vi.ingredientId: vi.addonPriceXanhSm!,
      },
      ingredientComboPriceMap: {
        for (final vi in v.ingredients)
          if (vi.comboPrice != null)
            vi.ingredientId: vi.comboPrice!,
      },
      ingredientComboPriceShopeeMap: {
        for (final vi in v.ingredients)
          if (vi.comboPriceShopee != null)
            vi.ingredientId: vi.comboPriceShopee!,
      },
      ingredientComboPriceGrabMap: {
        for (final vi in v.ingredients)
          if (vi.comboPriceGrab != null)
            vi.ingredientId: vi.comboPriceGrab!,
      },
      ingredientComboPriceXanhSmMap: {
        for (final vi in v.ingredients)
          if (vi.comboPriceXanhSm != null)
            vi.ingredientId: vi.comboPriceXanhSm!,
      },
      ingredientComboInvoiceGroupMap: {
        for (final vi in v.ingredients)
          if (vi.comboInvoiceGroup != null && vi.comboInvoiceGroup!.trim().isNotEmpty)
            vi.ingredientId: vi.comboInvoiceGroup!.trim(),
      },
      ingredientComboInvoiceGroupQtyMap: {
        for (final vi in v.ingredients)
          if (vi.comboInvoiceGroupQty != null && vi.comboInvoiceGroupQty! > 0)
            vi.ingredientId: vi.comboInvoiceGroupQty!,
      },
      ingredientTemplateIdMap: {
        for (final vi in v.ingredients)
          if (vi.templateId != null)
            vi.ingredientId: vi.templateId!,
      },
      ingredientTemplateMemberIdMap: {
        for (final vi in v.ingredients)
          if (vi.templateMemberId != null)
            vi.ingredientId: vi.templateMemberId!,
      },
      // Phase 6.1 — restore templateSlots
      templateSlots: v.templateSlots.isEmpty
          ? null
          : v.templateSlots.map((s) => VariantTemplateSlotDraft(
        templateId: s.templateId,
        overrideQty: s.overrideQty,
        maxSelect: s.maxSelect,
        displayOrder: s.displayOrder,
        templateName: s.templateName,
        templateTypeApi: _typeToApi(s.templateType),
        memberCount: s.memberCount,
      )).toList(),
      existingId: v.id,
    );
  }
}

String _typeToApi(TemplateType t) {
  switch (t) {
    case TemplateType.group: return 'GROUP';
    case TemplateType.pool: return 'POOL';
    case TemplateType.single: return 'SINGLE';
  }
}

/// Phase 6.1 — Slot trong draft variant (FE state).
class VariantTemplateSlotDraft {
  final int templateId;
  int overrideQty;
  int? maxSelect;
  final int displayOrder;
  // Preview fields (không gửi lên BE, chỉ hiển thị UI)
  final String templateName;
  final String templateTypeApi;  // 'SINGLE'|'GROUP'|'POOL'
  final int memberCount;

  VariantTemplateSlotDraft({
    required this.templateId,
    this.overrideQty = 1,
    this.maxSelect,
    required this.displayOrder,
    this.templateName = '',
    this.templateTypeApi = 'SINGLE',
    this.memberCount = 1,
  });

  Map<String, dynamic> toJson() => {
    'templateId': templateId,
    'overrideQty': overrideQty,
    if (maxSelect != null) 'maxSelect': maxSelect,
    'displayOrder': displayOrder,
  };
}

// ── AddonGroupDraft ───────────────────────────────────────────────────────────

class AddonGroupDraft {
  final String    name;
  final List<int> ingredientIds;

  /// Định lượng mặc định cho addon ingredients (stockDeductPerUnit)
  /// Key = ingredientId, Value = deductPerUnit
  /// null = tất cả dùng 1.0
  final Map<int, double>? ingredientDeductMap;

  /// Giá addon TẠI QUÁN của món này cho từng nguyên liệu.
  final Map<int, double>? ingredientAddonPriceMap;

  /// Giá addon trên ShopeeFood.
  final Map<int, double>? ingredientAddonPriceShopeeMap;

  /// Giá addon trên GrabFood.
  final Map<int, double>? ingredientAddonPriceGrabMap;

  /// Giá addon trên Xanh SM Ngon.
  final Map<int, double>? ingredientAddonPriceXanhSmMap;

  final int?      existingId;

  const AddonGroupDraft({
    required this.name,
    required this.ingredientIds,
    this.ingredientDeductMap,
    this.ingredientAddonPriceMap,
    this.ingredientAddonPriceShopeeMap,
    this.ingredientAddonPriceGrabMap,
    this.ingredientAddonPriceXanhSmMap,
    this.existingId,
  });

  Map<String, dynamic> toBody({required int productId}) {
    return {
      'productId':    productId,
      'groupName':    name,
      'minSelect':    0,
      'maxSelect':    999,
      'allowRepeat':  false,
      'isAddonGroup': true,
      'ingredients':  ingredientIds.map((id) {
        final deductPerUnit = ingredientDeductMap?[id] ?? 1.0;
        return {
          'ingredientId':       id,
          'maxSelectableCount': 1,
          'stockDeductPerUnit': deductPerUnit,
          // null → server hiểu là "chưa set", sẽ fallback khi bán
          'addonPrice':         ingredientAddonPriceMap?[id],
          'addonPriceShopee':   ingredientAddonPriceShopeeMap?[id],
          'addonPriceGrab':     ingredientAddonPriceGrabMap?[id],
          'addonPriceXanhSm':   ingredientAddonPriceXanhSmMap?[id],
        };
      }).toList(),
    };
  }

  static AddonGroupDraft fromVariant(VariantGroupDraft v) => AddonGroupDraft(
    name:         v.name,
    ingredientIds: v.ingredientIds,
    ingredientDeductMap: v.ingredientDeductMap,
    ingredientAddonPriceMap: v.ingredientAddonPriceMap,
    ingredientAddonPriceShopeeMap: v.ingredientAddonPriceShopeeMap,
    ingredientAddonPriceGrabMap: v.ingredientAddonPriceGrabMap,
    ingredientAddonPriceXanhSmMap: v.ingredientAddonPriceXanhSmMap,
    existingId:   v.existingId,
  );

  /// Chuyển ngược về VariantGroupDraft để mở lại sheet cấu hình khi sửa.
  VariantGroupDraft toVariantDraft() => VariantGroupDraft(
    name:         name,
    minSelect:    0,
    maxSelect:    ingredientIds.length,
    allowRepeat:  false,
    ingredientIds: ingredientIds,
    ingredientDeductMap: ingredientDeductMap,
    ingredientAddonPriceMap: ingredientAddonPriceMap,
    ingredientAddonPriceShopeeMap: ingredientAddonPriceShopeeMap,
    ingredientAddonPriceGrabMap: ingredientAddonPriceGrabMap,
    ingredientAddonPriceXanhSmMap: ingredientAddonPriceXanhSmMap,
    existingId:   existingId,
  );

  static AddonGroupDraft fromModel(PosVariantModel v) => AddonGroupDraft(
    name:         v.groupName,
    ingredientIds: v.ingredients.map((vi) => vi.ingredientId).toList(),
    ingredientDeductMap: {
      for (final vi in v.ingredients)
        vi.ingredientId: vi.stockDeductPerUnit,
    },
    ingredientAddonPriceMap: {
      for (final vi in v.ingredients)
        if (vi.addonPriceOverride != null)
          vi.ingredientId: vi.addonPriceOverride!,
    },
    ingredientAddonPriceShopeeMap: {
      for (final vi in v.ingredients)
        if (vi.addonPriceShopee != null)
          vi.ingredientId: vi.addonPriceShopee!,
    },
    ingredientAddonPriceGrabMap: {
      for (final vi in v.ingredients)
        if (vi.addonPriceGrab != null)
          vi.ingredientId: vi.addonPriceGrab!,
    },
    ingredientAddonPriceXanhSmMap: {
      for (final vi in v.ingredients)
        if (vi.addonPriceXanhSm != null)
          vi.ingredientId: vi.addonPriceXanhSm!,
    },
    existingId:   v.id,
  );
}
