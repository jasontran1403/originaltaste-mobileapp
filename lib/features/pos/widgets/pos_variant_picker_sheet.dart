// lib/features/pos/widgets/pos_variant_picker_sheet.dart
//
// CẬP NHẬT:
//  - Addon ingredients giờ cũng có field "Định lượng mặc định" (stockDeductPerUnit)
//  - Map<int, TextEditingController> _deductCtrls quản lý input cho cả variant và addon
//  - Khi tạo AddonGroupDraft, truyền ingredientDeductMap
//  - MỚI: mỗi addon có 4 ô giá theo KÊNH BÁN
//    (Tại quán / ShopeeFood / GrabFood / Xanh SM).
//    Khi thêm addon, cả 3 ô tự điền giá mặc định của nguyên liệu; sửa ô nào thì
//    kênh đó bán theo giá mới. Giá app thường cao hơn giá tại quán.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../data/models/pos/pos_draft_models.dart';
import '../../../data/models/pos/combo_line_template_model.dart';
import '../../../services/pos_service.dart';
import '_pos_form_helpers.dart';

class PosVariantPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> ingredients;
  final bool isDark;
  final bool isAddon;
  final VariantGroupDraft? existing;

  /// true = món thuộc combo → nhóm KHÔNG phải addon cần set giá tính hóa đơn
  /// cho mỗi lựa chọn.
  final bool isCombo;

  /// Món có bán trên các kênh app không → combo phải set giá cho kênh đó.
  final bool sellShopee;
  final bool sellGrab;
  final bool sellXanhSm;

  const PosVariantPickerSheet({
    super.key,
    required this.ingredients,
    required this.isDark,
    required this.isAddon,
    this.existing,
    this.isCombo = false,
    this.sellShopee = false,
    this.sellGrab = false,
    this.sellXanhSm = false,
  });

  static Future<VariantGroupDraft?> show(
      BuildContext context, {
        required List<Map<String, dynamic>> ingredients,
        required bool isDark,
        required bool isAddon,
        VariantGroupDraft? existing,
        bool isCombo = false,
        bool sellShopee = false,
        bool sellGrab = false,
        bool sellXanhSm = false,
      }) async {
    return showModalBottomSheet<VariantGroupDraft>(
      context:            context,
      isScrollControlled: true,
      useSafeArea:        true,
      backgroundColor:    Colors.transparent,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      builder: (_) => PosVariantPickerSheet(
        ingredients: ingredients,
        isDark:      isDark,
        isAddon:     isAddon,
        existing:    existing,
        isCombo:     isCombo,
        sellShopee:  sellShopee,
        sellGrab:    sellGrab,
        sellXanhSm:  sellXanhSm,
      ),
    );
  }

  /// Nhóm này có cần set giá combo (combo + không phải addon).
  bool get needsComboPrice => isCombo && !isAddon;

  @override
  State<PosVariantPickerSheet> createState() => _PosVariantPickerSheetState();
}

class _PosVariantPickerSheetState extends State<PosVariantPickerSheet> {
  final _nameCtrl   = TextEditingController();
  int  _minSelect   = 1;
  int  _maxSelect   = 1;
  bool _allowRepeat = false;

  final Map<int, int>    _qtyMap    = {};  // ingredientId → qty (variant count)
  final Map<int, TextEditingController> _deductCtrls = {}; // ingredientId → deduct ctrl
  // ingredientId → giá addon theo từng KÊNH BÁN
  final Map<int, TextEditingController> _priceCtrls       = {}; // tại quán
  final Map<int, TextEditingController> _priceShopeeCtrls = {}; // ShopeeFood
  final Map<int, TextEditingController> _priceGrabCtrls   = {}; // GrabFood
  final Map<int, TextEditingController> _priceXanhSmCtrls = {}; // Xanh SM Ngon
  final Map<int, TextEditingController> _comboPriceCtrls  = {}; // COMBO: giá tính HĐ (offline)
  final Map<int, TextEditingController> _comboShopeeCtrls = {}; // COMBO: giá HĐ ShopeeFood
  final Map<int, TextEditingController> _comboGrabCtrls   = {}; // COMBO: giá HĐ GrabFood
  final Map<int, TextEditingController> _comboXanhSmCtrls = {}; // COMBO: giá HĐ Xanh SM

  // Kênh đang set giá combo: 'offline' | 'shopee' | 'grab' | 'xanhsm'
  String _comboChannel = 'offline';

  // Giữ lại các mốc giá theo từng kênh để không mất khi mở lại sheet,
  // kể cả mốc giá đang không có món nào (rỗng).
  final Map<String, List<double>> _comboBucketsByChannel = {};

  // COMBO — nhóm hóa đơn theo ingredientId.
  // Value = tên nhóm. Các ingredient cùng value → gộp 1 dòng HĐ.
  // Trống / không có key = dòng HĐ riêng biệt. Không theo kênh.
  // Chỉ set cho lựa chọn có giá > 0.
  final Map<int, String> _comboInvoiceGroups = {};
  // COMBO — số phần hiển thị trên dòng HĐ gộp.
  // Key = ingredientId, Value = qty. Tất cả ingredient cùng group cùng giá trị.
  final Map<int, int> _comboInvoiceGroupQtys = {};

  // Phase 6 — Template refs: ingredientId → template/member đã chọn.
  // Khi có → BE sẽ auto-populate các field HĐ, các field cục bộ bị ignore.
  final Map<int, int> _templateIds = {};
  final Map<int, int> _templateMemberIds = {};
  final Map<int, String> _templateNames = {};

  // Phase 6.1 — Slot-based mode (combo).
  // Nếu list này không empty, FE gửi templateSlots lên BE thay vì ingredients.
  final List<VariantTemplateSlotDraft> _slots = [];

  /// Các kênh combo cần set giá: luôn có offline + kênh app mà món có bán.
  List<String> get _comboChannels => [
    'offline',
    if (widget.sellShopee) 'shopee',
    if (widget.sellGrab) 'grab',
    if (widget.sellXanhSm) 'xanhsm',
  ];

  String _comboChannelLabel(String ch) => const {
    'offline': 'Tại quán',
    'shopee': 'ShopeeFood',
    'grab': 'GrabFood',
    'xanhsm': 'Xanh SM',
  }[ch] ?? ch;

  Map<int, TextEditingController> _comboCtrlsFor(String ch) {
    switch (ch) {
      case 'shopee': return _comboShopeeCtrls;
      case 'grab':   return _comboGrabCtrls;
      case 'xanhsm': return _comboXanhSmCtrls;
      default:       return _comboPriceCtrls;
    }
  }

  Map<int, TextEditingController> get _activeComboCtrls => _comboCtrlsFor(_comboChannel);

