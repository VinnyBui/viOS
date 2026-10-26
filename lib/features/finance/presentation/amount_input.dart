import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Groups thousands with commas as an amount is typed (`1250` reads
/// `1,250`), keeping the cursor next to the same digit.
class GroupThousands extends TextInputFormatter {
  const GroupThousands();

  static String group(String text) {
    final raw = text.replaceAll(',', '');
    final dot = raw.indexOf('.');
    final whole = dot < 0 ? raw : raw.substring(0, dot);
    final grouped = whole.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => ',',
    );
    return dot < 0 ? grouped : '$grouped${raw.substring(dot)}';
  }

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = group(newValue.text);
    // Characters before the cursor, not counting commas, stay before it.
    final cursor = newValue.selection.baseOffset.clamp(0, newValue.text.length);
    var keep = newValue.text.substring(0, cursor).replaceAll(',', '').length;
    var offset = 0;
    while (offset < text.length && keep > 0) {
      if (text[offset] != ',') keep--;
      offset++;
    }
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: offset),
    );
  }
}

/// Puts the cursor after the last character when a field is entered, so
/// typing carries on where the value left off. Taps once inside move it
/// as usual.
class EndCursor {
  EndCursor(this.controller, {VoidCallback? onFocusChange}) {
    focus.addListener(() {
      onFocusChange?.call();
      if (!focus.hasFocus) return;
      _entering = true;
      _toEnd();
      // The tap that focused the field places its cursor after this; onTap
      // moves it back. Later taps are left alone.
      Future.delayed(_tapWindow, () => _entering = false);
    });
  }

  /// Long enough for the focusing tap to finish; not an animation.
  static const _tapWindow = Duration(milliseconds: 300);

  final TextEditingController controller;
  final focus = FocusNode();
  bool _entering = false;

  void onTap() {
    if (!_entering) return;
    _entering = false;
    _toEnd();
  }

  void _toEnd() => controller.selection = TextSelection.collapsed(
    offset: controller.text.length,
  );

  void dispose() => focus.dispose();
}
