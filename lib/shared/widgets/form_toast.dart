// lib/shared/widgets/form_toast.dart
import 'package:flutter/material.dart';

const String kRequiredFieldsMessage =
    'Vui lòng nhập đầy đủ các trường bắt buộc (có dấu *)';

String? firstFormError(GlobalKey<FormState> formKey) {
  final ctx = formKey.currentContext;
  if (ctx == null) return null;
  String? found;
  void visit(Element el) {
    if (found != null) return;
    if (el is StatefulElement) {
      final st = el.state;
      if (st is FormFieldState && st.hasError) {
        found = st.errorText;
        return;
      }
    }
    el.visitChildren(visit);
  }
  ctx.visitChildElements(visit);
  return found;
}