  int get _totalSelected => _qtyMap.values.fold(0, (s, q) => s + q);
  Set<int> get _selectedIds =>
      _qtyMap.entries.where((e) => e.value > 0).map((e) => e.key).toSet();

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _minSelect     = e.minSelect.toInt();
      _maxSelect     = e.maxSelect.toInt();
      _allowRepeat   = e.allowRepeat;
      for (final id in e.ingredientIds) {
        _qtyMap[id] = (e.ingredientQuantities?[id] ?? 1).toInt();
        // Load deduct từ existing nếu có
        final existing_deduct = e.ingredientDeductMap?[id] ?? 1.0;
        _deductCtrls[id] = TextEditingController(
          text: _formatDeduct(existing_deduct),
        );
        // Chưa set giá → điền sẵn giá mặc định của nguyên liệu
        final def = _defaultAddonPrice(id);
        _priceCtrls[id] = TextEditingController(
          text: _formatMoneyInput(e.ingredientAddonPriceMap?[id] ?? def),
        );
        _priceShopeeCtrls[id] = TextEditingController(
          text: _formatMoneyInput(e.ingredientAddonPriceShopeeMap?[id] ?? def),
        );
        _priceGrabCtrls[id] = TextEditingController(
          text: _formatMoneyInput(e.ingredientAddonPriceGrabMap?[id] ?? def),
        );
        _priceXanhSmCtrls[id] = TextEditingController(
          text: _formatMoneyInput(e.ingredientAddonPriceXanhSmMap?[id] ?? def),
        );
        // COMBO: giá tính hóa đơn theo từng kênh (để trống = đi kèm/chưa set)
        _comboPriceCtrls[id] = TextEditingController(
          text: e.ingredientComboPriceMap?[id] != null
              ? _formatMoneyInput(e.ingredientComboPriceMap![id]!) : '',
        );
        _comboShopeeCtrls[id] = TextEditingController(
          text: e.ingredientComboPriceShopeeMap?[id] != null
              ? _formatMoneyInput(e.ingredientComboPriceShopeeMap![id]!) : '',
        );
        _comboGrabCtrls[id] = TextEditingController(
          text: e.ingredientComboPriceGrabMap?[id] != null
              ? _formatMoneyInput(e.ingredientComboPriceGrabMap![id]!) : '',
        );
        _comboXanhSmCtrls[id] = TextEditingController(
          text: e.ingredientComboPriceXanhSmMap?[id] != null
              ? _formatMoneyInput(e.ingredientComboPriceXanhSmMap![id]!) : '',
        );
        // COMBO: nhóm hóa đơn. Chỉ nạp khi có giá trị.
        final grp = e.ingredientComboInvoiceGroupMap?[id];
        if (grp != null && grp.trim().isNotEmpty) {
          _comboInvoiceGroups[id] = grp.trim();
        }
        final gQty = e.ingredientComboInvoiceGroupQtyMap?[id];
        if (gQty != null && gQty > 0) {
          _comboInvoiceGroupQtys[id] = gQty;
        }
        // Phase 6 — khôi phục template refs
        final tId = e.ingredientTemplateIdMap?[id];
        final tMemId = e.ingredientTemplateMemberIdMap?[id];
        if (tId != null && tMemId != null) {
          _templateIds[id] = tId;
          _templateMemberIds[id] = tMemId;
        }
      }
      // Phase 6.1 — khôi phục slots
      if (e.templateSlots != null && e.templateSlots!.isNotEmpty) {
        _slots.addAll(e.templateSlots!);
      }
    } else {
      _nameCtrl.text = widget.isAddon ? 'Món thêm' : 'Nhóm 1';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    for (final c in _deductCtrls.values) c.dispose();
    for (final c in _priceCtrls.values) c.dispose();
    for (final c in _priceShopeeCtrls.values) c.dispose();
    for (final c in _priceGrabCtrls.values) c.dispose();
    for (final c in _priceXanhSmCtrls.values) c.dispose();
    for (final c in _comboPriceCtrls.values) c.dispose();
    for (final c in _comboShopeeCtrls.values) c.dispose();
    for (final c in _comboGrabCtrls.values) c.dispose();
    for (final c in _comboXanhSmCtrls.values) c.dispose();
    super.dispose();
  }

  /// Giá addon nhập tay: bỏ phần thập phân thừa (12000.0 → "12000").
  String _formatMoneyInput(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  /// Tạo 4 ô giá cho 1 addon mới thêm, điền sẵn giá mặc định của nguyên liệu.
  void _seedPriceCtrls(int id) {
    final def = _formatMoneyInput(_defaultAddonPrice(id));
    _priceCtrls.putIfAbsent(id, () => TextEditingController(text: def));
    _priceShopeeCtrls.putIfAbsent(id, () => TextEditingController(text: def));
    _priceGrabCtrls.putIfAbsent(id, () => TextEditingController(text: def));
    _priceXanhSmCtrls.putIfAbsent(id, () => TextEditingController(text: def));
  }

  /// Giá addon mặc định khai báo ở nguyên liệu (dùng làm hint).
  double _defaultAddonPrice(int id) {
    final ing = _allIngredients.firstWhere(
          (i) => i['id'] == id,
      orElse: () => const {},
    );
    return (ing['addonPrice'] as num?)?.toDouble() ?? 0.0;
  }

  String _formatDeduct(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(4)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  List<Map<String, dynamic>> get _allIngredients {
    if (widget.isAddon) {
      return widget.ingredients
          .where((i) => ((i['addonPrice'] as num?) ?? 0) > 0)
          .toList();
    }
    return widget.ingredients;
  }

  void _setQty(int id, int delta) {
    setState(() {
      final next = ((_qtyMap[id] ?? 0) + delta).clamp(0, 99);
      if (next == 0) {
        _qtyMap.remove(id);
        _deductCtrls[id]?.dispose();
        _deductCtrls.remove(id);
        _priceCtrls[id]?.dispose();       _priceCtrls.remove(id);
        _priceShopeeCtrls[id]?.dispose(); _priceShopeeCtrls.remove(id);
        _priceGrabCtrls[id]?.dispose();   _priceGrabCtrls.remove(id);
        _priceXanhSmCtrls[id]?.dispose(); _priceXanhSmCtrls.remove(id);
        _comboInvoiceGroups.remove(id);
        _comboInvoiceGroupQtys.remove(id);
      } else {
        _qtyMap[id] = next;
        _deductCtrls.putIfAbsent(
          id, () => TextEditingController(text: '1'),
        );
        _seedPriceCtrls(id);
      }
      _syncAllowRepeat();
    });
  }

  void _autoFill() {
    final qtys = _qtyMap.values.where((q) => q > 0).toList();
    if (qtys.isEmpty) return;
    // Nếu mọi nguyên liệu có cùng số lượng tối đa → lấy giá trị chung (TH1/TH3).
    // Nếu khác nhau → lấy tổng (TH2).
    final allEqual = qtys.every((q) => q == qtys.first);
    final value = allEqual
        ? qtys.first
        : qtys.fold<int>(0, (s, q) => s + q);
    setState(() {
      _minSelect = value;
      _maxSelect = value;
    });
  }

  /// allowRepeat suy ra từ số lượng tối đa: có ≥1 NL > 1 → true, tất cả = 1 → false.
  void _syncAllowRepeat() {
    _allowRepeat = _qtyMap.values.any((q) => q > 1);
  }

  /// Phase 6 — Hỏi SL override cho group template.
  /// Ví dụ combo có 2 Burger tôm → override = 2 → HĐ: "Burger tôm × 2".
  /// Kho vẫn trừ đúng SL/phần × override × combo qty như hiện tại.
  Future<int?> _askGroupOverrideQty(String groupName) async {
    final ctrl = TextEditingController(text: '1');
    return showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('SL cho nhóm "$groupName"'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text(
            'Nhập số phần của nhóm này trong biến thể.\n'
                'VD: combo có 2 Burger tôm → nhập 2.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            textAlign: TextAlign.center,
            decoration: const InputDecoration(
              labelText: 'Số phần',
              border: OutlineInputBorder(),
            ),
          ),
        ]),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              final v = int.tryParse(ctrl.text.trim()) ?? 1;
              Navigator.pop(ctx, v > 0 ? v : 1);
            },
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
  }

  /// Phase 6.1 — Mở picker chọn template → add như SLOT (không add ingredient trực tiếp).
  /// Với GROUP → hỏi override qty. SINGLE/POOL → override = 1.
  /// Khi save với slots → BE sẽ EXPAND thành ingredients; không cần giữ _qtyMap cũ.
  /// Nếu user đã lỡ add ingredient tay, giữ nguyên (BE sẽ dùng slots nếu có).
  Future<void> _openTemplatePicker() async {
    if (!widget.needsComboPrice) return;
    List<ComboLineTemplateModel> templates = [];
    try {
      templates = await PosService.instance.listComboLineTemplates(includeInactive: false);
    } catch (e) {
      if (!mounted) return;
      PosFormHelpers.showError(context, 'Lỗi tải template: $e');
      return;
    }
    if (!mounted) return;
    final picked = await showModalBottomSheet<ComboLineTemplateModel>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints(
        // Phase #23.2 — kéo lên thêm 10%: 0.75 → 0.85
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      builder: (_) => _TemplatePickerDialog(
        templates: templates,
        isDark: widget.isDark,
      ),
    );
    if (picked == null) return;

    // Phase #23.7 — Constraint: 1 variant chỉ có thể chứa 1 POOL; có thể
    // nhiều GROUP. POOL exclusive với bất kỳ slot nào khác.
    final hasPool = _slots.any((s) => s.templateTypeApi == 'POOL');
    final hasAnySlot = _slots.isNotEmpty;
    if (picked.type == TemplateType.pool && hasAnySlot) {
      if (!mounted) return;
      PosFormHelpers.showError(context,
          'Template POOL phải đứng riêng. Hãy xóa các template khác trước.');
      return;
    }
    if (picked.type == TemplateType.group && hasPool) {
      if (!mounted) return;
      PosFormHelpers.showError(context,
          'Biến thể đã có POOL → không thể thêm GROUP. Xóa POOL trước nếu muốn đổi.');
      return;
    }
    if (picked.type == TemplateType.single && hasAnySlot) {
      if (!mounted) return;
      PosFormHelpers.showError(context,
          'Template SINGLE phải đứng riêng trong 1 biến thể.');
      return;
    }

    int overrideQty = 1;
    if (picked.type == TemplateType.group && picked.members.length > 1) {
      final asked = await _askGroupOverrideQty(picked.name);
      if (asked == null) return;
      overrideQty = asked;
    }

    setState(() {
      // POOL template mới mặc định maxSelect = 1; GROUP không có maxSelect.
      // Phase #23.2 sẽ tự recalc min/max variant.
      final newSlot = VariantTemplateSlotDraft(
        templateId: picked.id,
        overrideQty: overrideQty,
        maxSelect: picked.type == TemplateType.pool ? 1 : null,
        displayOrder: _slots.length,
        templateName: picked.name,
        templateTypeApi: templateTypeApi(picked.type),
        memberCount: picked.members.length,
      );
      _slots.add(newSlot);
      _recalcVariantFromSlots();
    });
  }

  /// Phase #23.7 — combo only: tự tính variant.min/max/allowRepeat từ slots.
  ///
  /// Rule (theo semantic mới):
  /// - 1 slot POOL: variant.min=max = slot.maxSelect (user chọn N trong pool)
  /// - 1 slot GROUP: variant.min=max = memberCount × overrideQty (all selected)
  /// - ≥2 slot (chỉ GROUP, vì POOL exclusive): radio chọn 1 template
  ///   → variant.min=max = max slotSize (NL per template to chosen)
  /// - allowRepeat = true nếu POOL slot có maxSelect>1 (vd 2 Coca).
  void _recalcVariantFromSlots() {
    if (!widget.needsComboPrice) return;
    if (_slots.isEmpty) return;

    int slotSize(VariantTemplateSlotDraft s) {
      switch (s.templateTypeApi) {
        case 'POOL':
          final mx = s.maxSelect ?? 1;
          return mx < 1 ? 1 : mx;
        case 'GROUP':
          final cnt = s.memberCount * (s.overrideQty < 1 ? 1 : s.overrideQty);
          return cnt < 1 ? 1 : cnt;
        default:
          return 1;
      }
    }

    int target;
    if (_slots.length == 1) {
      target = slotSize(_slots.first);
    } else {
      // Multi-slot (all GROUP vì POOL exclusive): radio → NL per 1 template.
      target = _slots.map(slotSize).reduce((a, b) => a > b ? a : b);
    }

    _minSelect = target;
    _maxSelect = target;
    _allowRepeat = _slots.any((s) =>
    s.templateTypeApi == 'POOL' && (s.maxSelect ?? 1) > 1);
  }

  Future<void> _openIngredientPicker() async {
    final chosen = await showModalBottomSheet<Set<int>>(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.75,
      ),
      builder: (_) => _IngredientPickerDialog(
        allIngredients: _allIngredients,
        selectedIds:    Set.from(_selectedIds),
        isDark:         widget.isDark,
        isAddon:        widget.isAddon,
      ),
    );
    if (chosen == null) return;
    setState(() {
      // Thêm mới
      for (final id in chosen) {
        _qtyMap[id] ??= 1;
        if (!_deductCtrls.containsKey(id)) {
          // Lấy default từ ingredient data nếu có
          final ing = _allIngredients.firstWhere(
                (i) => i['id'] == id,
            orElse: () => {},
          );
          final defaultDeduct = (ing['stockDeductPerUnit'] as num?)?.toDouble() ?? 1.0;
          _deductCtrls[id] = TextEditingController(
            text: _formatDeduct(defaultDeduct),
          );
        }
        // Điền sẵn giá mặc định của nguyên liệu cho cả 3 kênh.
        _seedPriceCtrls(id);
        // COMBO: tạo ô giá tính hóa đơn cho tất cả kênh (để trống = đi kèm).
        _comboPriceCtrls[id] ??= TextEditingController();
        _comboShopeeCtrls[id] ??= TextEditingController();
        _comboGrabCtrls[id] ??= TextEditingController();
        _comboXanhSmCtrls[id] ??= TextEditingController();
      }
      // Xóa bỏ chọn
      final toRemove = _qtyMap.keys.where((id) => !chosen.contains(id)).toList();
      for (final id in toRemove) {
        _qtyMap.remove(id);
        _deductCtrls[id]?.dispose();
        _deductCtrls.remove(id);
        _priceCtrls[id]?.dispose();       _priceCtrls.remove(id);
        _priceShopeeCtrls[id]?.dispose(); _priceShopeeCtrls.remove(id);
        _priceGrabCtrls[id]?.dispose();   _priceGrabCtrls.remove(id);
        _priceXanhSmCtrls[id]?.dispose(); _priceXanhSmCtrls.remove(id);
        _comboPriceCtrls[id]?.dispose();  _comboPriceCtrls.remove(id);
        _comboShopeeCtrls[id]?.dispose(); _comboShopeeCtrls.remove(id);
        _comboGrabCtrls[id]?.dispose();   _comboGrabCtrls.remove(id);
        _comboXanhSmCtrls[id]?.dispose(); _comboXanhSmCtrls.remove(id);
        _comboInvoiceGroups.remove(id);
        _comboInvoiceGroupQtys.remove(id);
        _templateIds.remove(id);
        _templateMemberIds.remove(id);
        _templateNames.remove(id);
      }
      _syncAllowRepeat();
    });
  }

  /// Mở bottomsheet kéo-thả set giá hàng loạt cho các lựa chọn combo.
  Future<void> _openComboPriceBulk() async {
    if (_selectedIds.isEmpty) {
      PosFormHelpers.showError(context, 'Vui lòng thêm nguyên liệu trước');
      return;
    }
    final channels = _comboChannels;   // ['offline', + kênh app món bán]
    final items = _selectedIds.map((id) {
      final ing = _allIngredients.firstWhere(
              (i) => i['id'] == id, orElse: () => <String, dynamic>{});
      return _ComboPriceItem(
        id: id,
        name: (ing['name'] as String?) ?? 'NL #$id',
      );
    }).toList();

    double? readPrice(Map<int, TextEditingController> c, int id) =>
        double.tryParse((c[id]?.text.trim() ?? '').replaceAll(',', ''));

    // Giá hiện có theo từng kênh (KHÔNG seed — để sheet tự soi offline khi app trống).
    final initialPrices = <String, Map<int, double>>{};
    for (final ch in channels) {
      final c = _comboCtrlsFor(ch);
      final m = <int, double>{};
      for (final id in _selectedIds) {
        final p = readPrice(c, id);
        if (p != null && p > 0) m[id] = p;
      }
      initialPrices[ch] = m;
    }
    final initialBuckets = {
      for (final ch in channels) ch: (_comboBucketsByChannel[ch] ?? <double>[]),
    };

    await _ComboPriceBulkSheet.show(
      context, items: items, isDark: widget.isDark,
      channels: channels, labelOf: _comboChannelLabel,
      accent: const Color(0xFFFF9C00),
      startChannel: _comboChannel,
      initialPrices: initialPrices, initialBuckets: initialBuckets,
      onSaved: (pricesByCh, bucketsByCh) {
        // dispose() gọi callback khi cây đang khoá → hoãn ra sau frame.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          bucketsByCh.forEach((c, b) => _comboBucketsByChannel[c] = b);
          for (final ch in channels) {
            final ctrls = _comboCtrlsFor(ch);
            final res = pricesByCh[ch] ?? const {};
            for (final it in items) {
              final p = res[it.id];
              ctrls[it.id] ??= TextEditingController();
              ctrls[it.id]!.text =
              (p != null && p > 0) ? _formatMoneyInput(p) : '';
            }
          }
          setState(() {});
        });
      },
    );
  }

  /// Giá combo lớn nhất của 1 lựa chọn trên mọi kênh (để xét "có ra dòng HĐ").
  double _maxComboPrice(int id) {
    double maxP = 0;
    for (final ch in _comboChannels) {
      final raw = (_comboCtrlsFor(ch)[id]?.text.trim() ?? '').replaceAll(',', '');
      final p = double.tryParse(raw) ?? 0;
      if (p > maxP) maxP = p;
    }
    return maxP;
  }

  /// Các lựa chọn CÓ giá > 0 → mới hiển thị lên hóa đơn → mới cho sửa tên HĐ.
  List<int> get _pricedComboIds =>
      _selectedIds.where((id) => _maxComboPrice(id) > 0).toList();

  String _ingredientName(int id) {
    final ing = _allIngredients.firstWhere(
            (i) => i['id'] == id, orElse: () => <String, dynamic>{});
    return (ing['name'] as String?) ?? 'NL #$id';
  }

  /// Mở sheet cấu hình NHÓM hóa đơn cho các lựa chọn CÓ giá > 0.
  /// Cho phép tạo nhóm, gán nhiều lựa chọn vào cùng 1 nhóm → gộp 1 dòng HĐ.
  Future<void> _openComboGroupBulk() async {
    final ids = _pricedComboIds;
    if (ids.isEmpty) {
      PosFormHelpers.showError(
          context, 'Hãy set giá (> 0) cho lựa chọn trước khi nhóm hóa đơn');
      return;
    }
    final items = ids.map((id) {
      return _ComboGroupItem(
        id: id,
        ingredientName: _ingredientName(id),
        currentGroup: _comboInvoiceGroups[id],
      );
    }).toList();

    // Build current qty map per group.
    final currentGroupQtys = <String, int>{};
    _comboInvoiceGroups.forEach((id, grp) {
      final q = _comboInvoiceGroupQtys[id];
      if (q != null && q > 0) currentGroupQtys[grp] = q;
    });

    await _ComboGroupBulkSheet.show(
      context,
      items: items,
      isDark: widget.isDark,
      accent: const Color(0xFFFF9C00),
      initialGroupQtys: currentGroupQtys,
      onSaved: (groups, groupQtys) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() {
            // Xóa group cũ của các id đang hiển thị, nạp lại theo kết quả.
            for (final it in items) {
              _comboInvoiceGroups.remove(it.id);
              _comboInvoiceGroupQtys.remove(it.id);
            }
            groups.forEach((id, group) {
              final g = group.trim();
              if (g.isNotEmpty) {
                _comboInvoiceGroups[id] = g;
                final q = groupQtys[g];
                if (q != null && q > 0) _comboInvoiceGroupQtys[id] = q;
              }
            });
          });
        });
      },
    );
  }

  void _confirm() {
    if (_nameCtrl.text.trim().isEmpty) {
      PosFormHelpers.showError(context, 'Vui lòng nhập tên nhóm');
      return;
    }
    // Phase 6.1 — slot-based variants không cần ingredient thô
    if (_selectedIds.isEmpty && _slots.isEmpty) {
      PosFormHelpers.showError(context, 'Vui lòng thêm ít nhất 1 nguyên liệu hoặc 1 template slot');
      return;
    }

    // Build deductMap
    final Map<int, double> deductMap = {};
    for (final id in _selectedIds) {
      final raw = double.tryParse(_deductCtrls[id]?.text.trim() ?? '');
      deductMap[id] = (raw != null && raw > 0) ? raw : 1.0;
    }

    // Build 4 map giá addon theo kênh bán (chỉ nhóm addon).
    // Ô trống → không gửi, server fallback về giá tại quán / giá mặc định.
    final Map<int, double> addonPriceMap       = {};
    final Map<int, double> addonPriceShopeeMap = {};
    final Map<int, double> addonPriceGrabMap   = {};
    final Map<int, double> addonPriceXanhSmMap = {};

    if (widget.isAddon) {
      bool ok = true;
      void collect(Map<int, TextEditingController> ctrls,
          Map<int, double> target, String channelLabel) {
        for (final id in _selectedIds) {
          final raw = ctrls[id]?.text.trim() ?? '';
          if (raw.isEmpty) continue;
          final parsed = double.tryParse(raw);
          if (parsed == null || parsed < 0) {
            PosFormHelpers.showError(
                context, 'Giá món thêm ($channelLabel) không hợp lệ');
            ok = false;
            return;
          }
          target[id] = parsed;
        }
      }

      collect(_priceCtrls, addonPriceMap, 'tại quán');
      if (ok) collect(_priceShopeeCtrls, addonPriceShopeeMap, 'ShopeeFood');
      if (ok) collect(_priceGrabCtrls, addonPriceGrabMap, 'GrabFood');
      if (ok) collect(_priceXanhSmCtrls, addonPriceXanhSmMap, 'Xanh SM');
      if (!ok) return;
    }

    // COMBO: giá tính hóa đơn mỗi lựa chọn theo từng kênh (chỉ nhóm không phải
    // addon của combo). Ô offline trống = đi kèm (không ra dòng hóa đơn).
    final Map<int, double> comboPriceMap       = {};
    final Map<int, double> comboShopeeMap      = {};
    final Map<int, double> comboGrabMap        = {};
    final Map<int, double> comboXanhSmMap       = {};

    if (widget.needsComboPrice) {
      // Gom giá 1 kênh; trả false nếu có ô nhập sai.
      bool ok = true;
      void collectCombo(Map<int, TextEditingController> ctrls,
          Map<int, double> target, String label) {
        for (final id in _selectedIds) {
          final raw = (ctrls[id]?.text.trim() ?? '').replaceAll(',', '');
          if (raw.isEmpty) continue;
          final parsed = double.tryParse(raw);
          if (parsed == null || parsed < 0) {
            PosFormHelpers.showError(context, 'Giá tính hóa đơn ($label) không hợp lệ');
            ok = false; return;
          }
          if (parsed > 0) target[id] = parsed;
        }
      }
      collectCombo(_comboPriceCtrls, comboPriceMap, 'Tại quán');
      if (ok && widget.sellShopee) collectCombo(_comboShopeeCtrls, comboShopeeMap, 'ShopeeFood');
      if (ok && widget.sellGrab)   collectCombo(_comboGrabCtrls, comboGrabMap, 'GrabFood');
      if (ok && widget.sellXanhSm) collectCombo(_comboXanhSmCtrls, comboXanhSmMap, 'Xanh SM');
      if (!ok) return;

      // Lựa chọn có giá offline nhưng chưa set giá kênh app đang bán
      // → MẶC ĐỊNH lấy bằng giá offline (nhân viên vẫn sửa riêng từng kênh được).
      // (BE resolveComboPrice cũng tự fallback offline khi kênh null, nên nhất quán.)
      for (final entry in comboPriceMap.entries) {
        final id = entry.key;
        final base = entry.value;
        if (widget.sellShopee) comboShopeeMap.putIfAbsent(id, () => base);
        if (widget.sellGrab)   comboGrabMap.putIfAbsent(id, () => base);
        if (widget.sellXanhSm) comboXanhSmMap.putIfAbsent(id, () => base);
      }
    }

    Navigator.pop(context, VariantGroupDraft(
      name:          _nameCtrl.text.trim(),
      minSelect:     widget.isAddon ? 0 : _minSelect,
      maxSelect:     widget.isAddon ? _totalSelected : _maxSelect,
      allowRepeat:   _allowRepeat,
      ingredientIds: _selectedIds.toList(),
      ingredientQuantities: Map.fromEntries(
        widget.isAddon
            ? _selectedIds.map((id) => MapEntry(id, 1))
            : _qtyMap.entries.where((e) => e.value > 0),
      ),
      ingredientDeductMap: deductMap,     // ← TRUYỀN CHO CẢ ADDON
      ingredientAddonPriceMap: widget.isAddon ? addonPriceMap : null,
      ingredientAddonPriceShopeeMap: widget.isAddon ? addonPriceShopeeMap : null,
      ingredientAddonPriceGrabMap: widget.isAddon ? addonPriceGrabMap : null,
      ingredientAddonPriceXanhSmMap:
      widget.isAddon ? addonPriceXanhSmMap : null,
      ingredientComboPriceMap: widget.needsComboPrice ? comboPriceMap : null,
      ingredientComboPriceShopeeMap:
      widget.needsComboPrice && widget.sellShopee ? comboShopeeMap : null,
      ingredientComboPriceGrabMap:
      widget.needsComboPrice && widget.sellGrab ? comboGrabMap : null,
      ingredientComboPriceXanhSmMap:
      widget.needsComboPrice && widget.sellXanhSm ? comboXanhSmMap : null,
      // Nhóm HĐ: chỉ giữ cho lựa chọn CÓ giá offline > 0.
      ingredientComboInvoiceGroupMap: widget.needsComboPrice
          ? {
        for (final id in _selectedIds)
          if (_maxComboPrice(id) > 0 &&
              (_comboInvoiceGroups[id]?.trim().isNotEmpty ?? false))
            id: _comboInvoiceGroups[id]!.trim(),
      }
          : null,
      ingredientComboInvoiceGroupQtyMap: widget.needsComboPrice
          ? {
        for (final id in _selectedIds)
          if (_comboInvoiceGroupQtys[id] != null &&
              _comboInvoiceGroupQtys[id]! > 0)
            id: _comboInvoiceGroupQtys[id]!,
      }
          : null,
      // Phase 6 — template refs (legacy)
      ingredientTemplateIdMap: widget.needsComboPrice
          ? {
        for (final id in _selectedIds)
          if (_templateIds[id] != null) id: _templateIds[id]!,
      }
          : null,
      ingredientTemplateMemberIdMap: widget.needsComboPrice
          ? {
        for (final id in _selectedIds)
          if (_templateMemberIds[id] != null) id: _templateMemberIds[id]!,
      }
          : null,
      // Phase 6.1 — slot-based (ưu tiên cao hơn)
      templateSlots: widget.needsComboPrice && _slots.isNotEmpty
          ? List<VariantTemplateSlotDraft>.from(_slots)
          : null,
      existingId: widget.existing?.existingId,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final isDark      = widget.isDark;
    final cs          = Theme.of(context).colorScheme;
    final surface     = posSurface(isDark);
    final bottom      = MediaQuery.of(context).viewInsets.bottom
        + MediaQuery.of(context).padding.bottom + 16;
    final accentColor = widget.isAddon
        ? const Color(0xFF8B5CF6)
        : const Color(0xFFFF9C00);
    final label = widget.isAddon ? 'Addon' : 'Variant';

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PosFormHelpers.handle(isDark),

          // Header
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accentColor.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                widget.isAddon
                    ? Icons.shopping_cart_outlined
                    : Icons.tune_rounded,
                size: 17, color: accentColor,
              ),
            ),
            const SizedBox(width: 10),
            Text('Cấu hình $label',
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: posTxtPri(isDark))),
          ]),
          const SizedBox(height: 18),

          Flexible(child: SingleChildScrollView(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              // Tên nhóm
              PosFormField(
                controller: _nameCtrl, isDark: isDark,
                label: 'Tên nhóm *',
                hint: widget.isAddon ? 'VD: Thêm sốt' : 'VD: Chọn loại xúc xích',
              ),
              const SizedBox(height: 16),

              // Min/Max (chỉ variant)
              if (!widget.isAddon) ...[
                Row(children: [
                  Expanded(child: PosNumberField(
                    label: 'Chọn tối thiểu', value: _minSelect,
                    isDark: isDark, min: 0, max: 100,
                    onChanged: (v) => setState(() {
                      _minSelect = v;
                      if (_maxSelect < v) _maxSelect = v;
                    }),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: PosNumberField(
                    label: 'Chọn tối đa', value: _maxSelect,
                    isDark: isDark, min: 1, max: 100,
                    onChanged: (v) => setState(() {
                      _maxSelect = v;
                      if (_minSelect > v) _minSelect = v;
                    }),
                  )),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 6, children: [
                  _QuickChip(label: 'Chọn 1', isDark: isDark,
                      selected: _minSelect == 1 && _maxSelect == 1,
                      onTap: () => setState(() { _minSelect = 1; _maxSelect = 1; })),
                  _QuickChip(label: 'Chọn 2', isDark: isDark,
                      selected: _minSelect == 2 && _maxSelect == 2,
                      onTap: () => setState(() { _minSelect = 2; _maxSelect = 2; })),
                  _QuickChip(label: 'Chọn 3', isDark: isDark,
                      selected: _minSelect == 3 && _maxSelect == 3,
                      onTap: () => setState(() { _minSelect = 3; _maxSelect = 3; })),
                  _QuickChip(label: 'Tùy chọn (0–3)', isDark: isDark,
                      selected: _minSelect == 0 && _maxSelect == 3,
                      onTap: () => setState(() { _minSelect = 0; _maxSelect = 3; })),
                ]),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: posBg(isDark),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: posDivider(isDark)),
                  ),
                  child: Row(children: [
                    Expanded(child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Cho phép chọn lặp cùng nguyên liệu',
                              style: TextStyle(fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: posTxtPri(isDark))),
                          Text('VD: Combo 3 Cheddar → chọn Cheddar 3 lần',
                              style: TextStyle(fontSize: 11,
                                  color: posTxtSec(isDark))),
                        ])),
                    Switch.adaptive(
                      value: _allowRepeat,
                      activeColor: cs.primary,
                      onChanged: (v) => setState(() => _allowRepeat = v),
                    ),
                  ]),
                ),
                const SizedBox(height: 16),
              ],

              // Danh sách nguyên liệu + định lượng mặc định
              // ── COMBO: chọn kênh set giá (offline + các kênh app món có bán) ──
              if (widget.needsComboPrice && _comboChannels.length > 1) ...[
                _ComboChannelSelector(
                  channels: _comboChannels,
                  current: _comboChannel,
                  labelOf: _comboChannelLabel,
                  accent: accentColor,
                  onChanged: (ch) => setState(() {
                    _comboChannel = ch;
                    // Chuyển sang kênh app: ô trống lấy mặc định = giá offline
                    // (để luôn CÓ chỗ thấy & sửa giá kênh app, khỏi set lại từ đầu).
                    if (ch != 'offline') {
                      final target = _comboCtrlsFor(ch);
                      for (final id in _selectedIds) {
                        final base = _comboPriceCtrls[id]?.text.trim() ?? '';
                        target[id] ??= TextEditingController();
                        if (target[id]!.text.trim().isEmpty && base.isNotEmpty) {
                          target[id]!.text = base;
                        }
                      }
                    }
                  }),
                ),
                const SizedBox(height: 8),
              ],

              // Phase 6.1 — Slot list (combo)
              if (widget.needsComboPrice && _slots.isNotEmpty)
                _SlotListSection(
                  slots: _slots,
                  accent: accentColor,
                  onRemove: (idx) => setState(() {
                    _slots.removeAt(idx);
                    _recalcVariantFromSlots();
                  }),
                  onOverrideChanged: (idx, v) => setState(() {
                    _slots[idx].overrideQty = v;
                    _recalcVariantFromSlots();
                  }),
                  onMaxSelectChanged: (idx, v) => setState(() {
                    _slots[idx].maxSelect = v;
                    _recalcVariantFromSlots();
                  }),
                ),
              if (widget.needsComboPrice && _slots.isNotEmpty)
                const SizedBox(height: 16),

              _SelectedIngredientSection(
                allIngredients:  _allIngredients,
                qtyMap:          _qtyMap,
                deductCtrls:     _deductCtrls,
                priceCtrls:       _priceCtrls,
                priceShopeeCtrls: _priceShopeeCtrls,
                priceGrabCtrls:   _priceGrabCtrls,
                priceXanhSmCtrls: _priceXanhSmCtrls,
                comboPriceCtrls:  _activeComboCtrls,
                comboChannelLabel: widget.needsComboPrice
                    ? _comboChannelLabel(_comboChannel) : null,
                needsComboPrice:  widget.needsComboPrice,
                comboInvoiceGroups: _comboInvoiceGroups,
                totalSelected:   _totalSelected,
                minSelect:       _minSelect,
                maxSelect:       _maxSelect,
                isDark:          isDark,
                isAddon:         widget.isAddon,
                accentColor:     accentColor,
                onQtyChanged:    _setQty,
                onAutoFill:      _autoFill,
                onAddIngredient: _openIngredientPicker,
                onBulkSetPrice:  _openComboPriceBulk,
                onBulkSetGroup:  _openComboGroupBulk,
                onAddFromTemplate: widget.needsComboPrice ? _openTemplatePicker : null,
                templateIds:     _templateIds,
                templateNames:   _templateNames,
              ),
              const SizedBox(height: 20),
            ],
          ))),

          PosFormHelpers.saveButton(
              label: 'Xác nhận', saving: false, onTap: _confirm),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// _SelectedIngredientSection — hiển thị cả addon với deduct input
