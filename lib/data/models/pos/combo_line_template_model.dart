/// Model cho ComboLineTemplate (Phase 6 + 6.1)
///
/// 3 loại template:
///  - SINGLE: 1 member, tự tạo khi tạo ingredient
///  - GROUP : N member gộp 1 dòng HĐ (dùng template.name)
///  - POOL  : N member thành N dòng HĐ riêng; mỗi NL có giá + tên override riêng
enum TemplateType { single, group, pool }

TemplateType _parseType(String? s) {
  switch ((s ?? '').toUpperCase()) {
    case 'GROUP': return TemplateType.group;
    case 'POOL': return TemplateType.pool;
    default: return TemplateType.single;
  }
}

String templateTypeApi(TemplateType t) {
  switch (t) {
    case TemplateType.group: return 'GROUP';
    case TemplateType.pool: return 'POOL';
    case TemplateType.single: return 'SINGLE';
  }
}

String templateTypeLabel(TemplateType t) {
  switch (t) {
    case TemplateType.group: return 'Gộp (GROUP)';
    case TemplateType.pool: return 'Pool nhiều NL';
    case TemplateType.single: return 'Đơn (SINGLE)';
  }
}

class ComboLineTemplateModel {
  final int id;
  final String name;
  final TemplateType type;
  final double linePrice;
  final int? vatPercent;
  final int? groupQty;        // deprecated
  final bool isActive;
  final bool inUse;
  final List<ComboLineTemplateMemberModel> members;

  ComboLineTemplateModel({
    required this.id,
    required this.name,
    required this.type,
    required this.linePrice,
    this.vatPercent,
    this.groupQty,
    required this.isActive,
    required this.inUse,
    required this.members,
  });

