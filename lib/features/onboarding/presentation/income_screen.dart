import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../finance/domain/money.dart';
import '../../finance/presentation/amount_input.dart';
import '../data/onboarding_providers.dart';
import 'onboarding_widgets.dart';

/// First run, step 1: what a typical month's take-home pay is.
class IncomeScreen extends ConsumerStatefulWidget {
  const IncomeScreen({super.key});

  @override
  ConsumerState<IncomeScreen> createState() => _IncomeScreenState();
}

class _IncomeScreenState extends ConsumerState<IncomeScreen> {
  late final _text = TextEditingController(
    text: switch (ref.read(onboardingDraftProvider).incomeCents) {
      0 => '',
      final c => GroupThousands.group(moneyInput(c)),
    },
  );
  late final _cursor = EndCursor(_text);
  final _fieldKey = GlobalKey();
  bool _saving = false;
  String? _error;

  int? get _cents {
    final c = parseMoney(_text.text);
    return c == null || c <= 0 ? null : c;
  }

  @override
  void initState() {
    super.initState();
    _text.addListener(() {
      setState(() => _error = null);
      // Keep the field in view when the keyboard leaves little room.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _fieldKey.currentContext;
        if (mounted && ctx != null) Scrollable.ensureVisible(ctx);
      });
    });
  }

  @override
  void dispose() {
    _text.dispose();
    _cursor.dispose();
    super.dispose();
  }

  void _next() {
    final cents = _cents;
    if (cents == null) return;
    ref.read(onboardingDraftProvider.notifier)
      ..setIncome(cents)
      ..pick(ref.read(onboardingDraftProvider).split);
    context.push(Routes.welcomeSplit);
  }

  Future<void> _skip() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    ref.read(onboardingDraftProvider.notifier).setIncome(0);
    try {
      await finishBudgetStep(context, ref, const []);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = budgetSaveError(e);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final typed = _text.text.trim().isNotEmpty;
    return OnboardingPage(
      title: 'What comes in each month?',
      note: 'Your take-home pay in a typical month. You can change it later.',
      error: _error,
      primary: PrimaryAction(
        label: 'Next',
        saving: _saving,
        onPressed: _cents == null ? null : _next,
      ),
      secondary: TextButton(
        onPressed: _saving ? null : _skip,
        child: const Text('Skip for now'),
      ),
      children: [
        TextField(
          key: _fieldKey,
          controller: _text,
          focusNode: _cursor.focus,
          onTap: _cursor.onTap,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[\d.,]')),
            const GroupThousands(),
            _MaxAmount(9999999),
          ],
          style: theme.textTheme.displaySmall,
          decoration: InputDecoration(
            labelText: 'Monthly income',
            prefixText: '\$ ',
            hintText: '0',
            errorText: typed && _cents == null
                ? 'Enter an amount like 4,200, up to \$99,999.99.'
                : null,
          ),
        ),
      ],
    );
  }
}

/// Rejects an edit that would take the amount past [maxCents].
class _MaxAmount extends TextInputFormatter {
  const _MaxAmount(this.maxCents);

  final int maxCents;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final c = parseMoney(newValue.text);
    return c != null && c > maxCents ? oldValue : newValue;
  }
}
