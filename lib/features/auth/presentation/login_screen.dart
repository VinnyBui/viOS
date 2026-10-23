import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/motion.dart';
import '../data/supabase_auth_repository.dart';
import '../domain/auth_repository.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with TickerProviderStateMixin {
  static const _entranceItems = 5;

  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _emailScroll = ScrollController();

  late final _entrance = AnimationController(
    vsync: this,
    duration: Motion.enter + Motion.stagger * (_entranceItems - 1),
  );
  late final _shake = AnimationController(
    vsync: this,
    duration: Motion.shake,
  );

  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _entrance.forward();
    _emailFocus.addListener(_resetEmailScroll);
  }

  /// A long address scrolls to its end while typing; once the field is left,
  /// show the start again, where typos are easiest to spot.
  void _resetEmailScroll() {
    if (!_emailFocus.hasFocus && _emailScroll.hasClients) {
      _emailScroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    _shake.dispose();
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _emailScroll.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;

    setState(() => _loading = true);
    try {
      await ref
          .read(authRepositoryProvider)
          .signIn(email: _email.text.trim(), password: _password.text);
      // Lets the password manager offer to save these credentials.
      TextInput.finishAutofillContext();
      // The router redirect takes over once the session lands.
    } on AuthFailure catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('Something went wrong. Try again.');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = message;
    });
    HapticFeedback.mediumImpact();
    if (!Motion.reduced(context)) _shake.forward(from: 0);
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: IntrinsicHeight(
                child: Form(
                  key: _formKey,
                  // Field errors clear as soon as the input is fixed.
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(flex: 1),
                      _Entrance(
                        controller: _entrance,
                        index: 0,
                        count: _entranceItems,
                        child: Text(
                          'viOS',
                          style: theme.textTheme.displayMedium,
                        ),
                      ),
                      const SizedBox(height: 12),
                      _Entrance(
                        controller: _entrance,
                        index: 1,
                        count: _entranceItems,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Sign in to continue.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 20),
                            // The ledger's head rule.
                            Divider(color: scheme.outlineVariant, height: 1),
                          ],
                        ),
                      ),
                      const Spacer(flex: 3),
                      _Shake(
                        controller: _shake,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _Entrance(
                                controller: _entrance,
                                index: 2,
                                count: _entranceItems,
                                child: TextFormField(
                                  controller: _email,
                                  focusNode: _emailFocus,
                                  scrollController: _emailScroll,
                                  enabled: !_loading,
                                  keyboardType: TextInputType.emailAddress,
                                  textInputAction: TextInputAction.next,
                                  autofillHints: const [AutofillHints.email],
                                  autocorrect: false,
                                  decoration: const InputDecoration(
                                    labelText: 'Email',
                                  ),
                                  onChanged: (_) => _clearError(),
                                  validator: _validateEmail,
                                ),
                              ),
                              const SizedBox(height: 12),
                              _Entrance(
                                controller: _entrance,
                                index: 3,
                                count: _entranceItems,
                                child: TextFormField(
                                  controller: _password,
                                  enabled: !_loading,
                                  obscureText: _obscure,
                                  textInputAction: TextInputAction.done,
                                  autofillHints: const [AutofillHints.password],
                                  decoration: InputDecoration(
                                    labelText: 'Password',
                                    suffixIcon: IconButton(
                                      tooltip: _obscure
                                          ? 'Show password'
                                          : 'Hide password',
                                      onPressed: () =>
                                          setState(() => _obscure = !_obscure),
                                      icon: Icon(
                                        _obscure
                                            ? Icons.visibility_outlined
                                            : Icons.visibility_off_outlined,
                                      ),
                                    ),
                                  ),
                                  onChanged: (_) => _clearError(),
                                  onFieldSubmitted: (_) => _submit(),
                                  validator: (v) => (v == null || v.isEmpty)
                                      ? 'Enter your password'
                                      : null,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _ErrorMessage(message: _error),
                      const SizedBox(height: 20),
                      _Entrance(
                        controller: _entrance,
                        index: 4,
                        count: _entranceItems,
                        child: _PressScale(
                          child: FilledButton(
                            onPressed: _submit,
                            child: _ButtonLabel(loading: _loading),
                          ),
                        ),
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String? _validateEmail(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Enter your email';
    if (!v.contains('@') || !v.contains('.')) {
      return 'That doesn\'t look like an email';
    }
    return null;
  }
}

/// One step of the staggered page-load: fade plus an 8px rise.
/// Never blocks input; reduced motion keeps only the fade.
class _Entrance extends StatelessWidget {
  const _Entrance({
    required this.controller,
    required this.index,
    required this.count,
    required this.child,
  });

  final AnimationController controller;
  final int index;
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final total = controller.duration!.inMilliseconds;
    final start = Motion.stagger.inMilliseconds * index / total;
    final end = start + Motion.enter.inMilliseconds / total;
    final curve = Interval(start, math.min(end, 1), curve: Motion.easeOut);
    final reduced = Motion.reduced(context);

    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final t = curve.transform(controller.value);
        return Opacity(
          opacity: t,
          child: reduced
              ? child
              : Transform.translate(
                  offset: Offset(0, 8 * (1 - t)),
                  child: child,
                ),
        );
      },
    );
  }
}

