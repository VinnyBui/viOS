import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_scale.dart';
import '../data/fitness_providers.dart';
import '../domain/catalog.dart';
import '../domain/fitness.dart';
import 'body_figure.dart';
import 'fitness_widgets.dart';

/// Starts a workout: type a new name, or pick a past one to repeat. Typing
/// filters the past ones.
class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({super.key});

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen>
    with SingleTickerProviderStateMixin {
  final _name = TextEditingController();

  /// One clock for every card's turning body. TickerMode pauses it when the
  /// route isn't visible.
  late final _turn = AnimationController(
    vsync: this,
    duration: Motion.bodyTurn,
  );

  void _syncClock(bool needed) {
    if (needed && Motion.ambient && !Motion.reduced(context)) {
      if (!_turn.isAnimating) _turn.repeat();
    } else {
      _turn.stop();
    }
  }

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    _turn.dispose();
    super.dispose();
  }

  void _startFresh(String name) {
    HapticFeedback.selectionClick();
    ref.read(workoutProvider.notifier).startFresh(name);
    context.go(Routes.workout);
  }

  void _repeat(Workout past, FitnessLog log) {
    HapticFeedback.selectionClick();
    ref.read(workoutProvider.notifier).repeat(past, log);
    context.go(Routes.workout);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final log = ref.watch(fitnessLogProvider).value ?? FitnessLog.empty;
    final catalog =
        ref.watch(exerciseCatalogProvider).value ?? ExerciseCatalog.empty;
    final now = ref.watch(fitnessClockProvider)();
    final typed = _name.text.trim();
    final key = typed.toLowerCase();
    final past = log.pastByName();
    final exact = typed.isEmpty ? null : log.lastNamed(typed);
    final shown = [
      for (final w in past)
        if (w != exact && w.name.toLowerCase().contains(key)) w,
    ];

    final cards = [for (final w in shown) (w, log.musclesOf(w, catalog))];
    final views = [
      for (final (_, m) in cards)
        BodyArt.workoutViews(main: m.main, helper: m.helper),
    ];
    _syncClock(views.any((v) => v.length > 1));
    final turning = _turn.isAnimating;

    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: () => context.go(Routes.fitness),
                  tooltip: 'Close',
                  icon: const Icon(Icons.close, color: AppColors.ink),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
              child: Text(
                'What are you training?',
                style: theme.textTheme.headlineLarge,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
              child: TextField(
                controller: _name,
                autofocus: past.isEmpty,
                maxLength: maxWorkoutName,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.go,
                onSubmitted: (v) {
                  if (v.trim().isEmpty) return;
                  if (exact != null) {
                    _repeat(exact, log);
                  } else {
                    _startFresh(v);
                  }
                },
                decoration: const InputDecoration(
                  labelText: 'Workout name',
                  hintText: 'Type a name, or pick one below',
                  counterText: '',
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(0, 12, 0, 24),
                children: [
                  if (exact != null) ...[
                    _Row(
                      lead: Icons.replay,
                      title: 'Repeat ${exact.name}',
                      subtitle: _summary(exact),
                      strong: true,
                      onTap: () => _repeat(exact, log),
                    ),
                    _Row(
                      title: 'Start “$typed” empty',
                      onTap: () => _startFresh(typed),
                    ),
                  ] else if (typed.isNotEmpty)
                    _Row(
                      lead: Icons.add,
                      title: 'Start “$typed”',
                      subtitle: 'New, empty workout',
                      strong: true,
                      onTap: () => _startFresh(typed),
                    ),
                  if (shown.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: SectionLabel(
                        typed.isEmpty ? 'Repeat a past workout' : 'Or repeat',
                      ),
                    ),
                    const SizedBox(height: 8),
                    _RepeatGrid(
                      cards: [
                        for (final (i, (w, m)) in cards.indexed)
                          (inner) => _RepeatCard(
                            inner: inner,
                            workout: w,
                            log: log,
                            muscles: m,
                            views: views[i],
                            clock: turning ? _turn : null,
                            index: i,
                            now: now,
                            onTap: () => _repeat(w, log),
                          ),
                      ],
                    ),
                  ] else if (past.isEmpty && typed.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
                      child: Text(
                        'Workouts you save show up here to repeat.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.inkSoft,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _summary(Workout w) =>
      '${dayDate(w.startedAt)} · ${plural(w.exercises.length, 'exercise')}';
}

/// [cards] two across with 12px between, a row as tall as its tallest card.
/// Each is given the width inside its padding, so it can decide how to wrap.
class _RepeatGrid extends StatelessWidget {
  const _RepeatGrid({required this.cards});

  final List<Widget Function(double inner)> cards;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: LayoutBuilder(
      builder: (context, box) {
        final inner = (box.maxWidth - 12) / 2 - 32;
        return Column(
          children: [
            for (var i = 0; i < cards.length; i += 2)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 12),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: cards[i](inner)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: i + 1 < cards.length
                            ? cards[i + 1](inner)
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// A past workout to repeat: its colour tile and a body showing the muscles it
/// trained, then its name, when it was last done and how many exercises it had.
class _RepeatCard extends StatelessWidget {
  const _RepeatCard({
    required this.inner,
    required this.workout,
    required this.log,
    required this.muscles,
    required this.views,
    required this.clock,
    required this.index,
    required this.now,
    required this.onTap,
  });

  /// The width inside the card's padding.
  final double inner;
  final Workout workout;
  final FitnessLog log;
  final ({Set<Muscle> main, Set<Muscle> helper}) muscles;
  final List<BodyArt> views;

  /// The screen's turning clock; null when nothing turns.
  final Animation<double>? clock;

  /// The card's place in the grid: later cards start a beat behind.
  final int index;
  final DateTime now;
  final VoidCallback onTap;

  static const _tile = 40.0, _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(14);
    final name = workout.name;
    final size = views.first.fullBody ? const Size(31, 78) : const Size(52, 78);
    final Widget figure;
    if (views.length > 1 && clock != null) {
      figure = _TurningBody(
        views: views,
        size: size,
        clock: clock!,
        offset:
            Motion.stagger.inMicroseconds *
            index /
            Motion.bodyTurn.inMicroseconds,
      );
    } else {
      final still = Motion.reduced(context) && views.length > 1
          ? BodyArt.workoutStill(main: muscles.main, helper: muscles.helper)
          : views.first;
      figure = BodyFigure(still, width: size.width, height: size.height);
    }
    final when = _when(workout.startedAt, now);
    final count = plural(workout.exercises.length, 'exercise');
    final tile = WorkoutTile(colour: workoutColour(log, name));
    final soft = theme.textTheme.bodySmall?.copyWith(
      fontFeatures: AppFonts.tabular,
    );
    return PressScale(
      child: Semantics(
        button: true,
        label: '$name, $when, $count',
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: NightColors.card,
          shape: RoundedRectangleBorder(borderRadius: radius),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The figure sits at the right of the tile, or under it,
                  // still at the right, when the card is too narrow for both.
                  if (_tile + _gap + size.width <= inner)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [tile, const Spacer(), figure],
                    )
                  else ...[
                    tile,
                    const SizedBox(height: _gap),
                    Align(alignment: Alignment.centerRight, child: figure),
                  ],
                  const SizedBox(height: 12),
                  Text(
                    name,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(when, style: soft),
                  Text(count, style: soft),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "Today" to "13 days ago", then the date.
  static String _when(DateTime then, DateTime now) =>
      dateOnly(now).difference(dateOnly(then)).inDays < 14
      ? ago(then, now)
      : dayDate(then);
}

/// The front with the back fading in over it, holding, and fading out, once
/// per [Motion.bodyTurn]. Opacity only: the figure never moves, so the crop
/// stays put. [offset] is the card's start, as a fraction of a turn.
class _TurningBody extends StatelessWidget {
  const _TurningBody({
    required this.views,
    required this.size,
    required this.clock,
    required this.offset,
  });

  final List<BodyArt> views;
  final Size size;
  final Animation<double> clock;
  final double offset;

  /// A fade as a share of the turn; the holds fill the rest, front first.
  static final _fade =
      Motion.monthTurn.inMicroseconds / Motion.bodyTurn.inMicroseconds;
  static final _hold = (1 - 2 * _fade) / 2;

  /// How much of the back shows at [t], a fraction of the turn.
  static double backAt(double t) {
    t = (t % 1 + 1) % 1;
    if (t < _hold) return 0;
    if (t < _hold + _fade) {
      return Motion.easeInOut.transform((t - _hold) / _fade);
    }
    if (t < 2 * _hold + _fade) return 1;
    return 1 - Motion.easeInOut.transform((t - 2 * _hold - _fade) / _fade);
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: AnimatedBuilder(
      animation: clock,
      builder: (context, _) => Stack(
        children: [
          BodyFigure(views.first, width: size.width, height: size.height),
          Opacity(
            opacity: backAt(clock.value - offset),
            child: BodyFigure(
              views.last,
              width: size.width,
              height: size.height,
            ),
          ),
        ],
      ),
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.onTap,
    this.subtitle,
    this.lead,
    this.strong = false,
  });

  final String title;
  final String? subtitle;
  final IconData? lead;
  final bool strong;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 64),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: NightColors.rule)),
        ),
        child: Row(
          children: [
            if (lead case final icon?) ...[
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: AppColors.ink,
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 20, color: NightColors.ground),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: strong ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                  if (subtitle case final s?)
                    Text(s, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