// ══════════════════════════════════════════════════════════════════

class _SelectedIngredientSection extends StatelessWidget {
  final List<Map<String, dynamic>> allIngredients;
  final Map<int, int>              qtyMap;
  final Map<int, TextEditingController> deductCtrls;
  final Map<int, TextEditingController> priceCtrls;
  final Map<int, TextEditingController> priceShopeeCtrls;
  final Map<int, TextEditingController> priceGrabCtrls;
  final Map<int, TextEditingController> priceXanhSmCtrls;
  final Map<int, TextEditingController> comboPriceCtrls;
  final String? comboChannelLabel;   // tên kênh đang set giá (null nếu không combo)
  final bool  needsComboPrice;
  final Map<int, String> comboInvoiceGroups; // COMBO: nhóm HĐ theo ingredientId
  final int   totalSelected, minSelect, maxSelect;
  final bool  isDark, isAddon;
  final Color accentColor;
  final void Function(int id, int delta) onQtyChanged;
  final VoidCallback onAutoFill;
  final VoidCallback onAddIngredient;
  final VoidCallback onBulkSetPrice;
  final VoidCallback onBulkSetGroup;
  // Phase 6
  final VoidCallback? onAddFromTemplate;
  final Map<int, int> templateIds;
  final Map<int, String> templateNames;

