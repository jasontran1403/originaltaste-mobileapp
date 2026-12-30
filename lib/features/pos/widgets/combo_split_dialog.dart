// lib/features/pos/widgets/combo_split_dialog.dart
//
// Phase 6.2 — Dialog hỏi gộp/tách combo khi tạo đơn POS.
//
// Mỗi món combo trong giỏ (CartItem có product.isCombo=true) sẽ hiển thị 1 card
// với 2 chip: "Gộp" (default) và "Tách". Trả về Map<int, String> dạng:
//   { cartItemIndex: "MERGED" | "SPLIT" }
// để caller set vào request.

import 'package:flutter/material.dart';

/// Lựa chọn gộp/tách cho 1 combo item trong giỏ.
enum ComboSplitMode { merged, split }

extension ComboSplitModeApi on ComboSplitMode {
  String get api => this == ComboSplitMode.split ? 'SPLIT' : 'MERGED';
  String get label => this == ComboSplitMode.split ? 'Tách' : 'Gộp';
  String get description => this == ComboSplitMode.split
      ? 'Mỗi nguyên liệu 1 dòng hóa đơn (giá, VAT riêng theo template)'
      : '1 dòng hóa đơn, tên combo kèm "(NL1 x1, NL2 x2, ...)"';
}

/// Thông tin tối thiểu để render 1 combo item trong dialog.
class ComboSplitEntry {
  /// Index duy nhất để trả kết quả (có thể là cart index, hoặc id tạm).
  final int key;
  final String productName;
  final int quantity;
  final String? categoryName;
  final List<String> selectedIngredientPreviews;

  const ComboSplitEntry({
    required this.key,
    required this.productName,
    required this.quantity,
    required this.selectedIngredientPreviews,
    this.categoryName,
  });
}

/// Hiển thị dialog cho user chọn MERGED/SPLIT cho mỗi combo.
/// Trả về `null` nếu user Cancel, hoặc Map<key, "MERGED"|"SPLIT"> nếu Xác nhận.
/// Nếu `combos.isEmpty`, trả về `{}` ngay (không hiển thị dialog).
Future<Map<int, String>?> showComboSplitDialog(
    BuildContext context,
    List<ComboSplitEntry> combos, {
      ComboSplitMode defaultMode = ComboSplitMode.merged,
    }) async {
  if (combos.isEmpty) return <int, String>{};
  return showDialog<Map<int, String>>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _ComboSplitDialog(combos: combos, defaultMode: defaultMode),
  );
}

class _ComboSplitDialog extends StatefulWidget {
  final List<ComboSplitEntry> combos;
  final ComboSplitMode defaultMode;
  const _ComboSplitDialog({required this.combos, required this.defaultMode});

  @override
  State<_ComboSplitDialog> createState() => _ComboSplitDialogState();
}

class _ComboSplitDialogState extends State<_ComboSplitDialog> {
  late final Map<int, ComboSplitMode> _choices;

  @override
  void initState() {
    super.initState();
    _choices = {for (final c in widget.combos) c.key: widget.defaultMode};
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final txt = isDark ? const Color(0xFFE2E8F0) : const Color(0xFF0F172A);
    final txtSec = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final border = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return Dialog(
      backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 480, maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 16, 8),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: cs.primary.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(Icons.call_split_rounded, color: cs.primary, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Gộp hay tách combo?',
                        style: TextStyle(color: txt, fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text('Chọn cách hiển thị trên hóa đơn',
                        style: TextStyle(color: txtSec, fontSize: 12)),
                  ]),
                ),
              ]),
            ),
            Divider(height: 1, color: border),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                itemCount: widget.combos.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final c = widget.combos[i];
                  final chosen = _choices[c.key] ?? widget.defaultMode;
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border.all(color: border),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Expanded(
                          child: Text(c.productName,
                              style: TextStyle(color: txt, fontSize: 14, fontWeight: FontWeight.w700)),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: cs.primary.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text('x${c.quantity}',
                              style: TextStyle(color: cs.primary, fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ]),
                      if (c.selectedIngredientPreviews.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(c.selectedIngredientPreviews.join(', '),
                            style: TextStyle(color: txtSec, fontSize: 12, height: 1.3)),
                      ],
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(child: _modeChip(
                          mode: ComboSplitMode.merged,
                          selected: chosen == ComboSplitMode.merged,
                          onTap: () => setState(() => _choices[c.key] = ComboSplitMode.merged),
                          color: cs.primary,
                          border: border, txt: txt, txtSec: txtSec,
                        )),
                        const SizedBox(width: 8),
                        Expanded(child: _modeChip(
                          mode: ComboSplitMode.split,
                          selected: chosen == ComboSplitMode.split,
                          onTap: () => setState(() => _choices[c.key] = ComboSplitMode.split),
                          color: const Color(0xFFF59E0B),
                          border: border, txt: txt, txtSec: txtSec,
                        )),
                      ]),
                    ]),
                  );
                },
              ),
            ),
            Divider(height: 1, color: border),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(context, null),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: txtSec,
                    side: BorderSide(color: border),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Hủy'),
                )),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context, <int, String>{
                      for (final e in _choices.entries) e.key: e.value.api,
                    });
                  },
                  icon: const Icon(Icons.check_rounded, size: 18),
                  label: const Text('Xác nhận'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                )),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeChip({
    required ComboSplitMode mode,
    required bool selected,
    required VoidCallback onTap,
    required Color color,
    required Color border,
    required Color txt,
    required Color txtSec,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.1) : Colors.transparent,
          border: Border.all(color: selected ? color : border, width: selected ? 1.5 : 1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(
              mode == ComboSplitMode.merged
                  ? Icons.view_stream_rounded
                  : Icons.view_list_rounded,
              size: 16,
              color: selected ? color : txtSec,
            ),
            const SizedBox(width: 6),
            Text(mode.label,
                style: TextStyle(
                    color: selected ? color : txt,
                    fontSize: 13,
                    fontWeight: FontWeight.w700)),
            const Spacer(),
            if (selected) Icon(Icons.check_circle_rounded, color: color, size: 16),
          ]),
          const SizedBox(height: 4),
          Text(mode.description,
              maxLines: 2,
              style: TextStyle(color: txtSec, fontSize: 11, height: 1.25)),
        ]),
      ),
    );
  }
}
