// lib/features/pos/widgets/pos_ingredient_form_sheet.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';   // 2026-12-30 (ý #4): input formatter VAT tự do
import 'package:originaltaste/services/pos_service.dart';
import 'package:originaltaste/data/models/pos/combo_line_template_model.dart';
import '../../../services/admin_service.dart';
import '_pos_form_helpers.dart';
import 'package:originaltaste/shared/widgets/form_toast.dart';

class PosIngredientFormSheet extends StatefulWidget {
  final Map<String, dynamic>? ingredient;
  final bool useAdminApi;
  const PosIngredientFormSheet({super.key, this.ingredient, this.useAdminApi = false});

  static Future<bool> show(BuildContext context,
      {Map<String, dynamic>? ingredient, bool useAdminApi = false}) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PosIngredientFormSheet(
          ingredient: ingredient, useAdminApi: useAdminApi),
    );
    return result == true;
  }

  @override
  State<PosIngredientFormSheet> createState() => _PosIngredientFormSheetState();
}

class _PosIngredientFormSheetState extends State<PosIngredientFormSheet> {
  final _formKey        = GlobalKey<FormState>();
  final _nameCtrl       = TextEditingController();
  final _skuCtrl        = TextEditingController();
  final _perPackCtrl    = TextEditingController();
  final _addonPriceCtrl = TextEditingController();

  // ── Unit ────────────────────────────────────────────────────
  // Gợi ý nhanh — user vẫn có thể tự nhập bất cứ gì
  static const _unitSuggestions = [
    'Cái', 'Cây', 'Miếng', 'Lát', 'Viên',
    'Kg', 'Gr', 'Lít', 'Ml',
    'Bịch', 'Túi', 'Hộp', 'Chai', 'Gói', 'Lọ',
  ];
  final _unitCtrl = TextEditingController();

  // ── Ý 1: bán món nóng ───────────────────────────────────────
  bool _hotEnabled = false;
  final _hotPerBagCtrl = TextEditingController(); // số phần / bịch
  final _hotQtyCtrl    = TextEditingController(); // định lượng mỗi phần
  final _hotUnitCtrl   = TextEditingController(); // đơn vị mỗi phần (vd kg)

  // ── Ý 2: bán xé lẻ ──────────────────────────────────────────
  bool _looseEnabled = false;
  String _looseUnit = 'Miếng';
  static const _looseUnitOptions = ['Miếng', 'Kg', 'Lát', 'Cái', 'Cây', 'Cục'];

  int  _typeIdx = 0;
  bool _saving  = false;

  // VAT% khi lên hóa đơn trong combo.
  // 2026-12-30 (ý #4): nhập TỰ DO 0..15% + tùy chọn KCT (-2 = không chịu thuế),
  // bỏ các mốc cố định 0/8/10/12.
  int _vatPercent = 8;
  final _vatCtrl = TextEditingController(text: '8');
  bool _kct = false;   // true → không chịu thuế (-2)

  bool get _isEdit => widget.ingredient != null;

