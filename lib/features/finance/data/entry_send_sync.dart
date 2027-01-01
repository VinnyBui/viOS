import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../fitness/data/fitness_providers.dart' show fitnessUserIdProvider;
import '../../onboarding/data/onboarding_providers.dart';
import 'finance_providers.dart';
import 'queued_finance_repository.dart';
import 'waiting_entries.dart';

/// While entries wait to be sent, or the month on screen came from the phone,
/// tries again on sign-in, when the app comes back to the front and every
/// [every] while it stays there.
class EntrySendSync extends ConsumerStatefulWidget {
  const EntrySendSync({super.key, required this.child});

  static const every = Duration(seconds: 30);

  final Widget child;

  @override
  ConsumerState<EntrySendSync> createState() => _EntrySendSyncState();
}

class _EntrySendSyncState extends ConsumerState<EntrySendSync> {
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;
  var _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        _retry();
      },
      onHide: () {
        _foreground = false;
        _stop();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _retry());
  }

  @override
  void dispose() {
    _stop();
    _lifecycle.dispose();
    super.dispose();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  bool get _off =>
      !mounted ||
      ref.read(financePhoneStoreProvider) == null ||
      ref.read(tourActiveProvider);

  bool get _needed =>
      ref.read(waitingEntriesProvider.notifier).hasUnsent ||
      ref.read(monthFromPhoneProvider);

  /// Starts or stops the timer to match what's waiting.
  void _schedule() {
    if (_off || !_foreground || !_needed) return _stop();
    _timer ??= Timer.periodic(EntrySendSync.every, (_) => _retry());
  }

  void _retry() {
    _schedule();
    if (_off || !_needed) return;
    if (ref.read(monthFromPhoneProvider)) {
      ref.read(monthFromPhoneProvider.notifier).clear();
      ref.invalidate(financeMonthProvider);
    }
    final queue = ref.read(waitingEntriesProvider.notifier);
    if (queue.hasUnsent) unawaited(queue.send());
  }

  @override
  Widget build(BuildContext context) {
    // With no phone store nothing is kept, and nothing here touches Supabase.
    if (ref.watch(financePhoneStoreProvider) != null) {
      ref.listen(waitingEntriesProvider, (_, _) => _schedule());
      ref.listen(monthFromPhoneProvider, (_, _) => _schedule());
      ref.listen(fitnessUserIdProvider, (_, _) => scheduleMicrotask(_retry));
      ref.listen(tourActiveProvider, (was, now) {
        if (now) return _stop();
        if (was == true) scheduleMicrotask(_retry);
      });
    }
    return widget.child;
  }
}