  const _SelectedIngredientSection({
    required this.comboPriceCtrls,
    this.comboChannelLabel,
    required this.needsComboPrice,
    this.comboInvoiceGroups = const {},
    required this.onBulkSetPrice,
    required this.onBulkSetGroup,
    required this.allIngredients,
    required this.qtyMap,
    required this.deductCtrls,
    required this.priceCtrls,
    required this.priceShopeeCtrls,
    required this.priceGrabCtrls,
    required this.priceXanhSmCtrls,
    required this.totalSelected,
    required this.minSelect,
    required this.maxSelect,
    required this.isDark,
    required this.isAddon,
    required this.accentColor,
    required this.onQtyChanged,
    required this.onAutoFill,
    required this.onAddIngredient,
    this.onAddFromTemplate,
    this.templateIds = const {},
    this.templateNames = const {},
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final selected = allIngredients
        .where((i) => (qtyMap[i['id'] as int? ?? 0] ?? 0) > 0)
        .toList();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      // Header row — các nút hành động tự xuống dòng (Wrap) để không tràn ngang.
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: cs.error.withOpacity(0.08),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.category_rounded, size: 12, color: cs.error),
              const SizedBox(width: 4),
              Text(
                isAddon ? 'Món thêm *' : 'Nguyên liệu *',
                style: TextStyle(fontSize: 11,
                    fontWeight: FontWeight.w700, color: cs.error),
              ),
            ]),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (!isAddon && totalSelected > 0)
                _HeaderActionChip(
                  icon: Icons.auto_fix_high_rounded,
                  label: 'Auto-fill min/max',
                  accent: accentColor,
                  onTap: onAutoFill,
                ),
              if (needsComboPrice && totalSelected > 0) ...[
                _HeaderActionChip(
                  icon: Icons.sell_rounded,
                  label: comboChannelLabel != null
                      ? 'Set giá · $comboChannelLabel' : 'Set giá',
                  accent: accentColor,
                  onTap: onBulkSetPrice,
                ),
                // Nút NHÓM hóa đơn (gộp lựa chọn → 1 dòng HĐ).
                _HeaderActionChip(
                  icon: Icons.link_rounded,
                  label: 'Nhóm HĐ',
                  accent: accentColor,
                  onTap: onBulkSetGroup,
                ),
              ],
              if (onAddFromTemplate != null)
                _HeaderActionChip(
                  icon: Icons.receipt_long_rounded,
                  label: 'Thêm từ mẫu',
                  accent: accentColor,
                  onTap: onAddFromTemplate!,
                ),
              _HeaderActionChip(
                icon: Icons.add_rounded,
                label: 'Thêm',
                accent: accentColor,
                filled: true,
                onTap: onAddIngredient,
              ),
            ],
          ),
        ),
      ]),
      const SizedBox(height: 8),

      // Info hint
      if (selected.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(children: [
            Icon(Icons.info_outline_rounded, size: 12,
                color: accentColor.withOpacity(0.7)),
            const SizedBox(width: 5),
            Expanded(
              child: Text(
                isAddon
                    ? 'Định lượng = lượng trừ kho mỗi lần chọn · Mỗi kênh bán một giá, mặc định lấy theo giá nguyên liệu'
                    : 'Định lượng mặc định = lượng trừ kho mỗi lần chọn 1 unit',
                style: TextStyle(fontSize: 11,
                    color: accentColor.withOpacity(0.7)),
              ),
            ),
          ]),
        ),

      if (selected.isEmpty)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            color: posBg(isDark),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: posDivider(isDark)),
          ),
          child: Row(children: [
            Icon(Icons.touch_app_rounded, size: 14, color: posTxtSec(isDark)),
            const SizedBox(width: 8),
            Text('Nhấn "Thêm" để chọn ${isAddon ? "món thêm" : "nguyên liệu"}',
                style: TextStyle(fontSize: 12, color: posTxtSec(isDark))),
          ]),
        )
      else
        Container(
          decoration: BoxDecoration(
            color: posBg(isDark),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: posDivider(isDark)),
          ),
          child: Column(
            children: selected.asMap().entries.map((entry) {
              final i      = entry.key;
              final ing    = entry.value;
              final id     = ing['id'] as int? ?? 0;
              final qty    = qtyMap[id] ?? 0;
              final isLast = i == selected.length - 1;
              final addonPrice =
                  (ing['addonPrice'] as num?)?.toDouble() ?? 0.0;

              return Column(children: [
                _IngredientRow(
                  ingredient:  ing,
                  qty:         qty,
                  isDark:      isDark,
                  isAddon:     isAddon,
                  addonPrice:  addonPrice,
                  accentColor: accentColor,
                  deductCtrl:  deductCtrls[id],
                  priceCtrl:       priceCtrls[id],
                  priceShopeeCtrl: priceShopeeCtrls[id],
                  priceGrabCtrl:   priceGrabCtrls[id],
                  priceXanhSmCtrl: priceXanhSmCtrls[id],
                  needsComboPrice: needsComboPrice,
                  comboPriceCtrl:  comboPriceCtrls[id],
                  comboChannelLabel: comboChannelLabel,
                  comboInvoiceGroup: comboInvoiceGroups[id],
                  ingredientName:  ing['name'] as String? ?? '',
                  ingredientVat:   (ing['vatPercent'] as num?)?.toInt() ?? 8,
                  onMinus: () => onQtyChanged(id, -1),
                  onPlus:  () => onQtyChanged(id,  1),
                ),
                if (!isLast)
                  Divider(height: 1,
                      color: posDivider(isDark).withOpacity(0.6),
                      indent: 52),
              ]);
            }).toList(),
          ),
        ),

      // Footer tổng
      if (totalSelected > 0) ...[
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: accentColor.withOpacity(0.07),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: accentColor.withOpacity(0.2)),
          ),
          child: Row(children: [
            Icon(Icons.info_outline_rounded, size: 13, color: accentColor),
            const SizedBox(width: 6),
            Text(
              isAddon
                  ? 'Tổng: $totalSelected món thêm'
                  : 'Tổng: $totalSelected NL  ·  min/max: $minSelect/$maxSelect',
              style: TextStyle(fontSize: 12,
                  fontWeight: FontWeight.w600, color: accentColor),
            ),
          ]),
        ),
      ],
    ]);
  }
}