  @override
  void initState() {
    super.initState();
    if (_isEdit) {
      final ing = widget.ingredient!;
      _nameCtrl.text       = ing['name'] as String? ?? '';
      _skuCtrl.text        = ing['sku'] as String? ?? '';
      _unitCtrl.text       = ing['unit'] as String? ?? 'Cái';   // ← đọc unit
      final _upp = (ing['unitPerPack'] as num?) ?? 1;
      _perPackCtrl.text = _upp == _upp.toInt() ? '${_upp.toInt()}' : '$_upp';
      _addonPriceCtrl.text = (ing['addonPrice'] as num? ?? 0).toString();
      _typeIdx             = (ing['ingredientType'] as String? ?? 'MAIN') == 'SUB' ? 1 : 0;
      _hotEnabled          = ing['hotSaleEnabled'] as bool? ?? false;
      _hotPerBagCtrl.text  = ing['hotSalesPerBag'] == null ? '' : '${ing['hotSalesPerBag']}';
      _hotQtyCtrl.text     = ing['hotQtyPerSale'] == null ? '' : '${ing['hotQtyPerSale']}';
      _hotUnitCtrl.text    = ing['hotSaleUnit'] as String? ?? '';
      _looseEnabled        = ing['looseSaleEnabled'] as bool? ?? false;
      _vatPercent          = (ing['vatPercent'] as num?)?.toInt() ?? 8;
      // -2 = KCT; còn lại clamp về 0..15 cho ô nhập tự do.
      if (_vatPercent == -2) {
        _kct = true;
        _vatCtrl.text = '0';
      } else {
        _kct = false;
        _vatCtrl.text = _vatPercent.clamp(0, 15).toString();
      }
      final lu = ing['looseUnit'] as String?;
      if (lu != null && _looseUnitOptions.contains(lu)) _looseUnit = lu;
    } else {
      _unitCtrl.text       = 'Cái';
      _perPackCtrl.text    = '1';
      _addonPriceCtrl.text = '0';
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _skuCtrl.dispose();
    _unitCtrl.dispose();
    _perPackCtrl.dispose();
    _addonPriceCtrl.dispose();
    _vatCtrl.dispose();
    _hotPerBagCtrl.dispose();
    _hotQtyCtrl.dispose();
    _hotUnitCtrl.dispose();
    super.dispose();
  }

  // Sửa _save() trong _PosIngredientFormSheetState
  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      PosFormHelpers.showError(context, firstFormError(_formKey) ?? kRequiredFieldsMessage);
      return;
    }
    setState(() => _saving = true);
    try {
      final body = <String, dynamic>{
        'name':           _nameCtrl.text.trim(),
        'sku':            _skuCtrl.text.trim(),
        'unit':           _unitCtrl.text.trim().isEmpty
            ? 'Sản phẩm' : _unitCtrl.text.trim(),
        'unitPerPack':    double.tryParse(_perPackCtrl.text.replaceAll(',', '.')) ?? 1,
        'ingredientType': _typeIdx == 0 ? 'MAIN' : 'SUB',
        'addonPrice':     double.tryParse(_addonPriceCtrl.text) ?? 0,
        // 2026-12-30 (ý #4): KCT → -2, còn lại clamp 0..15.
        'vatPercent':     _kct ? -2 : (int.tryParse(_vatCtrl.text.trim()) ?? 0).clamp(0, 15),
        // Ý 1 — bán món nóng
        'hotSaleEnabled': _hotEnabled,
        'hotSalesPerBag': _hotEnabled ? int.tryParse(_hotPerBagCtrl.text) : null,
        'hotQtyPerSale':  _hotEnabled ? double.tryParse(_hotQtyCtrl.text) : null,
        'hotSaleUnit':    _hotEnabled ? _hotUnitCtrl.text.trim() : null,
        // Ý 2 — bán xé lẻ (tỷ lệ quy đổi = unitPerPack, đơn vị = unit)
        'looseSaleEnabled': _looseEnabled,
        'looseUnit':        _looseEnabled ? _looseUnit : null,
      };

      if (_isEdit) {
        final id = widget.ingredient!['id'] as int;
        if (widget.useAdminApi) {           // ← THÊM
          await AdminService.instance.updateIngredient(id, body);
        } else {
          await PosService.instance.updateIngredient(id, body);
        }
      } else {
        if (widget.useAdminApi) {
          // Admin API chỉ trả bool → bỏ qua step-2 pool prompt
          await AdminService.instance.createIngredient(body);
        } else {
          final created = await PosService.instance.createIngredient(body);
          // Phase 6.1 — Step 2: hỏi add vào POOL có sẵn
          final newIngId = (created['id'] as num?)?.toInt();
          final newIngName = (created['name'] as String?)
              ?? (body['name'] as String? ?? '');
          if (newIngId != null && mounted) {
            await _showAddToPoolSheet(newIngId, newIngName);
          }
        }
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        PosFormHelpers.showError(context, e);
        setState(() => _saving = false);
      }
    }
  }

  /// Phase 6.1 — Sau khi tạo NL mới, hỏi admin: muốn add vào POOL có sẵn không?
  /// SINGLE template đã auto-tạo ở BE. POOL cần admin chọn thêm.
  Future<void> _showAddToPoolSheet(int ingredientId, String ingredientName) async {
    List<ComboLineTemplateModel> pools = [];
    try {
      pools = await PosService.instance.listComboLineTemplates(
        includeInactive: false,
        type: TemplateType.pool,
      );
    } catch (_) {
      return;  // lỗi load → bỏ qua, admin có thể add tay sau
    }
    if (!mounted || pools.isEmpty) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => _AddToPoolSheet(
        ingredientId: ingredientId,
        ingredientName: ingredientName,
        pools: pools,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark  = Theme.of(context).brightness == Brightness.dark;
    final cs      = Theme.of(context).colorScheme;
    final surface = posSurface(isDark);
    final bottom  = MediaQuery.of(context).viewInsets.bottom
        + MediaQuery.of(context).padding.bottom + 16;

    return GestureDetector(
      onTap: () => FocusScope.of(context).unfocus(),
      child: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(20, 0, 20, bottom),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              PosFormHelpers.handle(isDark),
              PosFormHelpers.titleRow(
                isDark: isDark,
                icon:  _isEdit ? Icons.edit_rounded : Icons.add_rounded,
                label: _isEdit ? 'Chỉnh sửa nguyên liệu' : 'Thêm nguyên liệu',
              ),
              const SizedBox(height: 20),

              // ── Tên ──────────────────────────────────────────
              PosFormField(
                controller: _nameCtrl,
                label: 'Tên nguyên liệu *',
                hint: 'VD: Hotdog, Mozzarella...',
                isDark: isDark,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập tên' : null,
              ),
              const SizedBox(height: 14),

              // ── Mã nguyên liệu (SKU) ─────────────────────────
              PosFormField(
                controller: _skuCtrl,
                label: 'Mã nguyên liệu (SKU) *',
                hint: 'VD: NL001',
                isDark: isDark,
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập mã nguyên liệu' : null,
              ),
              const SizedBox(height: 14),

              // ── Đơn vị tính ───────────────────────────────────
              PosFormHelpers.sectionLabel('Đơn vị tính', isDark),
              _UnitInputField(
                controller: _unitCtrl,
                isDark: isDark,
                onChanged: (_) => setState(() {}),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
                child: Text(
                  'VD: 1 bịch xúc xích = 5 Cây → đơn vị "Cây", số lẻ 5',
                  style: TextStyle(fontSize: 11, color: posTxtSec(isDark).withOpacity(0.7)),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
                child: Text(
                  'Đây là đơn vị dùng để đếm khi trừ kho. VD: 200gr thịt bò → đơn vị "Gr", định lượng 200.',
                  style: TextStyle(fontSize: 11, color: posTxtSec(isDark).withOpacity(0.7)),
                ),
              ),

              // ── Số lẻ / bịch ──────────────────────────────────
              PosFormField(
                controller: _perPackCtrl,
                label: '1 bịch/túi/kg = ? ${_unitCtrl.text.trim().isEmpty ? "đơn vị" : _unitCtrl.text.trim()} *',
                hint: '1',
                isDark: isDark,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                validator: (v) {
                  final n = double.tryParse((v ?? '').replaceAll(',', '.'));
                  if (n == null || n <= 0) return 'Nhập số > 0';
                  return null;
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 4, 4, 14),
                child: Text(
                  'VD: 1 bịch xúc xích = 5 cây → nhập 5\n'
                      '    1 Kg thịt bò = 1000 gr → nhập 1000',
                  style: TextStyle(fontSize: 11, color: posTxtSec(isDark).withOpacity(0.7)),
                ),
              ),

              // ── Loại nguyên liệu ──────────────────────────────
              PosFormHelpers.sectionLabel('Loại nguyên liệu', isDark),
              PosSegmentControl(
                options: const ['Chính', 'Phụ'],
                icons:   const [Icons.star_rounded, Icons.star_border_rounded],
                selected: _typeIdx,
                isDark: isDark,
                onChanged: (i) => setState(() => _typeIdx = i),
              ),
              const SizedBox(height: 14),

              // ── Giá Addon ─────────────────────────────────────
              PosFormHelpers.sectionLabel('Giá Addon (khi dùng trong nhóm thêm món)', isDark),
              PosFormField(
                controller: _addonPriceCtrl,
                label: 'Giá Addon',
                hint: '0',
                isDark: isDark,
                keyboardType: const TextInputType.numberWithOptions(decimal: false),
                suffixText: 'đ',
                validator: (v) {
                  final n = double.tryParse(v ?? '');
                  if (n == null || n < 0) return 'Nhập giá ≥ 0';
                  return null;
                },
              ),
              PosFormHelpers.infoBox('0 = không tính tiền thêm khi chọn nguyên liệu này', isDark),

              const SizedBox(height: 8),

              // ── VAT (dùng khi lên hóa đơn combo) ──────────────
              // 2026-12-30 (ý #4): nhập tự do 0..15% + checkbox KCT.
              PosFormHelpers.sectionLabel('Thuế VAT (khi lên hóa đơn trong combo)', isDark),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _vatCtrl,
                      enabled: !_kct,
                      keyboardType:
                      const TextInputType.numberWithOptions(decimal: false),
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: InputDecoration(
                        labelText: 'VAT (%) — 0 đến 15',
                        hintText: 'VD: 8',
                        filled: true,
                        fillColor:
                        (isDark ? Colors.white : Colors.black).withOpacity(0.04),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                      ),
                      validator: (v) {
                        if (_kct) return null;
                        final n = int.tryParse((v ?? '').trim());
                        if (n == null) return 'Nhập 0..15';
                        if (n < 0 || n > 15) return '0 đến 15';
                        return null;
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  // KCT = không chịu thuế (-2)
                  InkWell(
                    onTap: () => setState(() => _kct = !_kct),
                    borderRadius: BorderRadius.circular(8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Checkbox(
                        value: _kct,
                        onChanged: (v) => setState(() => _kct = v ?? false),
                      ),
                      const Text('KCT'),
                    ]),
                  ),
                ],
              ),
              PosFormHelpers.infoBox(
                  'Nhập VAT tự do 0..15%. Tick "KCT" nếu hàng không chịu thuế.', isDark),

              const SizedBox(height: 8),
              Divider(color: posDivider(isDark)),

              // ── Ý 1: Bán món nóng ─────────────────────────────
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Bán món nóng (xé bịch bán theo phần)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                        color: posTxtPri(isDark))),
                value: _hotEnabled,
                activeColor: cs.primary,
                onChanged: (v) => setState(() => _hotEnabled = v),
              ),
              if (_hotEnabled) ...[
                PosFormField(
                  controller: _hotPerBagCtrl,
                  label: '1 bịch bán được ? phần *',
                  hint: 'VD: 4',
                  isDark: isDark,
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    if (!_hotEnabled) return null;
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 1) return 'Nhập số ≥ 1';
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: PosFormField(
                      controller: _hotQtyCtrl,
                      label: 'Định lượng mỗi phần',
                      hint: 'VD: 0.15',
                      isDark: isDark,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 90,
                    child: PosFormField(
                      controller: _hotUnitCtrl,
                      label: 'Đơn vị',
                      hint: 'kg',
                      isDark: isDark,
                    ),
                  ),
                ]),
                PosFormHelpers.infoBox(
                    'Số bịch tiêu hao = làm tròn lên (tổng phần ÷ số phần mỗi bịch). '
                        'Phần này không đối soát tồn cuối ca.', isDark),
              ],

              const SizedBox(height: 4),
              Divider(color: posDivider(isDark)),

              // ── Ý 2: Bán xé lẻ ────────────────────────────────
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Cho phép bán xé lẻ (theo miếng, giá tay)',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600,
                        color: posTxtPri(isDark))),
                value: _looseEnabled,
                activeColor: cs.primary,
                onChanged: (v) => setState(() => _looseEnabled = v),
              ),
              if (_looseEnabled) ...[
                const SizedBox(height: 6),
                PosFormHelpers.sectionLabel('Đơn vị nhỏ nhất khi xé lẻ', isDark),
                DropdownButtonFormField<String>(
                  value: _looseUnit,
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: posBg(isDark),
                    contentPadding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: posDivider(isDark))),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: posDivider(isDark))),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide(color: cs.primary, width: 1.5)),
                  ),
                  style: TextStyle(fontSize: 14, color: posTxtPri(isDark)),
                  dropdownColor: posSurface(isDark),
                  isExpanded: true,
                  items: _looseUnitOptions
                      .map((u) => DropdownMenuItem(value: u, child: Text(u)))
                      .toList(),
                  onChanged: (v) => setState(() => _looseUnit = v ?? 'Miếng'),
                ),
                const SizedBox(height: 6),
                PosFormHelpers.infoBox(
                    'Khi bán xé lẻ: 1 ${_unitCtrl.text.trim().isEmpty ? "bịch" : _unitCtrl.text.trim()} '
                        '= ${_perPackCtrl.text.trim().isEmpty ? "?" : _perPackCtrl.text.trim()} $_looseUnit. '
                        'Long-press sản phẩm để nhập số $_looseUnit + giá tay.'
                        '${(_looseUnit == "Kg" || _looseUnit == "Lít") ? " (cho phép nhập số lẻ)" : ""}',
                    isDark),
              ],

              const SizedBox(height: 20),

              PosFormHelpers.saveButton(
                label: _isEdit ? 'Lưu thay đổi' : 'Lưu',
                saving: _saving,
                onTap: _save,
              ),
              const SizedBox(height: 8),
            ]),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Phase 6.1 — Sheet "Add to POOL" sau khi tạo NL mới
