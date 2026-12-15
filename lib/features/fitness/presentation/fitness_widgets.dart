import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../domain/fitness.dart';

/// The red dot that means a workout is being recorded.
class RecordingDot extends StatelessWidget {
  const RecordingDot({super.key, this.size = 8});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: FitnessColors.record,
        shape: BoxShape.circle,
      ),
    ),
  );
}

/// A rounded square in a workout's colour with a dumbbell on it.
class WorkoutTile extends StatelessWidget {
  const WorkoutTile({
    super.key,
    required this.colour,
    this.size = 40,
    this.radius = 12,
    this.glyph = 20,
  });

  final Color colour;
  final double size, radius, glyph;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colour,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(Icons.fitness_center, size: glyph, color: NightColors.ground),
    ),
  );
}

/// One day in a week or month. A trained day is a solid disc in its
/// workout's [colour] with the date in [child]. [today] ringed 1.5px in paper
/// white: outside the disc when trained (it overflows the 36px box, unclipped),
/// on the circle's edge otherwise. A day to come ([future]) is a 1px outline.
class DayDot extends StatelessWidget {
  const DayDot({
    super.key,
    this.colour,
    this.child,
    this.today = false,
    this.future = false,
  });

  final Color? colour;
  final Widget? child;
  final bool today, future;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => CustomPaint(
      size: const Size.square(36),
      painter: _DayPainter(
        colour,
        today: today,
        future: future,
        // A ring wider than its cell runs into the next day's disc.
        ringRadius: box.hasBoundedWidth
            ? math.max(18.75, math.min(20.5, box.maxWidth / 2 - 0.75))
            : 20.5,
      ),
      child: SizedBox.square(dimension: 36, child: Center(child: child)),
    ),
  );
}

class _DayPainter extends CustomPainter {
  const _DayPainter(
    this.colour, {
    required this.today,
    required this.future,
    required this.ringRadius,
  });

  final Color? colour;
  final double ringRadius;
  final bool today, future;

  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final radius = size.width / 2;
    Paint stroke(Color c, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..color = c;
    if (colour case final c?) {
      canvas.drawCircle(centre, radius, Paint()..color = c);
      if (today) {
        canvas.drawCircle(centre, ringRadius, stroke(AppColors.ink, 1.5));
      }
    } else if (today) {
      canvas.drawCircle(centre, radius - 0.75, stroke(AppColors.ink, 1.5));
    } else if (future) {
      canvas.drawCircle(centre, radius - 0.5, stroke(NightColors.rule, 1));
    }
  }

  @override
  bool shouldRepaint(_DayPainter old) =>
      old.colour != colour ||
      old.today != today ||
      old.future != future ||
      old.ringRadius != ringRadius;
}

/// The colour [name] has in [log].
Color workoutColour(FitnessLog log, String name) =>
    FitnessColors.workout[log.colourOf(name) % FitnessColors.workout.length];

/// A label over a figure: "Time" over "1h 12m".
class Stat extends StatelessWidget {
  const Stat({super.key, required this.label, required this.value});

  final String label, value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '$label, $value',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: theme.textTheme.bodySmall),
          Text(value, style: numberStyle(theme.textTheme.titleLarge)),
        ],
      ),
    );
  }
}

/// The caption over a list of sets: "SET   LBS × REPS". Units are said here
/// once, so each row is only numbers.
class SetColumnsHeader extends StatelessWidget {
  const SetColumnsHeader({
    super.key,
    this.first = 'SET',
    this.firstWidth = 40,
    this.horizontal = 24,
  });

  final String first;
  final double firstWidth;

  /// Side padding inside the rule, 0 under a heading that already has it.
  final double horizontal;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelSmall?.copyWith(
      color: AppColors.inkMuted,
      fontWeight: FontWeight.w600,
      letterSpacing: 0.6,
    );
    return Container(
      height: 32,
      padding: EdgeInsets.symmetric(horizontal: horizontal),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NightColors.rule)),
      ),
      child: Row(
        children: [
          SizedBox(
            width: firstWidth,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(first, style: style),
            ),
          ),
          Expanded(child: Text('LBS × REPS', style: style)),
        ],
      ),
    );
  }
}

/// The type of a set line: bigger than a row title, tabular like all numbers.
TextStyle? setLineStyle(ThemeData theme) =>
    theme.textTheme.titleMedium?.copyWith(fontSize: 22);

