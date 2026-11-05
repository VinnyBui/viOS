import 'dart:async';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:vi_os/core/theme/motion.dart';

/// Runs every test with the OS "remove animations" setting on.
///
/// Keeps tests fast and deterministic: movement is dropped and fades still
/// run. Tests that need motion turn it back on themselves.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // The drifting light never ends, so pumpAndSettle never would either.
  Motion.ambient = false;
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized()
            .platformDispatcher
            .accessibilityFeaturesTestValue =
        const _ReducedMotion();
  });
  await testMain();
}

class _ReducedMotion implements AccessibilityFeatures {
  const _ReducedMotion();

  @override
  bool get disableAnimations => true;

  @override
  bool get accessibleNavigation => false;
  @override
  bool get boldText => false;
  @override
  bool get highContrast => false;
  @override
  bool get invertColors => false;
  @override
  bool get onOffSwitchLabels => false;
  @override
  bool get reduceMotion => true;
  @override
  bool get supportsAnnounce => true;
  @override
  bool get autoPlayAnimatedImages => false;
  @override
  bool get autoPlayVideos => false;
  @override
  bool get deterministicCursor => false;
}
