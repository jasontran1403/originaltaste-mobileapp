import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../data/models/pos/combo_line_template_model.dart';
import '../../../services/pos_service.dart';
import '../../../shared/widgets/app_toast.dart';

/// Page "Mẫu dòng hóa đơn" — Phase 6 + 6.1.
/// Nằm trong tab "Quản lý menu" (đã có passcode).
class ComboLineTemplatePage extends StatefulWidget {
  const ComboLineTemplatePage({super.key});

  @override
  State<ComboLineTemplatePage> createState() => _ComboLineTemplatePageState();
}

class _ComboLineTemplatePageState extends State<ComboLineTemplatePage> {
  final _pos = PosService.instance;
  bool _loading = true;
  bool _includeInactive = false;
  TemplateType? _filterType;   // null = tất cả
  List<ComboLineTemplateModel> _templates = [];
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final list = await _pos.listComboLineTemplates(
          includeInactive: _includeInactive, type: _filterType);
      if (!mounted) return;
      setState(() {
        _templates = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Lỗi tải template: $e')));
    }
  }

  /// Phase #25 — reload im lặng (không bật spinner) sau khi lưu editor.
  /// Giữ nguyên scroll position + filter chip hiện tại.
  Future<void> _silentLoad() async {
    try {
      final list = await _pos.listComboLineTemplates(
          includeInactive: _includeInactive, type: _filterType);
      if (mounted) setState(() => _templates = list);
    } catch (_) {/* im lặng */}
  }

  List<ComboLineTemplateModel> get _filtered {
    if (_query.trim().isEmpty) return _templates;
    final q = _query.toLowerCase();
    return _templates.where((t) => t.name.toLowerCase().contains(q)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            Row(children: [
              Expanded(
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Tìm template theo tên...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => setState(() => _query = v),
                ),
              ),
              const SizedBox(width: 8),
              Column(mainAxisSize: MainAxisSize.min, children: [
                const Text('Hiện ẩn', style: TextStyle(fontSize: 11)),
                Switch(
                  value: _includeInactive,
                  onChanged: (v) {
                    setState(() => _includeInactive = v);
                    _load();
                  },
                ),
              ]),
            ]),
            const SizedBox(height: 8),
            // Filter by type
            Row(children: [
              const Text('Lọc:', style: TextStyle(fontSize: 12)),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Tất cả'),
                selected: _filterType == null,
                onSelected: (_) {
                  setState(() => _filterType = null);
                  _load();
                },
              ),
              const SizedBox(width: 6),
              for (final t in TemplateType.values) ...[
                ChoiceChip(
                  label: Text(templateTypeLabel(t)),
                  selected: _filterType == t,
                  onSelected: (_) {
                    setState(() => _filterType = t);
                    _load();
                  },
                ),
                const SizedBox(width: 6),
              ],
            ]),
          ]),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _filtered.isEmpty
              ? const Center(child: Text('Chưa có template nào'))
              : ListView.separated(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
            itemCount: _filtered.length,
            separatorBuilder: (_, __) => const SizedBox(height: 4),
            itemBuilder: (_, i) => _tile(_filtered[i]),
          ),
        ),
      ]),
      Positioned(
        right: 16,
        bottom: MediaQuery.of(context).padding.bottom + 100,
        child: FloatingActionButton.extended(
          onPressed: () => _openEditor(null),
          icon: const Icon(Icons.add),
          label: const Text('Tạo template'),
        ),
      ),
    ]);
  }

  Color _typeColor(TemplateType t) {
    switch (t) {
      case TemplateType.single: return Colors.blueGrey;
      case TemplateType.group: return Colors.orange;
      case TemplateType.pool: return Colors.purple;
    }
  }

  Widget _tile(ComboLineTemplateModel t) {
    return Card(
      child: ListTile(
        title: Row(children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            margin: const EdgeInsets.only(right: 8),
            decoration: BoxDecoration(
              color: _typeColor(t.type).withOpacity(0.15),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(templateTypeLabel(t.type),
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold,
                    color: _typeColor(t.type))),
          ),
          Expanded(
            child: Text(t.name,
                style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: t.isActive ? null : Colors.grey)),
          ),
          if (!t.isActive)
            const Padding(
              padding: EdgeInsets.only(right: 8),
              child: Chip(label: Text('Ẩn'), visualDensity: VisualDensity.compact),
            ),
          if (t.inUse)
            const Chip(
              label: Text('Đang dùng'),
              backgroundColor: Color(0xFFE3F2FD),
              visualDensity: VisualDensity.compact,
            ),
        ]),
        subtitle: Text(
          '${t.members.length} NL · ${_vnd(t.linePrice)}'
              '${t.vatPercent != null ? " · VAT ${t.vatPercent}%" : ""}',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(
            icon: const Icon(Icons.edit, size: 20),
            onPressed: () => _openEditor(t),
          ),
          IconButton(
            icon: const Icon(Icons.delete, size: 20, color: Colors.red),
            onPressed: t.inUse ? null : () => _confirmDelete(t),
          ),
        ]),
      ),
    );
  }

  Future<void> _confirmDelete(ComboLineTemplateModel t) async {
    // Phase #33 — dùng `dialogCtx` của dialog cho Navigator.pop. Trước đây
    // `builder: (_)` + `Navigator.pop(context, ...)` → pop context PAGE →
    // GoRouter pop root route → "currentConfiguration.isNotEmpty" assertion +
    // "!_debugLocked" → đen màn. Cùng bug pattern đã fix ở _deleteBatch Phase #3.
    final ok = await showDialog<bool>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: Text('Xóa template "${t.name}"?'),
          content: const Text('Hành động không hoàn tác.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(dialogCtx, false),
                child: const Text('Hủy')),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: Colors.red),
                onPressed: () => Navigator.pop(dialogCtx, true),
                child: const Text('Xóa')),
          ],
        ));
    if (ok == true) {
      try {
        await _pos.deleteComboLineTemplate(t.id);
        _load();
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Lỗi xóa: $e')));
      }
    }
  }

  Future<void> _openEditor(ComboLineTemplateModel? existing) async {
    final isEdit = existing != null;
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        maxChildSize: 0.95,
        builder: (_, scrollCtrl) => _TemplateEditor(
          existing: existing,
          scrollController: scrollCtrl,
        ),
      ),
    );
    // Phase #25 — reload im lặng + toast (giữ filter / scroll).
    if (changed == true && mounted) {
      await _silentLoad();
      if (mounted) {
        AppToast.success(context,
            isEdit ? 'Đã cập nhật template' : 'Đã thêm template');
      }
    }
  }

  static String _vnd(double v) {
    final s = v.toInt().toString();
    final b = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
      b.write(s[i]);
    }
    return '${b.toString()}đ';
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// EDITOR SHEET
// ═══════════════════════════════════════════════════════════════════════════