/// "130 × 10", "Body weight × 12". The × is soft; the numbers carry.
InlineSpan setSpan(SetEntry s, TextStyle? style, {Color? ink}) {
  final soft = style?.copyWith(
    color: AppColors.inkMuted,
    fontWeight: FontWeight.w400,
  );
  return TextSpan(
    style: ink == null ? style : style?.copyWith(color: ink),
    children: [
      TextSpan(text: s.weight == 0 ? 'Body weight' : formatWeight(s.weight)),
      TextSpan(text: ' × ', style: soft),
      TextSpan(text: '${s.reps}'),
    ],
  );
}

/// One exercise's name, then a row per set: "1   140 × 10".
class ExerciseSetRows extends StatelessWidget {
  const ExerciseSetRows({
    super.key,
    required this.name,
    required this.sets,
    this.bare = false,
    this.rowBuilder,
  });

  final String name;
  final List<SetEntry> sets;

  /// Just the set rows: no name, rule or padding, for under a heading that
  /// already has them.
  final bool bare;

  /// Wraps each set row, [index] in order, e.g. to fade it in.
  final Widget Function(int index, Widget row)? rowBuilder;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: bare
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(vertical: 12),
      decoration: bare
          ? null
          : const BoxDecoration(
              border: Border(top: BorderSide(color: NightColors.rule)),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!bare) ...[
            Text(
              name,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
          ],
          const SetColumnsHeader(horizontal: 0),
          for (final (k, s) in sets.indexed)
            (rowBuilder ?? (_, row) => row)(
              k,
              Semantics(
                container: true,
                label:
                    'Set ${k + 1}, ${s.weight == 0 ? 'body weight' : '${formatWeight(s.weight)} pounds'}, '
                    '${plural(s.reps, 'rep')}',
                excludeSemantics: true,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 44),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 40,
                        child: Text(
                          '${k + 1}',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: AppColors.inkMuted,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text.rich(setSpan(s, setLineStyle(theme))),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// An exercise on a past workout: a closed row of its name and set count;
/// tapping opens a row per set under it and turns the chevron.
class ExerciseDisclosure extends StatefulWidget {
  const ExerciseDisclosure({
    super.key,
    required this.name,
    required this.sets,
    this.first = false,
  });

  final String name;
  final List<SetEntry> sets;

  /// The first row under the stats has no rule above it.
  final bool first;

  @override
  State<ExerciseDisclosure> createState() => _ExerciseDisclosureState();
}

class _ExerciseDisclosureState extends State<ExerciseDisclosure>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: Motion.disclosure,
  );
  late final _size = CurvedAnimation(
    parent: _controller,
    curve: Motion.easeOut,
    reverseCurve: Motion.easeOut.flipped,
  );
  bool _open = false;

  /// One fade per stagger step. Rows past the last step share it, so 12 sets
  /// cost five animations, made once.
  late final _fades = [
    for (var i = 0; i <= _steps; i++)
      CurvedAnimation(
        parent: _controller,
        curve: Interval((i * _step).clamp(0.0, 0.9), 1, curve: Motion.easeOut),
        reverseCurve: Motion.easeOut.flipped,
      ),
  ];

  static const _steps = 4;
  static final _step =
      Motion.disclosureStagger.inMilliseconds /
      Motion.disclosure.inMilliseconds /
      3;

  @override
  void dispose() {
    for (final f in _fades) {
      f.dispose();
    }
    _size.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _open = !_open);
    _open ? _controller.forward() : _controller.reverse();
  }

  static double _width(BuildContext context, String text, TextStyle? style) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = p.width;
    p.dispose();
    return width;
  }

  static int _lines(
    BuildContext context,
    String text,
    TextStyle? style,
    double width,
  ) {
    final p = TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout(maxWidth: width < 1 ? 1 : width);
    final lines = p.computeLineMetrics().length;
    p.dispose();
    return lines;
  }

