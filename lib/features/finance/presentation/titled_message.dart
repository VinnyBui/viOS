import 'package:flutter/material.dart';

/// A snackbar's words about one entry. A long [title] is cut with an ellipsis
/// until the whole fits in a few lines, so a snackbar can't outgrow its space
/// at large text. The words around it, amount included, stay whole, and screen
/// readers hear all of it.
class TitledMessage extends StatelessWidget {
  const TitledMessage(this.message, {super.key, required this.title});

  final String message;

  /// The part of [message] that may be cut.
  final String title;

  static const _lines = 3;

  /// Enough of the title to tell which entry, even if it takes another line.
  static const _keep = 8;

  @override
  Widget build(BuildContext context) {
    final at = title.isEmpty ? -1 : message.lastIndexOf(title);
    // Such as the offline message, which names nothing.
    if (at < 0) return Text(message);
    final before = message.substring(0, at);
    final after = message.substring(at + title.length);
    final letters = title.characters;

    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: _lines,
        );
        String cut(int length) => length >= letters.length
            ? message
            : '$before${letters.take(length).toString().trimRight()}…$after';
        bool fits(int length) {
          painter
            ..text = TextSpan(
              text: cut(length),
              style: DefaultTextStyle.of(context).style,
            )
            ..layout(maxWidth: constraints.maxWidth);
          return !painter.didExceedMaxLines;
        }

        var low = letters.length;
        if (low > _keep && !fits(low)) {
          low = _keep;
          var high = letters.length - 1;
          while (low < high) {
            final middle = (low + high + 1) ~/ 2;
            fits(middle) ? low = middle : high = middle - 1;
          }
        }
        painter.dispose();
        return Text(cut(low), semanticsLabel: message);
      },
    );
  }
}