// ══════════════════════════════════════════════════════════════════
// _IngredientRow — có deduct input cho CẢ variant VÀ addon
// ══════════════════════════════════════════════════════════════════

class _IngredientRow extends StatelessWidget {
  final Map<String, dynamic>   ingredient;
  final int                    qty;
  final bool                   isDark, isAddon;
  final double                 addonPrice;
  final Color                  accentColor;
  final TextEditingController? deductCtrl;
  final TextEditingController? priceCtrl;        // giá bán tại quán
  final TextEditingController? priceShopeeCtrl;  // giá bán ShopeeFood
  final TextEditingController? priceGrabCtrl;    // giá bán GrabFood
  final TextEditingController? priceXanhSmCtrl;  // giá bán Xanh SM Ngon
  final bool                   needsComboPrice;  // COMBO
  final TextEditingController? comboPriceCtrl;   // COMBO: giá tính HĐ
  final String? comboChannelLabel;               // tên kênh đang set giá
  final String? comboInvoiceGroup;               // COMBO: nhóm HĐ (null = dòng riêng)
  final String                 ingredientName;   // tên gốc nguyên liệu
  final int                    ingredientVat;    // VAT% của nguyên liệu
  final VoidCallback           onMinus, onPlus;

  const _IngredientRow({
    required this.ingredient,
    required this.qty,
    required this.isDark,
    required this.isAddon,
    required this.addonPrice,
    required this.accentColor,
    required this.onMinus,
    required this.onPlus,
    this.deductCtrl,
    this.priceCtrl,
    this.priceShopeeCtrl,
    this.priceGrabCtrl,
    this.priceXanhSmCtrl,
    this.needsComboPrice = false,
    this.comboPriceCtrl,
    this.comboChannelLabel,
    this.comboInvoiceGroup,
    this.ingredientName = '',
    this.ingredientVat = 8,
  });

  /// 1 ô nhập giá cho 1 kênh bán.
  Widget _priceField(String label, TextEditingController? ctrl, Color accent) {
    if (ctrl == null) return const Expanded(child: SizedBox());
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: accent.withOpacity(0.6))),
          const SizedBox(height: 3),
          SizedBox(
            height: 32,
            child: TextField(
              controller: ctrl,
              keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: accent,
              ),
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: accent.withOpacity(0.06),
                contentPadding:
                const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: accent.withOpacity(0.3)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: accent.withOpacity(0.3)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: accent, width: 1.5),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _fmtMoney(double v) => v
      .toStringAsFixed(0)
      .replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  @override
  Widget build(BuildContext context) {
    final name = ingredient['name'] as String? ?? '';

    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      color: accentColor.withOpacity(0.05),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            // Tên + giá addon
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: TextStyle(fontSize: 13,
                        fontWeight: FontWeight.w600, color: accentColor)),
                if (isAddon && addonPrice > 0)
                  Text('Giá mặc định: ${_fmtMoney(addonPrice)}đ',
                      style: TextStyle(fontSize: 11,
                          color: accentColor.withOpacity(0.7))),
              ],
            )),

            // Stepper qty (chỉ variant)
            if (!isAddon)
              Row(mainAxisSize: MainAxisSize.min, children: [
                GestureDetector(
                  onTap: onMinus,
                  child: Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(
                      color: accentColor.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: accentColor.withOpacity(0.3)),
                    ),
                    child: Icon(Icons.remove, size: 14, color: accentColor),
                  ),
                ),
                SizedBox(
                  width: 32,
                  child: Text('$qty',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14,
                          fontWeight: FontWeight.w700, color: accentColor)),
                ),
                GestureDetector(
                  onTap: onPlus,
                  child: Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(
                      color: accentColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.add, size: 14, color: Colors.white),
                  ),
                ),
              ]),
          ]),

          // ── Định lượng mặc định (cho CẢ variant VÀ addon) ──────────────
          if (deductCtrl != null) ...[
            const SizedBox(height: 8),
            Row(children: [
              Icon(Icons.scale_outlined, size: 12,
                  color: accentColor.withOpacity(0.6)),
              const SizedBox(width: 6),
              Text(
                'Định lượng mặc định / unit:',
                style: TextStyle(fontSize: 11,
                    color: accentColor.withOpacity(0.8)),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 80,
                height: 32,
                child: TextField(
                  controller: deductCtrl,
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700,
                    color: accentColor,
                  ),
                  decoration: InputDecoration(
                    isDense:      true,
                    filled:       true,
                    fillColor:    accentColor.withOpacity(0.06),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 7),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: accentColor.withOpacity(0.3)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: accentColor.withOpacity(0.3)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(
                          color: accentColor, width: 1.5),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '(VD: 0.2 = 200g)',
                style: TextStyle(fontSize: 10,
                    color: accentColor.withOpacity(0.5)),
              ),
            ]),
          ],

          // ── Giá bán addon theo TỪNG KÊNH (chỉ nhóm addon) ──────────────
          // Giá app thường cao hơn giá tại quán nên tách riêng 3 ô.
          // Mặc định cả 3 lấy theo giá của nguyên liệu.
          if (isAddon && priceCtrl != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.sell_outlined, size: 12,
                  color: accentColor.withOpacity(0.6)),
              const SizedBox(width: 6),
              Text(
                'Giá bán trong món này:',
                style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: accentColor.withOpacity(0.8)),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              _priceField('Tại quán', priceCtrl, accentColor),
              const SizedBox(width: 8),
              _priceField('ShopeeFood', priceShopeeCtrl, accentColor),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              _priceField('GrabFood', priceGrabCtrl, accentColor),
              const SizedBox(width: 8),
              _priceField('Xanh SM', priceXanhSmCtrl, accentColor),
            ]),
          ],

          // ── COMBO: giá tính hóa đơn + VAT (nhóm không phải addon) ──────
          if (needsComboPrice && comboPriceCtrl != null) ...[
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.receipt_long_outlined, size: 12,
                  color: accentColor.withOpacity(0.6)),
              const SizedBox(width: 6),
              Text(comboChannelLabel != null
                  ? 'Giá tính hóa đơn · $comboChannelLabel:'
                  : 'Giá tính hóa đơn:',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                      color: accentColor.withOpacity(0.8))),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: accentColor.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text('VAT $ingredientVat%',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700,
                        color: accentColor.withOpacity(0.8))),
              ),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              _priceField('Giá (để trống = đi kèm)', comboPriceCtrl, accentColor),
            ]),
            // Hiển thị nhóm HĐ (nếu có) để biết đã gán nhóm.
            if (comboInvoiceGroup != null &&
                comboInvoiceGroup!.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(children: [
                Icon(Icons.link_rounded, size: 12,
                    color: accentColor.withOpacity(0.6)),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Nhóm HĐ: ${comboInvoiceGroup!.trim()}',
                      style: TextStyle(fontSize: 11,
                          fontStyle: FontStyle.italic,
                          color: accentColor.withOpacity(0.85))),
                ),
              ]),
            ],
          ],
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════════
// QuickChip + IngredientPickerDialog (giữ nguyên code cũ)
// ═════════════════════════════════════════════════════════════════

/// Nút hành động nhỏ ở header (Auto-fill / Set giá / Set tên HĐ / Thêm).
class _HeaderActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color accent;
  final bool filled;
  final VoidCallback onTap;
  const _HeaderActionChip({
    required this.icon,
    required this.label,
    required this.accent,
    required this.onTap,
    this.filled = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: filled ? accent : accent.withOpacity(0.1),
          borderRadius: BorderRadius.circular(8),
          border: filled ? null : Border.all(color: accent.withOpacity(0.3)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: filled ? 13 : 12,
              color: filled ? Colors.white : accent),
          const SizedBox(width: 4),
          Text(label,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: filled ? FontWeight.w700 : FontWeight.w600,
                  color: filled ? Colors.white : accent)),
        ]),
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final String label; final bool selected, isDark; final VoidCallback onTap;
  const _QuickChip({required this.label, required this.selected,
    required this.isDark, required this.onTap});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? cs.primary : posBg(isDark),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
              color: selected ? cs.primary : posDivider(isDark)),
        ),
        child: Text(label, style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.w600,
            color: selected ? Colors.white : posTxtSec(isDark))),
      ),
    );
  }
}

class _IngredientPickerDialog extends StatefulWidget {
  final List<Map<String, dynamic>> allIngredients;
  final Set<int> selectedIds;
  final bool isDark, isAddon;
  const _IngredientPickerDialog({
    required this.allIngredients, required this.selectedIds,
    required this.isDark, required this.isAddon,
  });
  @override State<_IngredientPickerDialog> createState() =>
      _IngredientPickerDialogState();
}

class _IngredientPickerDialogState extends State<_IngredientPickerDialog> {
  late final Set<int> _chosen;
  String _search = '';
  @override void initState() { super.initState(); _chosen = Set.from(widget.selectedIds); }

  List<Map<String, dynamic>> get _filtered {
    if (_search.isEmpty) return widget.allIngredients;
    return widget.allIngredients
        .where((i) => (i['name'] as String)
        .toLowerCase().contains(_search.toLowerCase()))
        .toList();
  }