  /// Each set row fades in a beat after the one above, the first few only.
  Widget _row(int i, Widget row) =>
      FadeTransition(opacity: _fades[i.clamp(0, _steps)], child: row);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = Motion.reduced(context);
    final sets = widget.sets;
    final body = AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => _controller.isDismissed
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
              child: SizedBox(
                width: double.infinity,
                child: ExerciseSetRows(
                  name: widget.name,
                  sets: sets,
                  bare: true,
                  rowBuilder: _row,
                ),
              ),
            ),
    );
    return Container(
      decoration: BoxDecoration(
        border: widget.first
            ? null
            : const Border(top: BorderSide(color: NightColors.rule)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: _open,
            label: '${widget.name}, ${plural(sets.length, 'set')}',
            excludeSemantics: true,
            onTap: _toggle,
            child: InkWell(
              onTap: _toggle,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 56),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final nameStyle = theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      );
                      final countStyle = theme.textTheme.bodySmall?.copyWith(
                        fontFeatures: AppFonts.tabular,
                      );
                      final count = plural(sets.length, 'set');
                      final name = Text(widget.name, style: nameStyle);
                      final trailing = Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(count, style: countStyle),
                          const SizedBox(width: 4),
                          AnimatedRotation(
                            turns: _open ? 0.25 : 0,
                            duration: reduced
                                ? Duration.zero
                                : Motion.disclosure,
                            curve: Motion.easeOut,
                            child: const Icon(
                              Icons.chevron_right,
                              color: AppColors.inkSoft,
                            ),
                          ),
                        ],
                      );
                      // A long name keeps the full width and the count drops
                      // under it, instead of squeezing the name into a sliver.
                      final beside =
                          box.maxWidth -
                          _width(context, count, countStyle) -
                          4 -
                          24 -
                          12;
                      if (_lines(context, widget.name, nameStyle, beside) > 2) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              name,
                              Align(
                                alignment: Alignment.centerRight,
                                child: trailing,
                              ),
                            ],
                          ),
                        );
                      }
                      return Row(
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: name,
                            ),
                          ),
                          const SizedBox(width: 12),
                          trailing,
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          reduced
              ? body
              : SizeTransition(
                  sizeFactor: _size,
                  alignment: Alignment.topCenter,
                  child: body,
                ),
        ],
      ),
    );
  }
}

/// One set with its units, so the numbers can't be mixed up:
/// "140 lbs × 10 reps", "Body weight × 12 reps". Numbers in [style], units
/// in soft ink.
class SetSummary extends StatelessWidget {
  const SetSummary(this.set, {super.key, this.style});

  final SetEntry set;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.bodyMedium;
    final unit = base?.copyWith(
      color: AppColors.inkSoft,
      fontWeight: FontWeight.w400,
    );
    final body = set.weight == 0;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: body ? 'Body weight' : formatWeight(set.weight)),
          if (!body) TextSpan(text: ' lbs', style: unit),
          TextSpan(text: ' × ', style: unit),
          TextSpan(text: '${set.reps}'),
          TextSpan(text: set.reps == 1 ? ' rep' : ' reps', style: unit),
        ],
      ),
      style: base,
      semanticsLabel:
          '${body ? 'body weight' : '${formatWeight(set.weight)} pounds'}, '
          '${plural(set.reps, 'rep')}',
    );
  }
}

/// "48m", "1h 12m".
String shortLength(Duration d) {
  final m = d.inMinutes.clamp(0, 24 * 60);
  if (m < 60) return '${m}m';
  return '${m ~/ 60}h ${m % 60}m';
}

/// A figure in sans with tabular digits at [role]'s size, for numbers that
/// would otherwise land on a serif role.
TextStyle? numberStyle(TextStyle? role) => role?.copyWith(
  fontFamily: AppFonts.sans,
  fontWeight: FontWeight.w700,
  fontFeatures: AppFonts.tabular,
  letterSpacing: -0.5,
);

/// A small caps label over a section ("LAST SESSIONS").
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(
        text.toUpperCase(),
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(fontWeight: FontWeight.w600, letterSpacing: 0.6),
      ),
    );
  }
}

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String weekday(DateTime d) => _weekdays[d.weekday - 1];

/// "Nov 12".
String shortDate(DateTime d) => '${_months[d.month - 1]} ${d.day}';

/// "Mon 16 Nov".
String dayDate(DateTime d) => '${weekday(d)} ${d.day} ${_months[d.month - 1]}';

/// "6:10 pm".
String clockTime(DateTime d) {
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return '$h:${d.minute.toString().padLeft(2, '0')} '
      '${d.hour < 12 ? 'am' : 'pm'}';
}

/// "24 min", "1 h 12 min".
String duration(DateTime from, DateTime to) {
  final m = to.difference(from).inMinutes.clamp(0, 24 * 60);
  if (m < 60) return '$m min';
  return '${m ~/ 60} h ${m % 60} min';
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

/// "Today", "Yesterday", "4 days ago", "3 weeks ago".
String ago(DateTime then, DateTime now) {
  final days = dateOnly(now).difference(dateOnly(then)).inDays;
  if (days <= 0) return 'Today';
  if (days == 1) return 'Yesterday';
  if (days < 14) return '$days days ago';
  if (days < 60) return '${days ~/ 7} weeks ago';
  final months = days ~/ 30;
  return months < 24 ? '$months months ago' : '${days ~/ 365} years ago';
}

String plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';
