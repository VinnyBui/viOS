import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/module_sidebar.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../../auth/domain/auth_repository.dart';
import '../../finance/data/finance_providers.dart';
import '../../finance/data/sample_finance_repository.dart';
import '../../finance/presentation/budget_screen.dart';
import '../../finance/presentation/finance_home_screen.dart';
import '../../finance/presentation/finance_shell.dart' show FinanceNavBar;
import '../data/onboarding_providers.dart';

export '../data/onboarding_providers.dart'
    show TourTargets, TourTargetsScope, tourActiveProvider;

/// One stop of the tour: which screen is behind it, what it points at and
/// what it says.
class _Stop {
  const _Stop({
    required this.caption,
    required this.targets,
    this.tab = 0,
    this.sidebar = false,
    this.scrollTo = false,
  });

  final String caption;

  /// 0 is Home, 1 is Budget.
  final int tab;
  final bool sidebar, scrollTo;
  final List<GlobalKey> Function(TourTargets) targets;
}

final _stops = [
  _Stop(
    caption:
        "The top shows the category to watch and what's left overall. The "
        'line under it follows what you spend each day.',
    targets: (t) => [t.leftToSpend, t.spendLine],
  ),
  _Stop(
    caption: 'Log a purchase in seconds. Tap + and type the amount.',
    targets: (t) => [t.add],
  ),
  _Stop(
    caption: 'Double-tap an entry to open it. Swipe it left to delete it.',
    targets: (t) => [t.recent],
    scrollTo: true,
  ),
  _Stop(
    caption: 'Budget is where you plan the month. Your split already fills it.',
    tab: 1,
    targets: (t) => [t.budgetTab],
  ),
  _Stop(
    caption: 'Swipe in from the left to switch to Fitness and more.',
    sidebar: true,
    targets: (t) => [t.modules],
  ),
  _Stop(
    caption: 'Settings has your nickname and which module opens first.',
    sidebar: true,
    targets: (t) => [t.gear],
  ),
];

/// The first-run tour: the real Home, Budget and sidebar over a believable
/// month of sample data, a spotlight and one caption at a time. The screens
/// sit in their own provider scope, so nothing here can reach the user's
/// data, and taps on them are absorbed: only Back, Next and End tour work.
class TourScreen extends ConsumerStatefulWidget {
  const TourScreen({super.key});

  @override
  ConsumerState<TourScreen> createState() => _TourScreenState();
}