// ═══════════════════════════════════════════════════════════════════════

class _AddToPoolSheet extends StatefulWidget {
  final int ingredientId;
  final String ingredientName;
  final List<ComboLineTemplateModel> pools;
  const _AddToPoolSheet({
    required this.ingredientId,
    required this.ingredientName,
    required this.pools,
  });

  @override
  State<_AddToPoolSheet> createState() => _AddToPoolSheetState();
}

class _AddToPoolSheetState extends State<_AddToPoolSheet> {
  int? _picked;
  final _priceCtrl = TextEditingController(text: '0');
  final _nameOverrideCtrl = TextEditingController();
  bool _adding = false;

  @override
  void dispose() {
    _priceCtrl.dispose();
    _nameOverrideCtrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    if (_picked == null) {
      Navigator.pop(context);
      return;
    }
    setState(() => _adding = true);
    try {
      await PosService.instance.addMemberToTemplate(
        _picked!,
        ingredientId: widget.ingredientId,
        quantityPerPortion: 1,
        linePriceShare: double.tryParse(_priceCtrl.text.trim()) ?? 0,
        invoiceNameOverride: _nameOverrideCtrl.text.trim().isEmpty
            ? null
            : _nameOverrideCtrl.text.trim(),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Đã thêm "${widget.ingredientName}" vào POOL')),
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi: $e')),
        );
        setState(() => _adding = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const Expanded(child: Text(
              'Thêm vào POOL?',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            )),
            IconButton(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.close),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            'Nguyên liệu "${widget.ingredientName}" đã được tạo. '
                'Chọn POOL template để thêm nó vào, hoặc bỏ qua.',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
          const SizedBox(height: 12),
          Container(
            constraints: const BoxConstraints(maxHeight: 250),
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: widget.pools.length,
              itemBuilder: (_, i) {
                final p = widget.pools[i];
                return RadioListTile<int>(
                  value: p.id,
                  groupValue: _picked,
                  onChanged: (v) => setState(() => _picked = v),
                  title: Text(p.name,
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${p.members.length} NL',
                      style: const TextStyle(fontSize: 11)),
                  dense: true,
                );
              },
            ),
          ),
          if (_picked != null) ...[
            const Divider(),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _priceCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Giá riêng trong POOL',
                    suffixText: 'đ',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  keyboardType: TextInputType.number,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _nameOverrideCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên HĐ (optional)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ]),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Bỏ qua'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: (_picked == null || _adding) ? null : _add,
                child: _adding
                    ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Thêm vào POOL'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════
// Helper widget cho input đơn vị
// ═══════════════════════════════════════════════════════════════════════

class _UnitInputField extends StatefulWidget {
  final TextEditingController controller;
  final bool isDark;
  final ValueChanged<String>? onChanged;

  const _UnitInputField({
    required this.controller,
    required this.isDark,
    this.onChanged,
  });

  @override
  State<_UnitInputField> createState() => _UnitInputFieldState();
}

class _UnitInputFieldState extends State<_UnitInputField> {
  static const _options = [
    'Cái', 'Cây', 'Miếng', 'Lát', 'Viên',
    'Kg', 'Gr', 'Lít', 'Ml',
    'Bịch', 'Túi', 'Hộp', 'Chai', 'Gói', 'Lọ',
    'Khác...',
  ];

  bool _isCustom = false;

  @override
  void initState() {
    super.initState();
    // Nếu giá trị hiện tại không nằm trong list → mở chế độ tự nhập
    final val = widget.controller.text;
    _isCustom = val.isNotEmpty && !_options.contains(val) && val != 'Khác...';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = widget.isDark;

    if (_isCustom) {
      // Chế độ tự nhập — có nút quay lại dropdown
      return Row(children: [
        Expanded(
          child: TextFormField(
            controller: widget.controller,
            autofocus: true,
            style: TextStyle(fontSize: 14, color: posTxtPri(isDark)),
            decoration: InputDecoration(
              labelText: 'Nhập đơn vị *',
              hintText: 'VD: Muỗng, Tô, Phần...',
              filled: true,
              fillColor: posBg(isDark),
              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              border:        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: posDivider(isDark))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: posDivider(isDark))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: cs.primary, width: 1.5)),
              labelStyle: TextStyle(fontSize: 13, color: posTxtSec(isDark)),
              hintStyle:  TextStyle(fontSize: 13, color: posTxtSec(isDark).withOpacity(0.6)),
              suffixIcon: IconButton(
                icon: Icon(Icons.list_rounded, size: 18, color: cs.primary),
                tooltip: 'Chọn từ danh sách',
                onPressed: () => setState(() {
                  _isCustom = false;
                  widget.controller.text = _options.first;
                  widget.onChanged?.call(_options.first);
                }),
              ),
            ),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Vui lòng nhập đơn vị' : null,
            onChanged: widget.onChanged,
          ),
        ),
      ]);
    }

    // Chế độ dropdown
    final currentVal = _options.contains(widget.controller.text)
        ? widget.controller.text
        : _options.first;

    return DropdownButtonFormField<String>(
      value: currentVal,
      decoration: InputDecoration(
        labelText: 'Đơn vị tính *',
        filled: true,
        fillColor: posBg(isDark),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        border:        OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: posDivider(isDark))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: posDivider(isDark))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: cs.primary, width: 1.5)),
        labelStyle: TextStyle(fontSize: 13, color: posTxtSec(isDark)),
      ),
      style: TextStyle(fontSize: 14, color: posTxtPri(isDark)),
      dropdownColor: posSurface(isDark),
      isExpanded: true,
      items: _options.map((u) => DropdownMenuItem(
        value: u,
        child: Text(
          u,
          style: TextStyle(
            fontSize: 14,
            color: u == 'Khác...' ? cs.primary : posTxtPri(isDark),
            fontWeight: u == 'Khác...' ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      )).toList(),
      onChanged: (v) {
        if (v == null) return;
        if (v == 'Khác...') {
          // Chuyển sang chế độ tự nhập, xóa text để user nhập mới
          setState(() {
            _isCustom = true;
            widget.controller.text = '';
          });
        } else {
          widget.controller.text = v;
          widget.onChanged?.call(v);
        }
      },
      validator: (_) => widget.controller.text.trim().isEmpty ? 'Vui lòng chọn đơn vị' : null,
    );
  }
}