/// Short decaying horizontal shake after a failed sign-in.
class _Shake extends StatelessWidget {
  const _Shake({required this.controller, required this.child});

  final AnimationController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      child: child,
      builder: (context, child) {
        final t = controller.value;
        final dx = math.sin(t * math.pi * 4) * 6 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
    );
  }
}

/// Scales to 0.97 while pressed so the button feels like it heard you.
class _PressScale extends StatefulWidget {
  const _PressScale({required this.child});

  final Widget child;

  @override
  State<_PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<_PressScale> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final scale = _down && !Motion.reduced(context) ? 0.97 : 1.0;
    return Listener(
      onPointerDown: (_) => _set(true),
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: scale,
        duration: Motion.press,
        curve: Motion.easeOut,
        child: widget.child,
      ),
    );
  }
}

/// "Sign in" ↔ spinner, crossfaded with a slight blur so it reads as one morph.
class _ButtonLabel extends StatelessWidget {
  const _ButtonLabel({required this.loading});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onPrimary;
    return AnimatedSwitcher(
      duration: Motion.fast,
      switchInCurve: Motion.easeOut,
      switchOutCurve: Motion.easeOut,
      transitionBuilder: (child, animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (context, child) {
          final sigma = 2 * (1 - animation.value);
          return Opacity(
            opacity: animation.value,
            child: sigma < 0.01
                ? child
                : ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
                    child: child,
                  ),
          );
        },
      ),
      child: loading
          ? SizedBox.square(
              key: const ValueKey('loading'),
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5, color: color),
            )
          : const Text('Sign in', key: ValueKey('label')),
    );
  }
}

/// Inline sign-in error. Grows its slot and fades/scales in from 0.97.
class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    final msg = message;

    return AnimatedSize(
      duration: Motion.fast,
      curve: Motion.easeOut,
      alignment: Alignment.topCenter,
      child: AnimatedSwitcher(
        duration: Motion.fast,
        reverseDuration: Motion.exit,
        switchInCurve: Motion.easeOut,
        switchOutCurve: Motion.easeOut,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: reduced
              ? child
              : ScaleTransition(
                  scale: Tween(begin: 0.97, end: 1.0).animate(animation),
                  alignment: Alignment.topLeft,
                  child: child,
                ),
        ),
        child: msg == null
            ? const SizedBox(key: ValueKey('none'), width: double.infinity)
            : Padding(
                key: ValueKey(msg),
                padding: const EdgeInsets.only(top: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline,
                      size: 20,
                      color: theme.colorScheme.error,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        msg,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