  String _fmtMoney(double v) => v.toStringAsFixed(0)
      .replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  @override
  Widget build(BuildContext context) {
    final isDark      = widget.isDark;
    final accentColor = widget.isAddon
        ? const Color(0xFF8B5CF6) : const Color(0xFFFF9C00);
    return Container(
      decoration: BoxDecoration(
        color: posSurface(isDark),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 80),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        PosFormHelpers.handle(isDark),
        Row(children: [
          Text(widget.isAddon ? 'Chọn món thêm' : 'Chọn nguyên liệu',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                  color: posTxtPri(isDark))),
          const Spacer(),
          if (_chosen.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: accentColor, borderRadius: BorderRadius.circular(20)),
              child: Text('${_chosen.length} đã chọn',
                  style: const TextStyle(fontSize: 11,
                      color: Colors.white, fontWeight: FontWeight.w700)),
            ),
        ]),
        const SizedBox(height: 12),
        Container(
          height: 38,
          decoration: BoxDecoration(
            color: posBg(isDark), borderRadius: BorderRadius.circular(10),
            border: Border.all(color: posDivider(isDark)),
          ),
          child: TextField(
            autofocus: true,
            style: TextStyle(fontSize: 13, color: posTxtPri(isDark)),
            decoration: InputDecoration(
              hintText: 'Tìm nguyên liệu...',
              hintStyle: TextStyle(fontSize: 13, color: posTxtSec(isDark)),
              prefixIcon: Icon(Icons.search_rounded, size: 16, color: posTxtSec(isDark)),
              border: InputBorder.none, isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
            onChanged: (v) => setState(() => _search = v),
          ),
        ),
        const SizedBox(height: 8),
        Flexible(child: _filtered.isEmpty
            ? Center(child: Padding(padding: const EdgeInsets.all(20),
            child: Text('Không tìm thấy',
                style: TextStyle(fontSize: 13, color: posTxtSec(isDark)))))
            : ListView.separated(
          shrinkWrap: true,
          itemCount: _filtered.length,
          separatorBuilder: (_, __) => Divider(
              height: 1, color: posDivider(isDark).withOpacity(0.5)),
          itemBuilder: (_, i) {
            final ing       = _filtered[i];
            final id        = ing['id'] as int? ?? 0;
            final isSel     = _chosen.contains(id);
            final addonPrice = (ing['addonPrice'] as num?)?.toDouble() ?? 0.0;
            return GestureDetector(
              onTap: () => setState(() {
                if (isSel) _chosen.remove(id); else _chosen.add(id);
              }),
              child: Container(
                color: isSel ? accentColor.withOpacity(0.06) : Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 11),
                child: Row(children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    width: 22, height: 22,
                    decoration: BoxDecoration(
                      color: isSel ? accentColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                          color: isSel ? accentColor : posDivider(isDark),
                          width: 1.5),
                    ),
                    child: isSel
                        ? const Icon(Icons.check_rounded, size: 13, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Text(ing['name'] as String? ?? '',
                      style: TextStyle(fontSize: 13,
                          fontWeight: isSel ? FontWeight.w600 : FontWeight.w400,
                          color: isSel ? accentColor : posTxtPri(isDark)))),
                  if (widget.isAddon && addonPrice > 0)
                    Text('+${_fmtMoney(addonPrice)}đ',
                        style: TextStyle(fontSize: 12, color: posTxtSec(isDark))),
                ]),
              ),
            );
          },
        )),
        const SizedBox(height: 12),
        PosFormHelpers.saveButton(
          label: 'Xác nhận (${_chosen.length})', saving: false,
          onTap: () => Navigator.pop(context, _chosen),
        ),
        const SizedBox(height: 4),
      ]),
    );
  }
}
// ══════════════════════════════════════════════════════════════════
// COMBO — Set giá hàng loạt bằng kéo-thả
// ══════════════════════════════════════════════════════════════════

class _ComboPriceItem {
  final int id;
  final String name;
  final double? price;
  _ComboPriceItem({required this.id, required this.name, this.price});
}

class _ComboPriceBulkSheet extends StatefulWidget {
  final List<_ComboPriceItem> items;              // id + name (giá nằm ở initialPrices)
  final bool isDark;
  final List<String> channels;                    // 'offline' + kênh app món bán
  final String Function(String) labelOf;          // nhãn hiển thị kênh
  final Color accent;
  final String startChannel;                      // tab mở đầu
  /// Giá hiện có theo kênh: channel → (ingredientId → giá).
  final Map<String, Map<int, double>> initialPrices;
  /// Mốc giá theo kênh (giữ cả mốc rỗng).
  final Map<String, List<double>> initialBuckets;
  /// Gọi khi đóng: (channel → prices>0), (channel → buckets).
  final void Function(Map<String, Map<int, double>> prices,
      Map<String, List<double>> buckets) onSaved;
  const _ComboPriceBulkSheet({
    required this.items,
    required this.isDark,
    required this.channels,
    required this.labelOf,
    required this.accent,
    required this.startChannel,
    required this.initialPrices,
    required this.initialBuckets,
    required this.onSaved,
  });

  static Future<void> show(BuildContext context,
      {required List<_ComboPriceItem> items,
        required bool isDark,
        required List<String> channels,
        required String Function(String) labelOf,
        required Color accent,
        required String startChannel,
        required Map<String, Map<int, double>> initialPrices,
        required Map<String, List<double>> initialBuckets,
        required void Function(Map<String, Map<int, double>> prices,
            Map<String, List<double>> buckets)
        onSaved}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      builder: (_) => _ComboPriceBulkSheet(
          items: items, isDark: isDark, channels: channels, labelOf: labelOf,
          accent: accent, startChannel: startChannel,
          initialPrices: initialPrices, initialBuckets: initialBuckets,
          onSaved: onSaved),
    );
  }

  @override
  State<_ComboPriceBulkSheet> createState() => _ComboPriceBulkSheetState();
}

class _ComboPriceBulkSheetState extends State<_ComboPriceBulkSheet> {
  late String _channel;
  // channel → (ingredientId → giá đang gán; null = chưa gán / đi kèm)
  final Map<String, Map<int, double?>> _assigned = {};
  // channel → danh sách mốc giá
  final Map<String, List<double>> _buckets = {};
  // Kênh app đã được chỉnh riêng → KHÔNG soi offline nữa.
  final Set<String> _touched = {};

  Map<int, double?> get _curAssigned => _assigned[_channel]!;
  List<double> get _curBuckets => _buckets[_channel]!;

  @override
  void initState() {
    super.initState();
    _channel = widget.channels.contains(widget.startChannel)
        ? widget.startChannel : widget.channels.first;
    for (final ch in widget.channels) {
      final prices = widget.initialPrices[ch] ?? const {};
      _assigned[ch] = {for (final it in widget.items) it.id: prices[it.id]};
      final bk = <double>[];
      for (final b in (widget.initialBuckets[ch] ?? const [])) {
        if (b > 0 && !bk.contains(b)) bk.add(b);
      }
      for (final it in widget.items) {
        final p = prices[it.id];
        if (p != null && p > 0 && !bk.contains(p)) bk.add(p);
      }
      bk.sort();
      _buckets[ch] = bk;
      // Kênh app ĐÃ có giá riêng từ trước → đánh dấu touched (giữ nguyên, khỏi soi offline).
      if (ch != 'offline' && prices.isNotEmpty) _touched.add(ch);
    }
    // Tab mở đầu nếu là app chưa chỉnh → soi theo offline ngay.
    if (_channel != 'offline' && !_touched.contains(_channel)) {
      _mirrorFromOffline(_channel);
    }
  }

  // Sao chép cách gán + mốc giá của offline sang 1 kênh app (chỉ khi chưa chỉnh riêng).
  void _mirrorFromOffline(String ch) {
    _assigned[ch] = Map<int, double?>.from(_assigned['offline']!);
    _buckets[ch] = List<double>.from(_buckets['offline']!);
  }

  void _switchChannel(String ch) {
    setState(() {
      if (ch != 'offline' && !_touched.contains(ch)) _mirrorFromOffline(ch);
      _channel = ch;
    });
  }

  // Đánh dấu kênh app hiện tại là đã chỉnh riêng.
  void _markTouched() {
    if (_channel != 'offline') _touched.add(_channel);
  }