class _DecimalLimitFormatter extends TextInputFormatter {
  final int maxDecimals;
  _DecimalLimitFormatter(this.maxDecimals);
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final t = newValue.text;
    if (t.isEmpty) return newValue;
    if (!RegExp(r'^\d*\.?\d*$').hasMatch(t)) return oldValue;
    final dot = t.indexOf('.');
    if (dot >= 0 && t.length - dot - 1 > maxDecimals) return oldValue;
    return newValue;
  }
}

class _TemplateEditor extends StatefulWidget {
  final ComboLineTemplateModel? existing;
  final ScrollController scrollController;

  const _TemplateEditor({required this.existing, required this.scrollController});

  @override
  State<_TemplateEditor> createState() => _TemplateEditorState();
}

class _TemplateEditorState extends State<_TemplateEditor> {
  final _pos = PosService.instance;
  final _nameCtrl = TextEditingController();
  final _priceCtrl = TextEditingController();
  TemplateType _type = TemplateType.group;   // default khi tạo mới: GROUP
  int _vat = 8;
  bool _isActive = true;
  bool _saving = false;

  final List<_MemberRow> _members = [];
  List<Map<String, dynamic>> _allIngredients = [];
  bool _loadingIngs = true;

  bool get _isEdit => widget.existing != null;
  // Phase #21 — Chỉ SINGLE inUse mới lock cấu trúc (không cho add/remove NL).
  // GROUP/POOL inUse: cho phép add/remove NL — đơn cũ đã snapshot nên không ảnh hưởng.
  bool get _lockStructure =>
      widget.existing?.inUse == true && _type == TemplateType.single;
  // Lock đổi TYPE khi inUse (để tránh GROUP↔POOL↔SINGLE lệch logic).
  bool get _lockType => widget.existing?.inUse == true;
  bool get _isSingle => _type == TemplateType.single;
  bool get _isGroup => _type == TemplateType.group;
  bool get _isPool => _type == TemplateType.pool;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    if (e != null) {
      _nameCtrl.text = e.name;
      _priceCtrl.text = e.linePrice.toInt().toString();
      _type = e.type;
      _vat = e.vatPercent ?? 8;
      _isActive = e.isActive;
      for (final m in e.members) {
        _members.add(_MemberRow(
          ingredientId: m.ingredientId,
          ingredientName: m.ingredientName,
          qty: m.quantityPerPortion,
          priceShare: m.linePriceShare,
          invoiceNameOverride: m.invoiceNameOverride,
          vat: m.vatPercent ?? 8,
          // Phase 7 — giá app
          priceShareShopee: m.linePriceShareShopee,
          priceShareGrab: m.linePriceShareGrab,
          priceShareXanhSm: m.linePriceShareXanhSm,
        ));
      }
    }
    _loadIngredients();
    _loadStoreChannels();
  }

  // Phase 7 — store sells on which channel? → UI hiện conditional field giá app.
  bool _storeSellShopee = false;
  bool _storeSellGrab = false;
  bool _storeSellXanhSm = false;

  Future<void> _loadStoreChannels() async {
    try {
      final info = await PosService.instance.getStoreInfo();
      if (!mounted) return;
      setState(() {
        // Store entity hiện không có cờ isShopee/Grab/XanhSm (fee rate >0 thì bán).
        _storeSellShopee = ((info['shopeeRate'] as num?)?.toDouble() ?? 0) > 0;
        _storeSellGrab   = ((info['grabRate']   as num?)?.toDouble() ?? 0) > 0;
        _storeSellXanhSm = ((info['xanhSmRate'] as num?)?.toDouble() ?? 0) > 0;
      });
    } catch (_) {/* bỏ qua, chỉ không hiện field app */}
  }

  Future<void> _loadIngredients() async {
    try {
      final list = await _pos.getIngredients();
      if (!mounted) return;
      setState(() {
        _allIngredients = list;
        _loadingIngs = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadingIngs = false);
    }
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _priceCtrl.dispose();
    for (final m in _members) m.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: Color(0xFFE0E0E0)))),
          child: Row(children: [
            IconButton(
                onPressed: () => Navigator.pop(context, false),
                icon: const Icon(Icons.close)),
            Expanded(
              child: Text(_isEdit ? 'Sửa template' : 'Tạo template mới',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.bold)),
            ),
            if (_lockStructure)
              const Padding(
                padding: EdgeInsets.only(right: 8),
                child: Tooltip(
                  message: 'Template đang được dùng, chỉ sửa được giá/tên',
                  child: Icon(Icons.lock_outline, size: 18, color: Colors.orange),
                ),
              ),
            FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                    width: 16, height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Lưu')),
          ]),
        ),
        Expanded(
          child: ListView(controller: widget.scrollController, padding: const EdgeInsets.all(12), children: [
            // ── Loại template ──
            if (!_isEdit)
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Loại template:', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 6, children: [
                    for (final t in [TemplateType.group, TemplateType.pool])
                      ChoiceChip(
                        label: Text(templateTypeLabel(t)),
                        selected: _type == t,
                        // Phase #21 — Khóa đổi type khi inUse (đã có đơn snapshot).
                        onSelected: _lockType
                            ? null
                            : (_) => setState(() => _type = t),
                      ),
                  ]),
                  const SizedBox(height: 4),
                  Text(
                    _isGroup
                        ? 'GROUP: N nguyên liệu gộp thành 1 dòng HĐ với tên template.'
                        : 'POOL: N nguyên liệu thành N dòng HĐ riêng, mỗi NL có giá + tên override riêng.',
                    style: const TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'SINGLE tự tạo khi bạn thêm nguyên liệu mới (không chọn ở đây).',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ]),
              )
            else
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF5F5F5),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(children: [
                  const Text('Loại: ', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text(templateTypeLabel(_type)),
                ]),
              ),
            const SizedBox(height: 12),
            // ── Tên template ──
            TextField(
              controller: _nameCtrl,
              decoration: InputDecoration(
                labelText: 'Tên hiển thị trên hóa đơn *',
                hintText: _isPool ? 'VD: Pool xúc xích' : 'VD: Burger tôm',
                border: const OutlineInputBorder(),
                suffixIcon: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _nameCtrl,
                  builder: (_, v, __) => v.text.isEmpty
                      ? const SizedBox.shrink()
                      : IconButton(
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: () => _nameCtrl.clear(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            // ── Giá template (chỉ hiện cho GROUP; POOL không cần vì giá per-member) ──
            if (!_isPool)
              TextField(
                controller: _priceCtrl,
                decoration: const InputDecoration(
                  labelText: 'Giá dòng HĐ *',
                  suffixText: 'đ',
                  border: OutlineInputBorder(),
                ),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() {}),
              ),
            if (!_isPool) const SizedBox(height: 12),
            // ── VAT nhập tự do 0..15% ── (chỉ SINGLE/GROUP; POOL thì VAT per-NL)
            // 2026-12-30 (ý #4): bỏ chips cố định 0/8/10/12, cho nhập tự do.
            if (!_isPool) ...[
              Row(children: [
                const Text('VAT:', style: TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                _InlineVatField(
                  value: _vat,
                  onChanged: (v) => setState(() => _vat = v),
                ),
                const SizedBox(width: 8),
                const Text('%  (0–15)', style: TextStyle(color: Colors.grey)),
              ]),
              const SizedBox(height: 12),
            ],
            if (_isPool)
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '💡 POOL: VAT đặt riêng cho từng NL bên dưới (mặc định 8%). '
                      'Dùng khi gộp nước suối 8% + coca 10% chung 1 template.',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            Row(children: [
              const Text('Trạng thái:'),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(_isActive ? 'Đang dùng' : 'Đã ẩn'),
                selected: _isActive,
                onSelected: (_) => setState(() => _isActive = !_isActive),
              ),
            ]),
            const Divider(height: 24),
            Row(children: [
              const Text('Nguyên liệu',
                  style: TextStyle(fontWeight: FontWeight.bold)),
              const Spacer(),
              // Bulk set giá: chỉ hiện cho GROUP/POOL (SINGLE có 1 NL)
              if (!_lockStructure && !_isSingle)
                TextButton.icon(
                  onPressed: _bulkSetPrice,
                  icon: const Icon(Icons.price_change, size: 18),
                  label: Text(_isPool ? 'Set giá đồng loạt' : 'Set giá hàng loạt'),
                ),
              // Set VAT đồng loạt: chỉ POOL (SINGLE/GROUP đã có VAT header)
              if (!_lockStructure && _isPool && _members.isNotEmpty)
                TextButton.icon(
                  onPressed: _bulkSetVat,
                  icon: const Icon(Icons.percent, size: 18),
                  label: const Text('Set VAT đồng loạt'),
                ),
              // Thêm NL: SINGLE chỉ cho add khi chưa có NL nào
              if (!_lockStructure && !(_isSingle && _members.isNotEmpty))
                TextButton.icon(
                  onPressed: _openAddIngredient,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Thêm NL'),
                ),
            ]),
            if (_isSingle)
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(top: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFE3F2FD),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  '💡 SINGLE: đúng 1 nguyên liệu. Muốn đổi → xóa cái cũ rồi thêm mới.',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            if (_lockStructure)
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 8),
                color: const Color(0xFFFFF3E0),
                child: const Text(
                  'Template SINGLE đang được dùng. Chỉ sửa được giá/SL/tên override, '
                      'không thêm/xóa NL. Muốn khác → tạo template mới.',
                  style: TextStyle(fontSize: 12),
                ),
              )
            else if (_lockType)
            // Phase #21 — GROUP/POOL inUse: cho add/remove NL, chỉ khóa đổi type.
              Container(
                padding: const EdgeInsets.all(8),
                margin: const EdgeInsets.only(bottom: 8),
                color: const Color(0xFFE3F2FD),
                child: const Text(
                  'Template đang được dùng. Thêm/bớt NL OK — đơn cũ đã snapshot nên '
                      'không bị ảnh hưởng. Chỉ khóa đổi loại (GROUP ↔ POOL).',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            const SizedBox(height: 8),
            if (_members.isEmpty)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: Text('Chưa có nguyên liệu nào')),
              )
            else
              ..._members.asMap().entries.map((e) => _memberRow(e.key, e.value)),
            const SizedBox(height: 16),
            if (!_isPool) _groupSummaryBox(),
            if (_isPool) _poolSummaryBox(),
          ]),
        ),
      ]),
    );
  }

  Widget _memberRow(int idx, _MemberRow m) {
    return Card(
      margin: const EdgeInsets.only(bottom: 4),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(children: [
          Row(children: [
            Expanded(child: Text(m.ingredientName, overflow: TextOverflow.ellipsis)),
            SizedBox(
              width: 80,
              child: TextField(
                controller: m.qtyCtrl,
                decoration: const InputDecoration(
                    labelText: 'SL/phần',
                    isDense: true,
                    border: OutlineInputBorder()),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [_DecimalLimitFormatter(3)],
                onChanged: (v) {
                  m.qty = double.tryParse(v) ?? 1;
                },
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 110,
              child: TextField(
                controller: m.priceCtrl,
                decoration: const InputDecoration(
                    labelText: 'Giá',
                    isDense: true,
                    suffixText: 'đ',
                    border: OutlineInputBorder()),
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (v) {
                  m.priceShare = double.tryParse(v) ?? 0;
                  setState(() {});
                },
              ),
            ),
            if (!_lockStructure)
              IconButton(
                icon: const Icon(Icons.close, size: 18, color: Colors.red),
                onPressed: () => setState(() {
                  _members[idx].dispose();
                  _members.removeAt(idx);
                }),
              ),
          ]),
          // POOL only: VAT per-NL + tên override riêng
          // 2026-12-30 (ý #4): VAT nhập tự do 0..15% thay chips cố định.
          if (_isPool) ...[
            const SizedBox(height: 6),
            Row(children: [
              const Text('VAT:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(width: 6),
              _InlineVatField(
                value: m.vat,
                onChanged: (v) => setState(() => m.vat = v),
              ),
              const SizedBox(width: 6),
              const Text('%  (0–15)',
                  style: TextStyle(fontSize: 11, color: Colors.grey)),
            ]),
            const SizedBox(height: 6),
            TextField(
              controller: m.nameOverrideCtrl,
              decoration: InputDecoration(
                labelText: 'Tên HĐ (để trống = dùng "${m.ingredientName}")',
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              onChanged: (v) {
                m.invoiceNameOverride = v.trim().isEmpty ? null : v.trim();
              },
            ),
          ],
          // Phase 7 — Giá riêng theo kênh app (chỉ hiện nếu store bán kênh đó)
          if (_storeSellShopee || _storeSellGrab || _storeSellXanhSm) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: const Color(0xFFFFE082)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text(
                  'Giá riêng theo kênh (để trống = dùng giá tại quán)',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600,
                      color: Color(0xFF795548)),
                ),
                const SizedBox(height: 6),
                Row(children: [
                  if (_storeSellShopee) Expanded(child: _appPriceField(
                    label: 'Shopee', iconColor: const Color(0xFFEE4D2D),
                    controller: m.priceShopeeCtrl,
                    onChanged: (v) => m.priceShareShopee =
                    v.trim().isEmpty ? null : double.tryParse(v),
                  )),
                  if (_storeSellShopee && (_storeSellGrab || _storeSellXanhSm))
                    const SizedBox(width: 6),
                  if (_storeSellGrab) Expanded(child: _appPriceField(
                    label: 'Grab', iconColor: const Color(0xFF00B14F),
                    controller: m.priceGrabCtrl,
                    onChanged: (v) => m.priceShareGrab =
                    v.trim().isEmpty ? null : double.tryParse(v),
                  )),
                  if (_storeSellGrab && _storeSellXanhSm) const SizedBox(width: 6),
                  if (_storeSellXanhSm) Expanded(child: _appPriceField(
                    label: 'XanhSM', iconColor: const Color(0xFF00B14F),
                    controller: m.priceXanhSmCtrl,
                    onChanged: (v) => m.priceShareXanhSm =
                    v.trim().isEmpty ? null : double.tryParse(v),
                  )),
                ]),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  /// Phase 7 — field giá app compact.
  Widget _appPriceField({
    required String label,
    required Color iconColor,
    required TextEditingController controller,
    required void Function(String) onChanged,
  }) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: iconColor, fontSize: 11),
        isDense: true,
        suffixText: 'đ',
        suffixStyle: const TextStyle(fontSize: 11),
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        border: const OutlineInputBorder(),
      ),
      style: const TextStyle(fontSize: 12),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: onChanged,
    );
  }

  Widget _groupSummaryBox() {
    final sumShare =
    _members.fold<double>(0, (s, m) => s + m.priceShare);
    final linePrice = double.tryParse(_priceCtrl.text) ?? 0;
    final matched = sumShare == linePrice || sumShare == 0;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: matched ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Tổng giá member: ${sumShare.toInt()}đ',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Giá template: ${linePrice.toInt()}đ'),
        if (!matched && sumShare > 0)
          const Text('⚠ Tổng giá member phải = giá template (hoặc = 0 để tự dồn vào NL đầu)',
              style: TextStyle(color: Colors.red, fontSize: 12)),
      ]),
    );
  }

  Widget _poolSummaryBox() {
    final sumShare = _members.fold<double>(0, (s, m) => s + m.priceShare);
    final distinctPrices = _members.map((m) => m.priceShare.toInt()).toSet();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF3E5F5),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('POOL · ${_members.length} NL · ${distinctPrices.length} mức giá khác nhau',
            style: const TextStyle(fontWeight: FontWeight.bold)),
        Text('Tổng (nếu khách chọn hết): ${sumShare.toInt()}đ',
            style: const TextStyle(fontSize: 12)),
        const Text('Mỗi NL là 1 dòng HĐ riêng với giá riêng của nó.',
            style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic)),
      ]),
    );
  }

  /// Phase #6 — Sheet thêm NL giữ lại mở sau mỗi lần chọn, cho phép thêm
  /// nhiều NL liên tiếp mà không phải bấm "Thêm NL" nhiều lần. Chỉ khi user
  /// bấm × (Close) hoặc tap ngoài sheet mới đóng.
  Future<void> _openAddIngredient() async {
    if (_loadingIngs) return;
    void addOne(Map<String, dynamic> picked) {
      final ingName = (picked['name'] as String?) ?? '';
      final defaultVat = (picked['vatPercent'] as num?)?.toInt() ?? 8;
      setState(() {
        _members.add(_MemberRow(
          ingredientId: (picked['id'] as num).toInt(),
          ingredientName: ingName,
          qty: 1,
          priceShare: 0,
          vat: defaultVat,
        ));
        if (_members.length == 1 && _nameCtrl.text.trim().isEmpty && !_isPool) {
          _nameCtrl.text = ingName;
        }
      });
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      // Lấy initial candidates; sheet sẽ tự re-filter theo _members current
      // qua callback existingIdsProvider.
      builder: (_) => _IngredientPickerSheet(
        allIngredients: _allIngredients,
        existingIdsProvider: () =>
            _members.map((m) => m.ingredientId).toSet(),
        onPicked: addOne,
      ),
    );
  }

  Future<void> _bulkSetPrice() async {
    // Phase #8 — thêm field app price (Shopee/Grab/XanhSM) để set đồng loạt.
    // Để trống field nào thì không update field đó. Field app chỉ hiện nếu store
    // có bán kênh tương ứng.
    final quanCtrl = TextEditingController();
    final shopeeCtrl = TextEditingController();
    final grabCtrl = TextEditingController();
    final xanhSmCtrl = TextEditingController();

    final applied = await showDialog<_BulkPriceResult?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_isPool
            ? 'Set giá đồng loạt (POOL)'
            : 'Set giá hàng loạt'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 4),
            TextField(
              controller: quanCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                  labelText: 'Giá tại quán (để trống = không đổi)',
                  suffixText: 'đ',
                  border: OutlineInputBorder()),
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            ),
            if (_storeSellShopee || _storeSellGrab || _storeSellXanhSm) ...[
              const SizedBox(height: 16),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Giá theo kênh (để trống = không đổi):',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
                        color: Color(0xFF795548))),
              ),
              const SizedBox(height: 8),
              if (_storeSellShopee) ...[
                TextField(
                  controller: shopeeCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Shopee', suffixText: 'đ',
                      isDense: true, border: OutlineInputBorder()),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 8),
              ],
              if (_storeSellGrab) ...[
                TextField(
                  controller: grabCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Grab', suffixText: 'đ',
                      isDense: true, border: OutlineInputBorder()),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                const SizedBox(height: 8),
              ],
              if (_storeSellXanhSm)
                TextField(
                  controller: xanhSmCtrl,
                  decoration: const InputDecoration(
                      labelText: 'XanhSM', suffixText: 'đ',
                      isDense: true, border: OutlineInputBorder()),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
            ],
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, null),
              child: const Text('Hủy')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, _BulkPriceResult(
                quan:   quanCtrl.text.trim().isEmpty ? null : double.tryParse(quanCtrl.text),
                shopee: shopeeCtrl.text.trim().isEmpty ? null : double.tryParse(shopeeCtrl.text),
                grab:   grabCtrl.text.trim().isEmpty ? null : double.tryParse(grabCtrl.text),
                xanhSm: xanhSmCtrl.text.trim().isEmpty ? null : double.tryParse(xanhSmCtrl.text),
              )),
              child: const Text('Áp dụng')),
        ],
      ),
    );
    if (applied == null) return;
    setState(() {
      for (final m in _members) {
        if (applied.quan != null) {
          m.priceShare = applied.quan!;
          m.priceCtrl.value = TextEditingValue(text: applied.quan!.toInt().toString());
        }
        if (_storeSellShopee && applied.shopee != null) {
          m.priceShareShopee = applied.shopee;
          m.priceShopeeCtrl.value =
              TextEditingValue(text: applied.shopee!.toInt().toString());
        }
        if (_storeSellGrab && applied.grab != null) {
          m.priceShareGrab = applied.grab;
          m.priceGrabCtrl.value =
              TextEditingValue(text: applied.grab!.toInt().toString());
        }
        if (_storeSellXanhSm && applied.xanhSm != null) {
          m.priceShareXanhSm = applied.xanhSm;
          m.priceXanhSmCtrl.value =
              TextEditingValue(text: applied.xanhSm!.toInt().toString());
        }
      }
    });
  }

  Future<void> _bulkSetVat() async {
    int selected = 8;
    // 2026-12-30 (ý #4): nhập VAT tự do 0..15% thay chips cố định.
    final ctrl = TextEditingController(text: '8');
    final confirmed = await showDialog<int?>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setD) {
        return AlertDialog(
          title: const Text('Set VAT đồng loạt (POOL)'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('VAT áp cho MỌI NL trong pool (0–15%):',
                style: TextStyle(fontSize: 12)),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: const TextInputType.numberWithOptions(decimal: false),
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              decoration: const InputDecoration(
                labelText: 'VAT (%)',
                hintText: '0-15',
                border: OutlineInputBorder(),
              ),
              onChanged: (v) {
                int n = int.tryParse(v.trim()) ?? 0;
                if (n < 0) n = 0;
                if (n > 15) n = 15;
                selected = n;
              },
            ),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, null),
                child: const Text('Hủy')),
            FilledButton(
                onPressed: () => Navigator.pop(ctx, selected),
                child: const Text('Áp dụng')),
          ],
        );
      }),
    );
    if (confirmed != null) {
      setState(() {
        for (final m in _members) {
          m.vat = confirmed;
        }
      });
    }
  }

  Future<void> _save() async {
    if (_nameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tên template bắt buộc')));
      return;
    }
    if (_members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Phải có ít nhất 1 nguyên liệu')));
      return;
    }
    if (_isSingle && _members.length != 1) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('SINGLE template phải có đúng 1 nguyên liệu')));
      return;
    }
    final linePrice = double.tryParse(_priceCtrl.text) ?? 0;
    // POOL: linePrice = sum of member prices (để BE biết)
    final effectiveLinePrice = _isPool
        ? _members.fold<double>(0, (s, m) => s + m.priceShare)
        : linePrice;
    final req = CreateComboLineTemplateRequest(
      name: _nameCtrl.text.trim(),
      type: _type,
      linePrice: effectiveLinePrice,
      vatPercent: _vat,
      isActive: _isActive,
      members: [
        for (int i = 0; i < _members.length; i++)
          MemberInput(
            ingredientId: _members[i].ingredientId,
            quantityPerPortion: _members[i].qty,
            linePriceShare: _members[i].priceShare,
            displayOrder: i,
            invoiceNameOverride: _isPool ? _members[i].invoiceNameOverride : null,
            vatPercent: _isPool ? _members[i].vat : null,
            // Phase 7 — giá app (chỉ gửi khi store bán kênh đó + có giá trị)
            linePriceShareShopee: _storeSellShopee ? _members[i].priceShareShopee : null,
            linePriceShareGrab:   _storeSellGrab   ? _members[i].priceShareGrab   : null,
            linePriceShareXanhSm: _storeSellXanhSm ? _members[i].priceShareXanhSm : null,
          ),
      ],
    );
    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await _pos.updateComboLineTemplate(widget.existing!.id, req);
      } else {
        await _pos.createComboLineTemplate(req);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Lỗi lưu: $e')));
        setState(() => _saving = false);
      }
    }
  }
}