class _TourScreenState extends ConsumerState<TourScreen>
    with SingleTickerProviderStateMixin {
  final _targets = TourTargets();
  final _overlay = GlobalKey(debugLabel: 'tour overlay');
  late final SampleFinanceRepository _sample;
  late final List<Override> _overrides;
  late final TourActive _active;
  late final Ticker _ticker;
  int _step = 0;
  Rect? _spot;
  bool _scrolled = false, _ending = false;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(onboardingDraftProvider);
    _sample = SampleFinanceRepository(
      incomeCents: draft.incomeCents > 0 ? draft.incomeCents : null,
      groupCents: draft.saved,
      now: ref.read(todayProvider),
    );
    // Everything that reads the user's repository is rebuilt on the sample
    // one: providers outside this scope would still reach the real data.
    _overrides = [
      financeRepositoryProvider.overrideWithValue(_sample),
      financeMonthProvider.overrideWith(
        (ref, month) => _sample.loadMonth(month),
      ),
      budgetPlanProvider.overrideWith((ref, month) => _sample.loadPlan(month)),
      firstDataMonthProvider.overrideWith((ref) => _sample.firstDataMonth()),
      viewedMonthProvider.overrideWith(ViewedMonth.new),
      homeFilterProvider.overrideWith(HomeFilterChoice.new),
    ];
    _active = ref.read(tourActiveProvider.notifier);
    // The wallet sync, above the router, pauses while this is set.
    WidgetsBinding.instance.addPostFrameCallback((_) => _active.set(true));
    _ticker = createTicker(_onTick);
    _retarget();
  }

  @override
  void dispose() {
    _ticker.dispose();
    scheduleMicrotask(() {
      try {
        _active.set(false);
      } on Object {
        // The app's scope went with it.
      }
    });
    super.dispose();
  }

  // The spotlight follows its target for as long as Home takes to settle
  // and a page to change, then stays.
  static final _track = Motion.settle + Motion.medium;

  void _retarget() {
    _scrolled = false;
    _ticker
      ..stop()
      ..start();
  }

  void _onTick(Duration elapsed) {
    if (!mounted) return;
    _measure();
    if (elapsed > _track) _ticker.stop();
  }

  void _measure() {
    final overlay = _overlay.currentContext?.findRenderObject();
    if (overlay is! RenderBox || !overlay.hasSize) return;
    final stop = _stops[_step];
    final keys = stop.targets(_targets);
    if (stop.scrollTo && !_scrolled) {
      final ctx = keys.first.currentContext;
      if (ctx != null) {
        _scrolled = true;
        Scrollable.ensureVisible(ctx, alignment: 0.3);
      }
    }
    Rect? spot;
    for (final key in keys) {
      final box = key.currentContext?.findRenderObject();
      if (box is! RenderBox || !box.attached || !box.hasSize) continue;
      final top = overlay.globalToLocal(box.localToGlobal(Offset.zero));
      final r = top & box.size;
      spot = spot == null ? r : spot.expandToInclude(r);
    }
    // A target pushed off screen (huge text, short window) gets no hole.
    if (spot != null && !(Offset.zero & overlay.size).overlaps(spot)) {
      spot = null;
    }
    if (spot != _spot) setState(() => _spot = spot);
  }

  void _go(int step) {
    setState(() {
      _step = step;
      _spot = null;
    });
    _retarget();
  }

  Future<void> _end() async {
    if (_ending) return;
    _ending = true;
    final router = GoRouter.of(context);
    ref.read(onboardingDraftProvider.notifier).reach(FirstRun.done);
    // Replaying from Settings leaves the flag as it was.
    if (ref.read(firstRunProvider) != FirstRun.done) {
      try {
        await ref.read(firstRunProvider.notifier).save(FirstRun.done);
      } on Object {
        // Retried on the next launch; this session carries on.
      }
    }
    router.go(Routes.finance);
  }

  void _next() => _step == _stops.length - 1 ? _end() : _go(_step + 1);

  // Back on the first stop does nothing: End tour is the way out, so a stray
  // back press can't skip the tour.
  void _back() {
    if (_step > 0) _go(_step - 1);
  }

  @override
  Widget build(BuildContext context) {
    final stop = _stops[_step];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ProviderScope(
        overrides: _overrides,
        child: TourTargetsScope(
          targets: _targets,
          child: Scaffold(
            body: SafeArea(
              bottom: false,
              child: Column(
                children: [
                  _Strip(onEnd: _end),
                  Expanded(
                    child: Stack(
                      key: _overlay,
                      children: [
                        Positioned.fill(
                          // Taps never reach the app behind, and screen
                          // readers hear the caption, not the sample app.
                          child: ExcludeSemantics(
                            child: IgnorePointer(
                              child: MediaQuery.removePadding(
                                context: context,
                                removeTop: true,
                                child: _Stage(stop: stop, targets: _targets),
                              ),
                            ),
                          ),
                        ),
                        Positioned.fill(
                          child: _Spotlight(
                            spot: _spot,
                            step: _step,
                            caption: stop.caption,
                            last: _step == _stops.length - 1,
                            onBack: _step == 0 ? null : _back,
                            onNext: _next,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The real screens behind the spotlight.
class _Stage extends StatelessWidget {
  const _Stage({required this.stop, required this.targets});

  final _Stop stop;
  final TourTargets targets;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          Positioned.fill(
            child: IndexedStack(
              index: stop.tab,
              children: const [FinanceHomeScreen(), BudgetScreen()],
            ),
          ),
          if (stop.sidebar) ...[
            Positioned.fill(
              child: ColoredBox(
                color: NightColors.ground.withValues(alpha: 0.6),
              ),
            ),
            Positioned.fill(
              child: ModuleSidebarPreview(
                module: AppModule.finance,
                modulesKey: targets.modules,
                gearKey: targets.gear,
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: FinanceNavBar(
        selectedIndex: stop.tab,
        onSelected: (_) {},
        budgetKey: targets.budgetTab,
      ),
    );
  }
}

/// "Sample data · End tour", always on top.
class _Strip extends StatelessWidget {
  const _Strip({required this.onEnd});

  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 48,
      padding: const EdgeInsets.only(left: 24, right: 12),
      decoration: const BoxDecoration(
        color: NightColors.ground,
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Sample data',
              style: theme.textTheme.labelLarge?.copyWith(
                color: AppColors.inkSoft,
              ),
            ),
          ),
          TextButton(onPressed: onEnd, child: const Text('End tour')),
        ],
      ),
    );
  }
}

/// The dimmed scrim with a rounded hole around [spot], and the caption.
/// It takes every tap that isn't on Back or Next.
class _Spotlight extends StatelessWidget {
  const _Spotlight({
    required this.spot,
    required this.step,
    required this.caption,
    required this.last,
    required this.onBack,
    required this.onNext,
  });

  final Rect? spot;
  final int step;
  final String caption;
  final bool last;
  final VoidCallback? onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // The caption goes opposite the target, so it never covers it.
        final onTop =
            spot != null && spot!.center.dy > constraints.maxHeight / 2;
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {},
                onVerticalDragStart: (_) {},
                onHorizontalDragStart: (_) {},
                child: ExcludeSemantics(
                  child: spot == null
                      ? const CustomPaint(
                          painter: _ScrimPainter(null),
                          size: Size.infinite,
                        )
                      : TweenAnimationBuilder<Rect?>(
                          tween: RectTween(end: spot),
                          // Under reduced motion the hole jumps; the
                          // caption still fades.
                          duration: reduced ? Duration.zero : Motion.medium,
                          curve: Motion.easeOut,
                          builder: (context, rect, _) => CustomPaint(
                            painter: _ScrimPainter(rect),
                            size: Size.infinite,
                          ),
                        ),
                ),
              ),
            ),
            Positioned.fill(
              left: 24,
              right: 24,
              top: 16,
              bottom: 16,
              child: Align(
                alignment: onTop ? Alignment.topCenter : Alignment.bottomCenter,
                child: AnimatedSwitcher(
                  duration: Motion.fast,
                  switchInCurve: Motion.easeOut,
                  child: _Caption(
                    key: ValueKey(step),
                    step: step,
                    caption: caption,
                    last: last,
                    onBack: onBack,
                    onNext: onNext,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ScrimPainter extends CustomPainter {
  const _ScrimPainter(this.spot);

  final Rect? spot;

  @override
  void paint(Canvas canvas, Size size) {
    final all = Path()..addRect(Offset.zero & size);
    final scrim = Paint()..color = NightColors.ground.withValues(alpha: 0.6);
    final hole = spot?.inflate(8);
    if (hole == null) {
      canvas.drawPath(all, scrim);
      return;
    }
    final shape = RRect.fromRectAndRadius(hole, const Radius.circular(14));
    canvas.drawPath(
      Path.combine(PathOperation.difference, all, Path()..addRRect(shape)),
      scrim,
    );
    canvas.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = AppColors.ink.withValues(alpha: 0.8),
    );
  }

  @override
  bool shouldRepaint(_ScrimPainter old) => old.spot != spot;
}

class _Caption extends StatelessWidget {
  const _Caption({
    super.key,
    required this.step,
    required this.caption,
    required this.last,
    required this.onBack,
    required this.onNext,
  });

  final int step;
  final String caption;
  final bool last;
  final VoidCallback? onBack;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Material(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              // Only the words scroll, when there's too little room; the
              // buttons stay put.
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        '${step + 1} of ${_stops.length}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.inkSoft,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(caption, style: theme.textTheme.bodyLarge),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  if (onBack != null)
                    TextButton(onPressed: onBack, child: const Text('Back')),
                  FilledButton(
                    onPressed: onNext,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 48),
                    ),
                    child: Text(last ? 'Done' : 'Next'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
