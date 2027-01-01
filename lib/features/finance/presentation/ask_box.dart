import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/press_in.dart';
import '../domain/ask.dart';

const sampleQuestions = [
  'How much did I spend this month compared with last?',
  'What did I spend most on in the last 3 months?',
];

class AskField extends StatefulWidget {
  const AskField({
    super.key,
    required this.controller,
    required this.focus,
    required this.hint,
    required this.onSend,
    this.failed = false,
    this.fill,
    this.scrollPadding = const EdgeInsets.all(20),
  });

  final TextEditingController controller;
  final FocusNode focus;
  final String hint;

  final ValueChanged<String>? onSend;
  final bool failed;

  /// For a field on a card, where the usual fill would vanish.
  final Color? fill;

  /// How much around the cursor a scroll view keeps in sight.
  final EdgeInsets scrollPadding;

  @override
  State<AskField> createState() => _AskFieldState();
}

class _AskFieldState extends State<AskField> {
  Offset? _downOutside;

  void _send() {
    final question = widget.controller.text.trim();
    if (question.isNotEmpty) widget.onSend?.call(question);
  }

  @override
  Widget build(BuildContext context) {
    final AskField(
      :controller,
      :focus,
      :hint,
      :onSend,
      :failed,
      :fill,
      :scrollPadding,
    ) = widget;
    final fields = Theme.of(context).inputDecorationTheme;
    return TextField(
      controller: controller,
      focusNode: focus,
      scrollPadding: scrollPadding,
      minLines: 1,
      maxLines: 4,
      keyboardType: TextInputType.text,
      textInputAction: TextInputAction.send,
      textCapitalization: TextCapitalization.sentences,
      inputFormatters: [LengthLimitingTextInputFormatter(maxQuestion)],
      // Not onSubmitted: that closes the keyboard even with nothing to send.
      onEditingComplete: _send,
      // Flutter keeps focus on a touch outside by default. A scroll starts
      // with the same touch, so only one that stays put lets the field go.
      onTapOutside: (event) => _downOutside = event.position,
      onTapUpOutside: (event) {
        final down = _downOutside;
        if (down != null && (event.position - down).distance < kTouchSlop) {
          focus.unfocus();
        }
      },
      decoration: InputDecoration(
        hintText: hint,
        fillColor: fill,
        hintMaxLines: 2,
        enabledBorder: failed ? fields.errorBorder : null,
        focusedBorder: failed ? fields.focusedErrorBorder : null,
        suffixIcon: ValueListenableBuilder(
          valueListenable: controller,
          builder: (context, value, _) {
            final ready = onSend != null && value.text.trim().isNotEmpty;
            return Padding(
              padding: const EdgeInsets.only(right: 6),
              child: IconButton(
                tooltip: 'Send',
                onPressed: ready ? _send : null,
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.ink,
                  foregroundColor: NightColors.ground,
                  disabledBackgroundColor: NightColors.rule,
                  disabledForegroundColor: AppColors.inkMuted,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.arrow_upward_rounded, size: 20),
              ),
            );
          },
        ),
      ),
    );
  }
}

class AskDock extends StatelessWidget {
  const AskDock({
    super.key,
    required this.controller,
    required this.focus,
    required this.questions,
    required this.onSend,
    this.onBackToChat,
  });

  final TextEditingController controller;
  final FocusNode focus;
  final List<String> questions;
  final ValueChanged<String>? onSend;

  final VoidCallback? onBackToChat;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final chipWidth = MediaQuery.textScalerOf(context)
        .scale(248)
        .clamp(0.0, MediaQuery.sizeOf(context).width - 64);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (onBackToChat case final back?)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: back,
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: const Text('Back to your chat'),
              ),
            ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, q) in questions.indexed) ...[
                    if (i > 0) const SizedBox(width: 8),
                    SizedBox(
                      width: chipWidth,
                      child: _Sample(
                        question: q,
                        onTap: onSend == null ? null : () => onSend!(q),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          AskField(
            controller: controller,
            focus: focus,
            hint: 'Ask about your money',
            onSend: onSend,
            fill: NightColors.rule,
            // Enough under the cursor for the rest of the field at any size.
            scrollPadding: EdgeInsets.fromLTRB(
              20,
              20,
              20,
              MediaQuery.textScalerOf(context).scale(32) + 24,
            ),
          ),
          Semantics(
            button: true,
            child: InkWell(
              onTap: () => showHowAskWorks(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text.rich(
                  TextSpan(
                    text:
                        'Questions and matching entries go to '
                        "Anthropic's Claude to answer. ",
                    children: [
                      TextSpan(
                        text: 'How it works',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w500,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ],
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Sample extends StatelessWidget {
  const _Sample({required this.question, required this.onTap});

  final String question;

  /// Null while a question is out, which dims it.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    final style = Theme.of(context).textTheme.labelLarge;
    final card = Container(
      constraints: const BoxConstraints(minHeight: 48),
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Text(
        question,
        style: tap == null ? style?.copyWith(color: AppColors.inkMuted) : style,
      ),
    );
    return Semantics(
      button: true,
      enabled: tap != null,
      child: Material(
        color: NightColors.rule,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: tap == null ? card : PressIn(onTap: tap, child: card),
      ),
    );
  }
}

Future<void> showHowAskWorks(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: NightColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
    ),
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final text = Theme.of(context).textTheme;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('How it works', style: text.headlineSmall),
              ),
              for (final (title, body) in const [
                (
                  'Sent to Anthropic',
                  'Your question, the last five answers and their questions, '
                      "today's date, category names, and the entries, places, "
                      'notes, items and totals that match.',
                ),
                (
                  'Not sent',
                  "Your name, email, receipt photos, other people's names "
                      'from a split, or your whole history. A name typed into '
                      'a note can be sent.',
                ),
                (
                  'Kept',
                  'Deleted within 30 days, unless law or usage-policy '
                      'enforcement needs longer. Not used for training without '
                      'permission.',
                ),
              ]) ...[
                const SizedBox(height: 16),
                Text(title, style: text.titleSmall),
                const SizedBox(height: 4),
                Text(
                  body,
                  style: text.bodyMedium?.copyWith(color: AppColors.inkSoft),
                ),
              ],
              const SizedBox(height: 16),
              Text(
                'Answers can be wrong. Check the entries.',
                style: text.bodyLarge?.copyWith(color: NightColors.note),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
      );
    },
  );
}