  Future<void> _addBucket() async {
    final ctrl = TextEditingController();
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Thêm mốc giá · ${widget.labelOf(_channel)}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9]'))],
          decoration: const InputDecoration(suffixText: 'đ', hintText: 'VD: 25000'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () {
              final p = double.tryParse(ctrl.text.trim());
              Navigator.pop(ctx, p);
            },
            child: const Text('Thêm'),
          ),
        ],
      ),
    );
    if (v != null && v > 0 && !_curBuckets.contains(v)) {
      setState(() { _curBuckets.add(v); _curBuckets.sort(); _markTouched(); });
    }
  }

  // Bấm vào 1 mốc giá để SỬA giá (cho kênh đang đứng). Các món trong mốc đó đổi theo.
  Future<void> _editBucketPrice(double oldPrice) async {
    final ctrl = TextEditingController(text: oldPrice.toStringAsFixed(0));
    final v = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Sửa giá mốc · ${widget.labelOf(_channel)}'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9]'))],
          decoration: const InputDecoration(suffixText: 'đ'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(ctrl.text.trim())),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );
    if (v == null || v <= 0 || v == oldPrice) return;
    // Giá mới trùng 1 mốc đã có → cảnh báo sẽ GỘP; Hủy = giữ giá cũ.
    if (_curBuckets.contains(v)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Gộp mốc giá?'),
          content: Text(
              'Mốc ${_fmt(v)}đ đã tồn tại. Các lựa chọn ở mốc ${_fmt(oldPrice)}đ '
                  'sẽ được GỘP chung vào mốc ${_fmt(v)}đ.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Hủy')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Gộp')),
          ],
        ),
      );
      if (ok != true) return;   // Hủy → giữ nguyên giá cũ
    }
    setState(() {
      // Chuyển mọi món đang ở mốc cũ sang mốc mới (gộp nếu mốc mới đã có).
      _curAssigned.updateAll((id, p) => p == oldPrice ? v : p);
      _curBuckets.remove(oldPrice);
      if (!_curBuckets.contains(v)) _curBuckets.add(v);
      _curBuckets.sort();
      _markTouched();
    });
  }

  String _fmt(double v) => v.toStringAsFixed(0).replaceAllMapped(
      RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},');

  List<_ComboPriceItem> _itemsForBucket(double? price) =>
      widget.items.where((it) => _curAssigned[it.id] == price).toList();

  void _assign(int id, double? price) =>
      setState(() { _curAssigned[id] = price; _markTouched(); });

  bool _committed = false;
  void _commit() {
    if (_committed) return;
    _committed = true;
    final prices = <String, Map<int, double>>{};
    final buckets = <String, List<double>>{};
    for (final ch in widget.channels) {
      final m = <int, double>{};
      _assigned[ch]!.forEach((id, p) {
        if (p != null && p > 0) m[id] = p;
      });
      prices[ch] = m;
      buckets[ch] = List<double>.from(_buckets[ch]!);
    }
    widget.onSaved(prices, buckets);
  }

  @override
  void dispose() {
    // Đóng kiểu nào (click ngoài / kéo mép / back) đều chạy dispose → luôn lưu.
    _commit();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final unassigned = _itemsForBucket(null);
    final sheetHeight = MediaQuery.of(context).size.height * 0.8;

    return Container(
      height: sheetHeight,
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: EdgeInsets.only(
        left: 16, right: 16, top: 8,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(child: Container(
            width: 40, height: 4, margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
                color: cs.onSurface.withOpacity(0.2),
                borderRadius: BorderRadius.circular(2)),
          )),
          Row(children: [
            const Expanded(child: Text('Set giá bằng kéo-thả',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
            TextButton.icon(
              onPressed: _addBucket,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Thêm mốc giá'),
            ),
          ]),
          // ── TAB kênh: Tại quán + các app món bán. Active = set giá kênh đó ──
          if (widget.channels.length > 1) ...[
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final ch in widget.channels) ...[
                  _ChannelTab(
                    label: widget.labelOf(ch),
                    selected: ch == _channel,
                    accent: widget.accent,
                    onTap: () => _switchChannel(ch),
                  ),
                  const SizedBox(width: 8),
                ],
              ]),
            ),
          ],
          const SizedBox(height: 8),
          Text('Đang set giá: ${widget.labelOf(_channel)}. '
              'Kéo lựa chọn vào mốc giá; "Chưa gán" = đi kèm (không lên hóa đơn).',
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          Expanded(
            child: SingleChildScrollView(
              // key theo kênh để cuộn reset khi đổi tab
              key: ValueKey(_channel),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _dropZone(
                    title: 'Chưa gán (đi kèm)',
                    accent: cs.outline,
                    price: null,
                    items: unassigned,
                  ),
                  const SizedBox(height: 10),
                  for (final b in _curBuckets) ...[
                    _dropZone(
                      title: '${_fmt(b)}đ',
                      accent: widget.accent,
                      price: b,
                      items: _itemsForBucket(b),
                    ),
                    const SizedBox(height: 10),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text('Kéo mép sheet xuống hoặc chạm ra ngoài để đóng — giá mọi kênh đều được lưu.',
              style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _dropZone({
    required String title,
    required Color accent,
    required double? price,
    required List<_ComboPriceItem> items,
  }) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (_) => true,
      onAcceptWithDetails: (d) => _assign(d.data, price),
      builder: (context, candidate, rejected) {
        final hovering = candidate.isNotEmpty;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: accent.withOpacity(hovering ? 0.18 : 0.06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
                color: accent.withOpacity(hovering ? 0.8 : 0.3),
                width: hovering ? 2 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Mốc giá (price != null) → bấm để SỬA giá cho kênh đang đứng.
              if (price != null)
                InkWell(
                  onTap: () => _editBucketPrice(price),
                  child: Row(children: [
                    Text(title,
                        style: TextStyle(fontWeight: FontWeight.w700, color: accent)),
                    const SizedBox(width: 4),
                    Icon(Icons.edit, size: 14, color: accent),
                  ]),
                )
              else
                Text(title,
                    style: TextStyle(fontWeight: FontWeight.w700, color: accent)),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text('Kéo lựa chọn vào đây',
                    style: TextStyle(fontSize: 11.5, color: accent.withOpacity(0.6)))
              else
                Wrap(
                  spacing: 6, runSpacing: 6,
                  children: items.map((it) => _chip(it, accent)).toList(),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _chip(_ComboPriceItem it, Color accent) {
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.12),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withOpacity(0.4)),
      ),
      child: Text(it.name,
          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: accent)),
    );
    return Draggable<int>(
      data: it.id,
      feedback: Material(color: Colors.transparent, child: chip),
      childWhenDragging: Opacity(opacity: 0.3, child: chip),
      child: chip,
    );
  }
}

// Tab kênh trong sheet kéo-thả
class _ChannelTab extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  const _ChannelTab({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? accent : accent.withOpacity(0.08),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: selected ? accent : accent.withOpacity(0.3)),
        ),
        child: Text(label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : accent,
            )),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// COMBO — Chọn kênh set giá (Tại quán / ShopeeFood / GrabFood / Xanh SM)
// ══════════════════════════════════════════════════════════════════
class _ComboChannelSelector extends StatelessWidget {
  final List<String> channels;        // 'offline' | 'shopee' | 'grab' | 'xanhsm'
  final String current;
  final String Function(String) labelOf;
  final Color accent;
  final ValueChanged<String> onChanged;

  const _ComboChannelSelector({
    required this.channels,
    required this.current,
    required this.labelOf,
    required this.accent,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Icon(Icons.storefront_outlined, size: 12, color: cs.onSurfaceVariant),
          const SizedBox(width: 6),
          Text('Kênh set giá hóa đơn:',
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600,
                  color: cs.onSurfaceVariant)),
        ]),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6, runSpacing: 6,
          children: channels.map((ch) {
            final sel = ch == current;
            return GestureDetector(
              onTap: () => onChanged(ch),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: sel ? accent : accent.withOpacity(0.08),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                      color: sel ? accent : accent.withOpacity(0.3)),
                ),
                child: Text(labelOf(ch),
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                        color: sel ? Colors.white : accent)),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// COMBO — Set TÊN hiển thị trên HÓA ĐƠN cho từng lựa chọn (giá > 0)
// ══════════════════════════════════════════════════════════════════

class _ComboGroupItem {
  final int id;
  final String ingredientName;  // tên gốc nguyên liệu
  final String? currentGroup;   // nhóm hiện tại (null = chưa gán)
  _ComboGroupItem({
    required this.id,
    required this.ingredientName,
    this.currentGroup,
  });
}

/// Sheet cấu hình NHÓM hóa đơn: gộp nhiều lựa chọn thành 1 dòng HĐ.
/// Cho phép tạo nhóm, gán/xóa ingredient khỏi nhóm.
class _ComboGroupBulkSheet extends StatefulWidget {
  final List<_ComboGroupItem> items;
  final bool isDark;
  final Color accent;
  /// Trả về map ingredientId → tên nhóm, và map groupName → qty.
  final void Function(Map<int, String> groups, Map<String, int> groupQtys) onSaved;
  /// Số phần ban đầu cho mỗi nhóm.
  final Map<String, int> initialGroupQtys;

  const _ComboGroupBulkSheet({
    required this.items,
    required this.isDark,
    required this.accent,
    required this.onSaved,
    this.initialGroupQtys = const {},
  });

  static Future<void> show(
      BuildContext context, {
        required List<_ComboGroupItem> items,
        required bool isDark,
        required Color accent,
        Map<String, int> initialGroupQtys = const {},
        required void Function(Map<int, String> groups, Map<String, int> groupQtys) onSaved,
      }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      builder: (_) => _ComboGroupBulkSheet(
        items: items, isDark: isDark, accent: accent,
        onSaved: onSaved, initialGroupQtys: initialGroupQtys,
      ),
    );
  }

  @override
  State<_ComboGroupBulkSheet> createState() => _ComboGroupBulkSheetState();
}

class _ComboGroupBulkSheetState extends State<_ComboGroupBulkSheet> {
  // ingredientId → tên nhóm (null = chưa gán).
  final Map<int, String> _assignments = {};
  // Danh sách tên nhóm đã tạo (giữ thứ tự).
  final List<String> _groupNames = [];
  // Controller cho mỗi nhóm để sửa tên.
  final Map<String, TextEditingController> _nameCtrls = {};
  // Controller cho số phần (qty) của mỗi nhóm.
  final Map<String, TextEditingController> _qtyCtrls = {};

  @override
  void initState() {
    super.initState();
    // Nạp nhóm hiện tại.
    final existingGroups = <String>{};
    for (final it in widget.items) {
      if (it.currentGroup != null && it.currentGroup!.trim().isNotEmpty) {
        _assignments[it.id] = it.currentGroup!.trim();
        existingGroups.add(it.currentGroup!.trim());
      }
    }
    _groupNames.addAll(existingGroups);
    for (final name in _groupNames) {
      _nameCtrls[name] = TextEditingController(text: name);
      final q = widget.initialGroupQtys[name];
      _qtyCtrls[name] = TextEditingController(text: (q != null && q > 0) ? '$q' : '');
    }
  }

  bool _committed = false;
  void _commit() {
    if (_committed) return;
    _committed = true;

    // ─── Sync pending renames từ controller (user gõ tên mới nhưng
    //     chưa nhấn Enter / onSubmitted) ───
    for (int i = 0; i < _groupNames.length; i++) {
      final oldName = _groupNames[i];
      final ctrl = _nameCtrls[oldName];
      if (ctrl != null) {
        final newName = ctrl.text.trim();
        if (newName.isNotEmpty && newName != oldName) {
          _groupNames[i] = newName;
          _nameCtrls.remove(oldName);
          _nameCtrls[newName] = ctrl;
          final qc = _qtyCtrls.remove(oldName);
          if (qc != null) _qtyCtrls[newName] = qc;
          for (final id in _assignments.keys.toList()) {
            if (_assignments[id] == oldName) _assignments[id] = newName;
          }
        }
      }
    }

    final groups = <int, String>{};
    _assignments.forEach((id, group) {
      final g = group.trim();
      if (g.isNotEmpty) groups[id] = g;
    });
    final groupQtys = <String, int>{};
    for (final name in _groupNames) {
      final ctrl = _qtyCtrls[name];
      if (ctrl != null) {
        final v = int.tryParse(ctrl.text.trim());
        if (v != null && v > 0) groupQtys[name] = v;
      }
    }
    widget.onSaved(groups, groupQtys);
  }

  void _addGroup() {
    setState(() {
      final idx = _groupNames.length + 1;
      final name = 'Nhóm $idx';
      _groupNames.add(name);
      _nameCtrls[name] = TextEditingController(text: name);
      _qtyCtrls[name] = TextEditingController();
    });
  }

  void _renameGroup(String oldName, String newName) {
    if (newName.trim().isEmpty || newName.trim() == oldName) return;
    setState(() {
      final trimmed = newName.trim();
      final idx = _groupNames.indexOf(oldName);
      if (idx >= 0) _groupNames[idx] = trimmed;
      // Chuyển ctrl cũ → mới.
      final ctrl = _nameCtrls.remove(oldName);
      _nameCtrls[trimmed] = ctrl ?? TextEditingController(text: trimmed);
      final qtyCtrl = _qtyCtrls.remove(oldName);
      _qtyCtrls[trimmed] = qtyCtrl ?? TextEditingController();
      // Cập nhật assignments.
      for (final id in _assignments.keys.toList()) {
        if (_assignments[id] == oldName) _assignments[id] = trimmed;
      }
    });
  }

  void _deleteGroup(String name) {
    setState(() {
      _groupNames.remove(name);
      _nameCtrls[name]?.dispose();
      _nameCtrls.remove(name);
      _qtyCtrls[name]?.dispose();
      _qtyCtrls.remove(name);
      _assignments.removeWhere((_, v) => v == name);
    });
  }

  void _assignToGroup(int id, String groupName) {
    setState(() => _assignments[id] = groupName);
  }

  void _unassign(int id) {
    setState(() => _assignments.remove(id));
  }

  List<_ComboGroupItem> _unassignedItems() {
    return widget.items
        .where((it) => !_assignments.containsKey(it.id))
        .toList();
  }

  List<_ComboGroupItem> _itemsInGroup(String groupName) {
    return widget.items
        .where((it) => _assignments[it.id] == groupName)
        .toList();
  }