/// Phase 8 — kết quả dialog set giá đồng loạt. null = không đổi field đó.
class _BulkPriceResult {
  final double? quan;
  final double? shopee;
  final double? grab;
  final double? xanhSm;
  _BulkPriceResult({this.quan, this.shopee, this.grab, this.xanhSm});
}

class _MemberRow {
  int ingredientId;
  String ingredientName;
  double qty;
  double priceShare;                // giá tại quán (offline)
  String? invoiceNameOverride;
  int vat;        // Phase 6.1 — VAT per-NL (POOL). SINGLE/GROUP: bỏ qua.
  // Phase 7 — giá app (null = chưa set, BE fallback về priceShare)
  double? priceShareShopee;
  double? priceShareGrab;
  double? priceShareXanhSm;

  late final TextEditingController qtyCtrl;
  late final TextEditingController priceCtrl;
  late final TextEditingController nameOverrideCtrl;
  late final TextEditingController priceShopeeCtrl;
  late final TextEditingController priceGrabCtrl;
  late final TextEditingController priceXanhSmCtrl;

  _MemberRow({
    required this.ingredientId,
    required this.ingredientName,
    required this.qty,
    required this.priceShare,
    this.invoiceNameOverride,
    this.vat = 8,
    this.priceShareShopee,
    this.priceShareGrab,
    this.priceShareXanhSm,
  }) {
    qtyCtrl = TextEditingController(text: _fmtQty(qty));
    priceCtrl = TextEditingController(text: priceShare.toInt().toString());
    nameOverrideCtrl = TextEditingController(text: invoiceNameOverride ?? '');
    priceShopeeCtrl = TextEditingController(
        text: priceShareShopee != null ? priceShareShopee!.toInt().toString() : '');
    priceGrabCtrl = TextEditingController(
        text: priceShareGrab != null ? priceShareGrab!.toInt().toString() : '');
    priceXanhSmCtrl = TextEditingController(
        text: priceShareXanhSm != null ? priceShareXanhSm!.toInt().toString() : '');
  }

