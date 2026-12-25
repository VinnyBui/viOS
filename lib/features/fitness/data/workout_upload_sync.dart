import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'fitness_providers.dart';

/// While finished workouts wait to upload, tries again when the app comes
/// back to the front and every [every] while it stays there.
class WorkoutUploadSync extends ConsumerStatefulWidget {
  const WorkoutUploadSync({super.key, required this.child});

  static const every = Duration(seconds: 30);

  final Widget child;

  @override
  ConsumerState<WorkoutUploadSync> createState() => _WorkoutUploadSyncState();
}

class _WorkoutUploadSyncState extends ConsumerState<WorkoutUploadSync> {
  late final AppLifecycleListener _lifecycle;
  ProviderSubscription<String?>? _user;
  Timer? _timer;
  var _running = false;
  var _foreground = true;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _foreground = true;
        unawaited(_retry());
      },
      onHide: () {
        _foreground = false;
        _stop();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_retry()));
  }

  @override
  void dispose() {
    _stop();
    _user?.close();
    _lifecycle.dispose();
    super.dispose();
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _retry() async {
    if (!mounted || _running) return;
    _running = true;
    try {
      // Checked first so nothing touches Supabase with nothing waiting.
      if (!anyWorkoutWaiting(ref.read(fitnessStoreProvider))) {
        _stop();
        _user?.close();
        _user = null;
        return;
      }
      if (_watchUser() == null) {
        _stop();
        return;
      }
      // Before the await, so a try that hangs doesn't put off the next.
      _schedule();
      final waiting = await ref
          .read(fitnessLogProvider.notifier)
          .uploadWaiting();
      if (!waiting) _stop();
    } on Object {
      // No store or client (tests): the next queue change or resume retries.
      _stop();
    } finally {
      _running = false;
    }
  }

  /// Stops at once on sign-out, and tries again on sign-in.
  String? _watchUser() {
    _user ??= ref.listenManual(fitnessUserIdProvider, (_, _) {
      _stop();
      scheduleMicrotask(_retry);
    });
    return _user!.read();
  }

  /// The first try of a newly queued workout is the log's own, as it
  /// reloads; this only sets up the ones after it.
  void _queueChanged() {
    if (!anyWorkoutWaiting(ref.read(fitnessStoreProvider))) return _stop();
    _watchUser();
    _schedule();
  }

  void _schedule() {
    if (!mounted || !_foreground) return;
    _timer ??= Timer.periodic(WorkoutUploadSync.every, (_) => _retry());
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(fitnessQueueChangesProvider, (_, _) => _queueChanged());
    return widget.child;
  }
}