  @override
  void dispose() {
    _commit();
    for (final c in _nameCtrls.values) c.dispose();
    for (final c in _qtyCtrls.values) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final accent = widget.accent;
    final bottom = MediaQuery.of(context).viewInsets.bottom
        + MediaQuery.of(context).padding.bottom + 16;
    final unassigned = _unassignedItems();

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        decoration: BoxDecoration(
          color: posSurface(isDark),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          PosFormHelpers.handle(isDark),

          // Header
          Row(children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.link_rounded, size: 17, color: accent),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text('Nhóm hóa đơn',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800,
                      color: posTxtPri(isDark))),
            ),
            GestureDetector(
              onTap: _addGroup,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.add_rounded, size: 14, color: Colors.white),
                  const SizedBox(width: 4),
                  const Text('Tạo nhóm',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700,
                          color: Colors.white)),
                ]),
              ),
            ),
          ]),
          const SizedBox(height: 8),

          Row(children: [
            Icon(Icons.info_outline_rounded, size: 12,
                color: accent.withOpacity(0.7)),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Gán nhiều lựa chọn vào cùng 1 nhóm → gộp thành 1 dòng trên hóa đơn. '
                    'Lựa chọn không thuộc nhóm nào → hiện riêng biệt.',
                style: TextStyle(fontSize: 11.5, color: accent.withOpacity(0.85)),
              ),
            ),
          ]),
          const SizedBox(height: 14),

          Flexible(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Các nhóm đã tạo ──
                  for (final groupName in _groupNames) ...[
                    _buildGroupSection(groupName, isDark, accent),
                    const SizedBox(height: 12),
                  ],

                  // ── Chưa gán nhóm ──
                  if (unassigned.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: posBg(isDark),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: posDivider(isDark)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Icon(Icons.inbox_rounded, size: 14,
                                color: posTxtSec(isDark)),
                            const SizedBox(width: 6),
                            Text('Chưa gán nhóm (hiện riêng trên HĐ)',
                                style: TextStyle(fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: posTxtSec(isDark))),
                          ]),
                          const SizedBox(height: 8),
                          for (final it in unassigned)
                            _buildUnassignedRow(it, isDark, accent),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          PosFormHelpers.saveButton(
            label: 'Xong',
            saving: false,
            onTap: () => Navigator.pop(context),
          ),
          const SizedBox(height: 8),
        ]),
      ),
    );
  }

  Widget _buildGroupSection(String groupName, bool isDark, Color accent) {
    final items = _itemsInGroup(groupName);
    final ctrl = _nameCtrls[groupName];
    final qtyCtrl = _qtyCtrls[groupName];
    final qtyVal = int.tryParse(qtyCtrl?.text.trim() ?? '') ?? 0;
    final displayQty = qtyVal > 0 ? qtyVal : 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: accent.withOpacity(0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withOpacity(0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tên nhóm (editable) + số phần + nút xóa nhóm
          Row(children: [
            Icon(Icons.link_rounded, size: 14, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: TextField(
                controller: ctrl,
                onSubmitted: (v) => _renameGroup(groupName, v),
                onEditingComplete: () {
                  if (ctrl != null) _renameGroup(groupName, ctrl.text);
                },
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                    color: posTxtPri(isDark)),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8, vertical: 6),
                  filled: true,
                  fillColor: posSurface(isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent.withOpacity(0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent.withOpacity(0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            // Số phần (qty)
            SizedBox(
              width: 52,
              child: TextField(
                controller: qtyCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                onChanged: (_) => setState(() {}),
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                    color: posTxtPri(isDark)),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 4, vertical: 6),
                  hintText: 'SL',
                  hintStyle: TextStyle(fontSize: 12,
                      color: posTxtSec(isDark).withOpacity(0.5)),
                  filled: true,
                  fillColor: posSurface(isDark),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent.withOpacity(0.3)),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent.withOpacity(0.3)),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                    borderSide: BorderSide(color: accent, width: 1.5),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            GestureDetector(
              onTap: () => _deleteGroup(groupName),
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(Icons.delete_outline_rounded,
                    size: 16, color: Colors.red.shade400),
              ),
            ),
          ]),
          const SizedBox(height: 8),

          // Danh sách ingredient trong nhóm
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('Chưa có lựa chọn. Bấm [+] ở mục bên dưới để gán.',
                  style: TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic,
                      color: posTxtSec(isDark))),
            )
          else
            for (final it in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  Icon(Icons.restaurant_menu_rounded, size: 12,
                      color: accent.withOpacity(0.7)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(it.ingredientName,
                        style: TextStyle(fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: posTxtPri(isDark))),
                  ),
                  GestureDetector(
                    onTap: () => _unassign(it.id),
                    child: Icon(Icons.close_rounded, size: 16,
                        color: Colors.red.shade400),
                  ),
                ]),
              ),

          // Tóm tắt dòng HĐ
          if (items.isNotEmpty) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.1),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '→ HĐ: $displayQty × $groupName (gộp ${items.length} lựa chọn)',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                    fontStyle: FontStyle.italic, color: accent),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUnassignedRow(
      _ComboGroupItem item, bool isDark, Color accent) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(children: [
        Icon(Icons.restaurant_menu_rounded, size: 12,
            color: posTxtSec(isDark)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(item.ingredientName,
              style: TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: posTxtPri(isDark))),
        ),
        // Nút gán vào nhóm
        if (_groupNames.isNotEmpty)
          GestureDetector(
            onTap: () {
              if (_groupNames.length == 1) {
                // Chỉ 1 nhóm → gán luôn.
                _assignToGroup(item.id, _groupNames.first);
              } else {
                // Nhiều nhóm → hiện menu chọn.
                _showGroupPicker(item.id);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: accent.withOpacity(0.12),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.add_rounded, size: 13, color: accent),
                const SizedBox(width: 3),
                Text('Gán nhóm',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700,
                        color: accent)),
              ]),
            ),
          ),
      ]),
    );
  }

  void _showGroupPicker(int ingredientId) {
    // Dùng showDialog thay vì showModalBottomSheet để tránh lỗi
    // nested bottom sheet (sheet thứ 2 bị ẩn khi mở từ trong sheet).
    showDialog<String>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: posSurface(widget.isDark),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Chọn nhóm',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800,
                    color: posTxtPri(widget.isDark))),
            const SizedBox(height: 12),
            for (final name in _groupNames)
              ListTile(
                dense: true,
                leading: Icon(Icons.link_rounded,
                    size: 16, color: widget.accent),
                title: Text(name,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                        color: posTxtPri(widget.isDark))),
                onTap: () => Navigator.pop(ctx, name),
              ),
          ]),
        ),
      ),
    ).then((chosen) {
      if (chosen != null) _assignToGroup(ingredientId, chosen);
    });
  }
}
// ══════════════════════════════════════════════════════════════════
// _TemplatePickerDialog — Phase 6: chọn template "Mẫu dòng HĐ combo"
// ══════════════════════════════════════════════════════════════════

class _TemplatePickerDialog extends StatefulWidget {
  final List<ComboLineTemplateModel> templates;
  final bool isDark;
  const _TemplatePickerDialog({required this.templates, required this.isDark});

  @override
  State<_TemplatePickerDialog> createState() => _TemplatePickerDialogState();
}

class _TemplatePickerDialogState extends State<_TemplatePickerDialog>
    with SingleTickerProviderStateMixin {
  // Phase #23.2 — 3 tab Single/Group/Pool, search riêng tab đang chọn.
  late final TabController _tab;
  final _qCtrls = [TextEditingController(), TextEditingController(), TextEditingController()];
  final _queries = ['', '', ''];

  static const _types = [TemplateType.single, TemplateType.group, TemplateType.pool];
  static const _labels = ['Single', 'Group', 'Pool'];

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tab.dispose();
    for (final c in _qCtrls) c.dispose();
    super.dispose();
  }

  List<ComboLineTemplateModel> _filterFor(int tabIndex) {
    final type = _types[tabIndex];
    final q = _queries[tabIndex].trim().toLowerCase();
    return widget.templates.where((t) {
      if (t.type != type) return false;
      if (q.isEmpty) return true;
      return t.name.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: widget.isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(
                    color: widget.isDark
                        ? const Color(0xFF2D3F55)
                        : const Color(0xFFEAECF0))),
          ),
          child: Row(children: [
            const Expanded(
              child: Text('Chọn mẫu dòng hóa đơn',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
            ),
            IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close, size: 20)),
          ]),
        ),
        TabBar(
          controller: _tab,
          labelColor: cs.primary,
          unselectedLabelColor: widget.isDark ? Colors.white54 : Colors.black54,
          indicatorColor: cs.primary,
          tabs: List.generate(3, (i) {
            final cnt = widget.templates.where((t) => t.type == _types[i]).length;
            return Tab(text: '${_labels[i]} ($cnt)');
          }),
        ),
        Expanded(
          child: TabBarView(
            controller: _tab,
            children: List.generate(3, _buildTabContent),
          ),
        ),
      ]),
    );
  }

  Widget _buildTabContent(int tabIndex) {
    final filt = _filterFor(tabIndex);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: TextField(
          controller: _qCtrls[tabIndex],
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: 'Tìm mẫu ${_labels[tabIndex]} theo tên...',
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: _queries[tabIndex].isEmpty
                ? null
                : IconButton(
              icon: const Icon(Icons.clear, size: 18),
              onPressed: () {
                _qCtrls[tabIndex].clear();
                setState(() => _queries[tabIndex] = '');
              },
            ),
          ),
          onChanged: (v) => setState(() => _queries[tabIndex] = v),
        ),
      ),
      if (filt.isEmpty)
        Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            _queries[tabIndex].isEmpty
                ? 'Không có mẫu ${_labels[tabIndex]} nào.\nTạo mẫu trong tab "Mẫu HĐ combo".'
                : 'Không tìm thấy mẫu ${_labels[tabIndex]} khớp "${_queries[tabIndex]}".',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.grey),
          ),
        )
      else
        Expanded(
          child: ListView.separated(
            itemCount: filt.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (_, i) {
              final t = filt[i];
              return ListTile(
                title: Text(t.name,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                    '${t.members.length} NL · ${t.linePrice.toInt()}đ'
                        '${t.vatPercent != null ? " · VAT ${t.vatPercent}%" : ""}'
                        '\n${t.members.map((m) => "${_trimNum(m.quantityPerPortion)} ${m.ingredientName}").join(" + ")}',
                    style: const TextStyle(fontSize: 11)),
                isThreeLine: true,
                onTap: () => Navigator.pop(context, t),
              );
            },
          ),
        ),
    ]);
  }

  static String _trimNum(double v) =>
      v % 1 == 0 ? v.toInt().toString() : v.toString();
}

// ══════════════════════════════════════════════════════════════════
// Phase 6.1 — Slot list section: hiển thị các template slot đã add
// ══════════════════════════════════════════════════════════════════

class _SlotListSection extends StatelessWidget {
  final List<VariantTemplateSlotDraft> slots;
  final Color accent;
  final void Function(int index) onRemove;
  final void Function(int index, int value) onOverrideChanged;
  final void Function(int index, int? value) onMaxSelectChanged;

  const _SlotListSection({
    required this.slots,
    required this.accent,
    required this.onRemove,
    required this.onOverrideChanged,
    required this.onMaxSelectChanged,
  });

  Color _typeColor(String t) {
    switch (t) {
      case 'POOL': return Colors.purple;
      case 'GROUP': return Colors.orange;
      default: return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(Icons.receipt_long_rounded, size: 14, color: accent),
        const SizedBox(width: 6),
        Text('Slot template (${slots.length})',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: accent)),
      ]),
      const SizedBox(height: 6),
      for (int i = 0; i < slots.length; i++) _slotRow(i, slots[i]),
    ]);
  }

  Widget _slotRow(int idx, VariantTemplateSlotDraft s) {
    final overrideCtrl = TextEditingController(text: '${s.overrideQty}');
    final maxCtrl = TextEditingController(text: s.maxSelect?.toString() ?? '');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: _typeColor(s.templateTypeApi).withOpacity(0.06),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _typeColor(s.templateTypeApi).withOpacity(0.3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: _typeColor(s.templateTypeApi),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(s.templateTypeApi,
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
          ),
          const SizedBox(width: 6),
          Expanded(child: Text(s.templateName,
              style: const TextStyle(fontWeight: FontWeight.w600))),
          Text('${s.memberCount} NL', style: const TextStyle(fontSize: 11, color: Colors.grey)),
          IconButton(
            icon: const Icon(Icons.close, size: 16, color: Colors.red),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            onPressed: () => onRemove(idx),
          ),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          if (s.templateTypeApi == 'GROUP') ...[
            const Text('Override SL:', style: TextStyle(fontSize: 11)),
            const SizedBox(width: 4),
            SizedBox(
              width: 60,
              height: 32,
              child: TextField(
                controller: overrideCtrl,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  isDense: true, border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 4),
                ),
                onChanged: (v) => onOverrideChanged(idx, int.tryParse(v) ?? 1),
              ),
            ),
            const SizedBox(width: 12),
          ],
          const Text('Max/slot:', style: TextStyle(fontSize: 11)),
          const SizedBox(width: 4),
          SizedBox(
            width: 60,
            height: 32,
            child: TextField(
              controller: maxCtrl,
              keyboardType: TextInputType.number,
              textAlign: TextAlign.center,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(
                isDense: true, border: OutlineInputBorder(), hintText: '∞',
                contentPadding: EdgeInsets.symmetric(horizontal: 4),
              ),
              onChanged: (v) => onMaxSelectChanged(idx, v.isEmpty ? null : int.tryParse(v)),
            ),
          ),
        ]),
      ]),
    );
  }
}