  void dispose() {
    qtyCtrl.dispose();
    priceCtrl.dispose();
    nameOverrideCtrl.dispose();
    priceShopeeCtrl.dispose();
    priceGrabCtrl.dispose();
    priceXanhSmCtrl.dispose();
  }

  static String _fmtQty(double v) {
    if (v == v.roundToDouble()) return v.toInt().toString();
    return v
        .toStringAsFixed(3)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }
}

/// Phase #6 — Picker sheet redesign: giữ mở để pick nhiều NL liên tiếp.
///   - [allIngredients]: toàn bộ NL (chưa filter).
///   - [existingIdsProvider]: callback trả về set id NL ĐÃ thêm (gọi mỗi rebuild
///     để auto-ẩn NL vừa pick khỏi list).
///   - [onPicked]: gọi mỗi khi user tap 1 NL. Sheet KHÔNG đóng — list tự
///     refresh và loại NL đó.
///   - User đóng sheet bằng nút × hoặc tap ngoài.
class _IngredientPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> allIngredients;
  final Set<int> Function() existingIdsProvider;
  final void Function(Map<String, dynamic> picked) onPicked;
  const _IngredientPickerSheet({
    required this.allIngredients,
    required this.existingIdsProvider,
    required this.onPicked,
  });

  @override
  State<_IngredientPickerSheet> createState() => _IngredientPickerSheetState();
}