  factory ComboLineTemplateModel.fromJson(Map<String, dynamic> json) =>
      ComboLineTemplateModel(
        id: (json['id'] as num).toInt(),
        name: json['name'] as String,
        type: _parseType(json['type'] as String?),
        linePrice: (json['linePrice'] as num?)?.toDouble() ?? 0,
        vatPercent: (json['vatPercent'] as num?)?.toInt(),
        groupQty: (json['groupQty'] as num?)?.toInt(),
        isActive: (json['isActive'] as bool?) ?? true,
        inUse: (json['inUse'] as bool?) ?? false,
        members: ((json['members'] as List?) ?? const [])
            .map((e) =>
            ComboLineTemplateMemberModel.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ComboLineTemplateMemberModel {
  final int id;
  final int ingredientId;
  final String ingredientName;
  final String? ingredientUnit;
  final double quantityPerPortion;
  final double linePriceShare;                // giá tại quán (offline)
  final int displayOrder;
  final String? invoiceNameOverride;   // POOL only
  final int? vatPercent;               // POOL only; SINGLE/GROUP: null
  // Phase 7 — giá theo app (null = chưa set, fallback về linePriceShare)
  final double? linePriceShareShopee;
  final double? linePriceShareGrab;
  final double? linePriceShareXanhSm;

  ComboLineTemplateMemberModel({
    required this.id,
    required this.ingredientId,
    required this.ingredientName,
    this.ingredientUnit,
    required this.quantityPerPortion,
    required this.linePriceShare,
    required this.displayOrder,
    this.invoiceNameOverride,
    this.vatPercent,
    this.linePriceShareShopee,
    this.linePriceShareGrab,
    this.linePriceShareXanhSm,
  });

  factory ComboLineTemplateMemberModel.fromJson(Map<String, dynamic> json) =>
      ComboLineTemplateMemberModel(
        id: (json['id'] as num).toInt(),
        ingredientId: (json['ingredientId'] as num).toInt(),
        ingredientName: (json['ingredientName'] as String?) ?? '',
        ingredientUnit: json['ingredientUnit'] as String?,
        quantityPerPortion:
        (json['quantityPerPortion'] as num?)?.toDouble() ?? 1,
        linePriceShare: (json['linePriceShare'] as num?)?.toDouble() ?? 0,
        displayOrder: (json['displayOrder'] as num?)?.toInt() ?? 0,
        invoiceNameOverride: json['invoiceNameOverride'] as String?,
        vatPercent: (json['vatPercent'] as num?)?.toInt(),
        linePriceShareShopee: (json['linePriceShareShopee'] as num?)?.toDouble(),
        linePriceShareGrab: (json['linePriceShareGrab'] as num?)?.toDouble(),
        linePriceShareXanhSm: (json['linePriceShareXanhSm'] as num?)?.toDouble(),
      );
}

/// Request body cho tạo/sửa template
class CreateComboLineTemplateRequest {
  final String name;
  final TemplateType type;
  final double linePrice;
  final int? vatPercent;
  final int? groupQty;
  final bool isActive;
  final List<MemberInput> members;

  CreateComboLineTemplateRequest({
    required this.name,
    required this.type,
    required this.linePrice,
    this.vatPercent,
    this.groupQty,
    this.isActive = true,
    required this.members,
  });

  Map<String, dynamic> toJson() => {
    'name': name,
    'type': templateTypeApi(type),
    'linePrice': linePrice,
    if (vatPercent != null) 'vatPercent': vatPercent,
    if (groupQty != null) 'groupQty': groupQty,
    'isActive': isActive,
    'members': members.map((m) => m.toJson()).toList(),
  };
}

class MemberInput {
  final int ingredientId;
  final double quantityPerPortion;
  final double linePriceShare;                // giá tại quán (offline)
  final int displayOrder;
  final String? invoiceNameOverride;
  final int? vatPercent;      // POOL only
  // Phase 7 — giá app (null = chưa set, BE fallback về linePriceShare)
  final double? linePriceShareShopee;
  final double? linePriceShareGrab;
  final double? linePriceShareXanhSm;

  MemberInput({
    required this.ingredientId,
    required this.quantityPerPortion,
    required this.linePriceShare,
    required this.displayOrder,
    this.invoiceNameOverride,
    this.vatPercent,
    this.linePriceShareShopee,
    this.linePriceShareGrab,
    this.linePriceShareXanhSm,
  });

  Map<String, dynamic> toJson() => {
    'ingredientId': ingredientId,
    'quantityPerPortion': quantityPerPortion,
    'linePriceShare': linePriceShare,
    'displayOrder': displayOrder,
    if (invoiceNameOverride != null && invoiceNameOverride!.isNotEmpty)
      'invoiceNameOverride': invoiceNameOverride,
    if (vatPercent != null) 'vatPercent': vatPercent,
    if (linePriceShareShopee != null) 'linePriceShareShopee': linePriceShareShopee,
    if (linePriceShareGrab != null) 'linePriceShareGrab': linePriceShareGrab,
    if (linePriceShareXanhSm != null) 'linePriceShareXanhSm': linePriceShareXanhSm,
  };
}

/// Model slot biến thể (Phase 6.1 — response)
class PosVariantTemplateSlotModel {
  final int id;
  final int templateId;
  final String templateName;
  final TemplateType templateType;
  final int overrideQty;
  final int? maxSelect;
  final int displayOrder;
  final int memberCount;

  PosVariantTemplateSlotModel({
    required this.id,
    required this.templateId,
    required this.templateName,
    required this.templateType,
    required this.overrideQty,
    this.maxSelect,
    required this.displayOrder,
    required this.memberCount,
  });

  factory PosVariantTemplateSlotModel.fromJson(Map<String, dynamic> j) =>
      PosVariantTemplateSlotModel(
        id: (j['id'] as num).toInt(),
        templateId: (j['templateId'] as num).toInt(),
        templateName: (j['templateName'] as String?) ?? '',
        templateType: _parseType(j['templateType'] as String?),
        overrideQty: (j['overrideQty'] as num?)?.toInt() ?? 1,
        maxSelect: (j['maxSelect'] as num?)?.toInt(),
        displayOrder: (j['displayOrder'] as num?)?.toInt() ?? 0,
        memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
      );
}

/// Input để FE gửi slot lên BE khi save variant
class TemplateSlotInput {
  final int templateId;
  final int overrideQty;
  final int? maxSelect;
  final int displayOrder;

  TemplateSlotInput({
    required this.templateId,
    this.overrideQty = 1,
    this.maxSelect,
    required this.displayOrder,
  });

  Map<String, dynamic> toJson() => {
    'templateId': templateId,
    'overrideQty': overrideQty,
    if (maxSelect != null) 'maxSelect': maxSelect,
    'displayOrder': displayOrder,
  };
}