class _IngredientPickerSheetState extends State<_IngredientPickerSheet> {
  String _q = '';
  int _pickedCount = 0;

  @override
  Widget build(BuildContext context) {
    // Phase #6 — re-filter MỖI build theo existingIdsProvider để NL vừa pick
    // tự biến mất khỏi list, không phải đóng-mở sheet.
    final existingIds = widget.existingIdsProvider();
    final available = widget.allIngredients
        .where((i) => !existingIds.contains((i['id'] as num).toInt()))
        .toList();
    final filt = _q.trim().isEmpty
        ? available
        : available
        .where((i) => ((i['name'] as String?) ?? '')
        .toLowerCase()
        .contains(_q.toLowerCase()))
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (_, scroll) => Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(children: [
            Expanded(
              child: TextField(
                autofocus: true,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  hintText: _pickedCount > 0
                      ? 'Đã thêm $_pickedCount NL — tiếp tục tìm...'
                      : 'Tìm nguyên liệu...',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _q = v),
              ),
            ),
            IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close)),
          ]),
        ),
        if (_pickedCount > 0)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            color: const Color(0xFFE8F5E9),
            child: Text(
              '✓ Đã thêm $_pickedCount nguyên liệu — chọn tiếp hoặc bấm × để đóng',
              style: const TextStyle(fontSize: 11, color: Color(0xFF2E7D32)),
            ),
          ),
        Expanded(
          child: filt.isEmpty
              ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                available.isEmpty
                    ? 'Đã thêm hết các NL khả dụng.\nBấm × để đóng.'
                    : 'Không tìm thấy NL phù hợp.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
            ),
          )
              : ListView.builder(
            controller: scroll,
            itemCount: filt.length,
            itemBuilder: (_, i) {
              final item = filt[i];
              return ListTile(
                title: Text((item['name'] as String?) ?? ''),
                subtitle: Text((item['unit'] as String?) ?? '',
                    style: const TextStyle(fontSize: 11)),
                trailing: const Icon(Icons.add_circle_outline,
                    size: 20, color: Color(0xFF10B981)),
                onTap: () {
                  widget.onPicked(item);
                  setState(() => _pickedCount++);
                },
              );
            },
          ),
        ),
      ]),
    );
  }
}
/// 2026-12-30 (ý #4) — Ô nhập VAT tự do 0..15% (thay ChoiceChip mốc cố định).
/// Giữ API đơn giản: value:int + onChanged(int) để thay thế chips tại chỗ.
class _InlineVatField extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _InlineVatField({required this.value, required this.onChanged});

  @override
  State<_InlineVatField> createState() => _InlineVatFieldState();
}

class _InlineVatFieldState extends State<_InlineVatField> {
  late final TextEditingController _ctrl =
  TextEditingController(text: widget.value.clamp(0, 15).toString());

  @override
  void didUpdateWidget(covariant _InlineVatField old) {
    super.didUpdateWidget(old);
    // Đồng bộ khi giá trị ngoài thay đổi (vd load template có sẵn) mà ô không focus.
    final cur = int.tryParse(_ctrl.text.trim());
    if (cur != widget.value && !(FocusScope.of(context).hasFocus)) {
      _ctrl.text = widget.value.clamp(0, 15).toString();
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: TextField(
        controller: _ctrl,
        keyboardType: const TextInputType.numberWithOptions(decimal: false),
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textAlign: TextAlign.center,
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          border: OutlineInputBorder(),
          hintText: '0-15',
        ),
        onChanged: (v) {
          int n = int.tryParse(v.trim()) ?? 0;
          if (n < 0) n = 0;
          if (n > 15) n = 15;
          widget.onChanged(n);
        },
      ),
    );
  }
}
