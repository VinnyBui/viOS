import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_scale.dart';
import '../domain/catalog.dart';

/// The colour a body group lights up in: the workout identity colours.
Color bodyColor(BodyGroup g) =>
    FitnessColors.workout[switch (g) {
      BodyGroup.back => 0,
      BodyGroup.shoulders => 1,
      BodyGroup.legs => 2,
      BodyGroup.chest => 3,
      BodyGroup.arms => 4,
      BodyGroup.core => 5,
    }];

/// A body group's helper-muscle colour: [bodyColor] mixed toward the card.
Color bodyTint(BodyGroup g) =>
    FitnessColors.workoutTint[FitnessColors.workout.indexOf(bodyColor(g))];

/// A group's muscles in the order their tiles come.
List<Muscle> tileMuscles(BodyGroup g) => g == BodyGroup.arms
    ? const [Muscle.biceps, Muscle.forearms, Muscle.triceps]
    : g.muscles;

/// What one drawing of the body shows: which side, how much of it, and the
/// regions lit.
class BodyArt {
  const BodyArt._(
    this.back,
    this.crop,
    this.lit,
    this.color, {
    this.helper = const {},
    this.fills = const {},
  });

  factory BodyArt.group(BodyGroup g) {
    final (back, crop, lit) = switch (g) {
      BodyGroup.back => (
        true,
        _torso,
        const {'lats', 'lowerBack', 'middleBack', 'traps'},
      ),
      BodyGroup.chest => (
        false,
        _torso,
        const {'upperChest', 'midChest', 'lowerChest'},
      ),
      BodyGroup.shoulders => (
        false,
        const Rect.fromLTWH(60, 60, 280, 420),
        const {'sideDelts', 'frontDelts'},
      ),
      BodyGroup.arms => (
        false,
        const Rect.fromLTWH(60, 100, 280, 420),
        const {'upperArm', 'biceps', 'forearms'},
      ),
      BodyGroup.legs => (
        false,
        const Rect.fromLTWH(85, 350, 230, 345),
        const {'quads', 'innerThigh', 'outerThigh', 'shins'},
      ),
      BodyGroup.core => (
        false,
        const Rect.fromLTWH(85, 150, 230, 345),
        const {'abs', 'obliques'},
      ),
    };
    return BodyArt._(back, crop, lit, bodyColor(g));
  }

  factory BodyArt.muscle(Muscle m) {
    const arm = Rect.fromLTWH(40, 140, 186, 340);
    final (back, crop, region) = switch (m) {
      Muscle.lats => (true, _torso, 'lats'),
      Muscle.middleBack => (true, _torso, 'middleBack'),
      Muscle.lowerBack => (true, _torso, 'lowerBack'),
      Muscle.traps => (true, _torso, 'traps'),
      Muscle.biceps => (false, arm, 'biceps'),
      Muscle.forearms => (false, arm, 'forearms'),
      Muscle.triceps => (true, arm, 'triceps'),
      Muscle.quadriceps => (false, _leg(348), 'quads'),
      Muscle.hamstrings => (true, _leg(370), 'hamstrings'),
      Muscle.glutes => (true, _leg(304), 'glutes'),
      Muscle.calves => (true, _leg(506), 'calves'),
      Muscle.adductors => (false, _leg(370), 'innerThigh'),
      Muscle.abductors => (false, _leg(326), 'outerThigh'),
      // One muscle each: drawn as their group.
      Muscle.abdominals ||
      Muscle.chest ||
      Muscle.shoulders => (false, null, ''),
    };
    if (crop == null) return BodyArt.group(m.group);
    return BodyArt._(back, crop, {region}, bodyColor(m.group));
  }

  factory BodyArt.part(MusclePart p) {
    const chest = Rect.fromLTWH(95, 110, 210, 315);
    const delts = Rect.fromLTWH(75, 120, 250, 375);
    final (back, crop) = switch (p) {
      MusclePart.upperChest ||
      MusclePart.midChest ||
      MusclePart.lowerChest => (false, chest),
      MusclePart.frontDelts || MusclePart.sideDelts => (false, delts),
      MusclePart.rearDelts => (true, delts),
    };
    return BodyArt._(back, crop, {p.name}, bodyColor(p.muscle.group));
  }

  /// One side of a past workout. Each lit region takes its body group's
  /// colour: [main] muscles in full, [helper] muscles in the group's tint. The
  /// crop is the same for both sides, so a figure turning between them holds
  /// still: the smallest that covers every muscle lit on either side.
  factory BodyArt.workout({
    required bool back,
    required Set<Muscle> main,
    required Set<Muscle> helper,
  }) {
    final all = {...main, ...helper};
    final groups = {for (final m in all) m.group};
    final Rect crop;
    if (groups.length == 1) {
      crop = switch (groups.single) {
        BodyGroup.back || BodyGroup.chest => _torso,
        BodyGroup.shoulders => const Rect.fromLTWH(60, 60, 280, 420),
        BodyGroup.arms => const Rect.fromLTWH(60, 100, 280, 420),
        BodyGroup.core => const Rect.fromLTWH(85, 150, 230, 345),
        BodyGroup.legs =>
          all.every(_isBack)
              ? const Rect.fromLTWH(85, 380, 230, 345)
              : const Rect.fromLTWH(85, 350, 230, 345),
      };
    } else if (groups.isNotEmpty && !groups.contains(BodyGroup.legs)) {
      crop = _torso;
    } else {
      crop = _fullBody;
    }
    final lit = <String>{}, tinted = <String>{};
    final fills = <String, Color>{};
    for (final m in main) {
      for (final r in _regions(m, back)) {
        lit.add(r);
        fills[r] = bodyColor(m.group);
      }
    }
    for (final m in helper) {
      for (final r in _regions(m, back)) {
        if (lit.contains(r)) continue;
        tinted.add(r);
        fills[r] = bodyTint(m.group);
      }
    }
    return BodyArt._(
      back,
      crop,
      lit,
      NightColors.rule,
      helper: tinted,
      fills: fills,
    );
  }

  /// What a past workout looks like: the front, then the back, for each side
  /// it lights. Nothing lit gives one grey full-body front.
  static List<BodyArt> workoutViews({
    required Set<Muscle> main,
    required Set<Muscle> helper,
  }) {
    final all = {...main, ...helper};
    final sides = [
      if (all.any((m) => !_isBack(m))) false,
      if (all.any(_isBack)) true,
    ];
    if (sides.isEmpty) {
      return const [BodyArt._(false, _fullBody, {}, NightColors.rule)];
    }
    return [
      for (final back in sides)
        BodyArt.workout(back: back, main: main, helper: helper),
    ];
  }

  /// The side to hold when nothing turns: the one with more main muscles, the
  /// front on a tie.
  static BodyArt workoutStill({
    required Set<Muscle> main,
    required Set<Muscle> helper,
  }) {
    final views = workoutViews(main: main, helper: helper);
    if (views.length == 1) return views.single;
    final backs = main.where(_isBack).length;
    return backs > main.length - backs ? views.last : views.first;
  }

  /// Muscles seen from behind; the rest are seen from the front.
  static bool _isBack(Muscle m) => const {
    Muscle.lats,
    Muscle.middleBack,
    Muscle.lowerBack,
    Muscle.traps,
    Muscle.triceps,
    Muscle.hamstrings,
    Muscle.glutes,
    Muscle.calves,
  }.contains(m);

  /// The drawn regions of [m] on the [back] or front of the body.
  static Set<String> _regions(Muscle m, bool back) {
    if (back) {
      return switch (m) {
        Muscle.lats => const {'lats'},
        Muscle.middleBack => const {'middleBack'},
        Muscle.lowerBack => const {'lowerBack'},
        Muscle.traps => const {'traps'},
        Muscle.triceps => const {'triceps'},
        Muscle.hamstrings => const {'hamstrings'},
        Muscle.glutes => const {'glutes'},
        Muscle.calves => const {'calves'},
        Muscle.shoulders => const {'rearDelts'},
        _ => const {},
      };
    }
    return switch (m) {
      Muscle.abdominals => const {'abs', 'obliques'},
      Muscle.chest => const {'upperChest', 'midChest', 'lowerChest'},
      Muscle.shoulders => const {'sideDelts', 'frontDelts'},
      Muscle.biceps => const {'upperArm', 'biceps'},
      Muscle.forearms => const {'forearms'},
      Muscle.quadriceps => const {'quads'},
      Muscle.adductors => const {'innerThigh'},
      Muscle.abductors => const {'outerThigh'},
      _ => const {},
    };
  }

  static const _torso = Rect.fromLTWH(85, 85, 230, 345);
  static const _fullBody = Rect.fromLTWH(40, 20, 320, 800);
  static Rect _leg(double top) => Rect.fromLTWH(95, top, 210, 315);

  final bool back;

  /// The part of the 400-wide figure shown.
  final Rect crop;
  final Set<String> lit;
  final Color color;

  /// A workout's helper regions, in each group's tint.
  final Set<String> helper;

  /// The colour of each lit region, when it isn't one [color] for all.
  final Map<String, Color> fills;

  /// The whole body, drawn tall and thin.
  bool get fullBody => crop == _fullBody;
}

/// The body with [art]'s regions lit; [lit] false leaves it all grey. Purely
/// decorative: whatever holds it carries the words.
class BodyFigure extends StatelessWidget {
  const BodyFigure(
    this.art, {
    super.key,
    this.width = 94,
    this.height = 141,
    this.lit = true,
  });

  final BodyArt art;
  final double width, height;
  final bool lit;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size(width, height),
    // The fine lines only read at tile size.
    painter: _BodyPainter(art, lit: lit, detail: width >= 80),
  );
}

class _BodyPainter extends CustomPainter {
  _BodyPainter(this.art, {required this.lit, required this.detail});

  final BodyArt art;
  final bool lit, detail;

  @override
  void paint(Canvas canvas, Size size) {
    final crop = art.crop;
    final scale = math.min(size.width / crop.width, size.height / crop.height);
    canvas
      ..clipRect(Offset.zero & size)
      ..translate(
        (size.width - crop.width * scale) / 2 - crop.left * scale,
        (size.height - crop.height * scale) / 2 - crop.top * scale,
      )
      ..scale(scale);

    final body = Paint()..color = NightColors.rule;
    final unlit = Paint()..color = AppColors.ink.withValues(alpha: 0.15);
    final on = Paint()..color = art.color;
    final edge = Paint()
      ..color = NightColors.ground
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeJoin = StrokeJoin.round;
    final line = Paint()
      ..color = NightColors.ground.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;

    canvas
      ..drawOval(_oval(200, 62, 31, 41), body)
      ..drawOval(_oval(168, 66, 5, 10), body)
      ..drawOval(_oval(232, 66, 5, 10), body)
      ..drawPath(_neck, body);

    final regions = art.back ? _backRegions : _frontRegions;
    final lines = art.back ? _backLines : _frontLines;
    // One half is drawn; the other is its mirror image.
    for (final mirrored in const [false, true]) {
      canvas.save();
      if (mirrored) {
        canvas
          ..translate(400, 0)
          ..scale(-1, 1);
      }
      canvas.drawPath(_half, body);
      for (final (name, path) in regions) {
        canvas
          ..drawPath(path, body)
          ..drawPath(
            path,
            !lit
                ? unlit
                : art.fills[name] != null
                ? (Paint()..color = art.fills[name]!)
                : art.lit.contains(name)
                ? on
                : unlit,
          )
          ..drawPath(path, edge);
      }
      if (detail) {
        for (final path in lines) {
          canvas.drawPath(path, line);
        }
      }
      canvas.restore();
    }
  }

  static Rect _oval(double x, double y, double rx, double ry) =>
      Rect.fromCenter(center: Offset(x, y), width: rx * 2, height: ry * 2);

  @override
  bool shouldRepaint(_BodyPainter old) =>
      old.lit != lit ||
      old.detail != detail ||
      old.art.back != art.back ||
      old.art.crop != art.crop ||
      old.art.color != art.color ||
      !mapEquals(old.art.fills, art.fills) ||
      !setEquals(old.art.helper, art.helper) ||
      !setEquals(old.art.lit, art.lit);
}

/// Whether a heading has room for a small figure beside it: at large text the
/// words need the width, and the drawing is only decoration.
bool fitsHeadingFigure(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(1) <= 1.3;

/// A body part to open or pick: its figure over a name and a second line.
class BodyTile extends StatelessWidget {
  const BodyTile({
    super.key,
    required this.art,
    required this.name,
    required this.onTap,
    this.count,
    this.color = NightColors.ground,
    this.empty = false,
    this.countColor,
    this.selected,
    this.error = false,
    this.figure = const Size(94, 141),
  });

  final BodyArt art;
  final String name;

  /// Null while the library that would give it is still loading.
  final String? count;
  final VoidCallback onTap;

  /// What the tile is made of.
  final Color color;

  /// Nothing inside: greyed, but it still opens.
  final bool empty;

  final Color? countColor;

  /// Null on a tile that only opens something.
  final bool? selected;

  /// Something inside still needs choosing: a seal outline and no check.
  final bool error;

  final Size figure;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final radius = BorderRadius.circular(14);
    final checked = (selected ?? false) && !error;
    return PressScale(
      child: Semantics(
        button: true,
        selected: selected,
        label: [name, ?count].join(', '),
        excludeSemantics: true,
        onTap: onTap,
        child: Material(
          color: color,
          animationDuration: Motion.press,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: error || checked
                ? BorderSide(
                    color: error ? AppColors.seal : AppColors.ink,
                    width: 2,
                  )
                : BorderSide.none,
          ),
          child: InkWell(
            borderRadius: radius,
            onTap: onTap,
            child: Stack(
              fit: StackFit.passthrough,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 16, bottom: 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Opacity(
                          opacity: empty ? 0.5 : 1,
                          child: BodyFigure(
                            art,
                            width: figure.width,
                            height: figure.height,
                            lit: !empty,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w600,
                                color: empty ? AppColors.inkSoft : null,
                              ),
                            ),
                            if (count case final c?)
                              Text(
                                c,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: empty
                                      ? AppColors.inkMuted
                                      : countColor,
                                  fontFeatures: AppFonts.tabular,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (checked)
                  const Positioned(top: 10, right: 10, child: _Check()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The mark on a picked tile.
class _Check extends StatelessWidget {
  const _Check();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(color: AppColors.ink, shape: BoxShape.circle),
    child: Padding(
      padding: EdgeInsets.all(4),
      child: Icon(Icons.check, size: 16, color: NightColors.ground),
    ),
  );
}

/// [tiles] two across, or one when a column would be too narrow for the
/// longest names at this text size.
class BodyTileGrid extends StatelessWidget {
  const BodyTileGrid(this.tiles, {super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24),
    child: LayoutBuilder(
      builder: (context, box) {
        // A tile's text has its width less 28; "Hamstrings" needs about 100.
        final two =
            (box.maxWidth - 8) / 2 - 28 >=
            MediaQuery.textScalerOf(context).scale(100);
        final across = two ? 2 : 1;
        return Column(
          children: [
            for (var i = 0; i < tiles.length; i += across)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: tiles[i]),
                      if (two) ...[
                        const SizedBox(width: 8),
                        Expanded(
                          child: i + 1 < tiles.length
                              ? tiles[i + 1]
                              : const SizedBox.shrink(),
                        ),
                      ],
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

// The drawing, on a 400-wide figure: the left half only, apart from the head
// and neck. Paths use absolute M, C, L and Z.

Path _path(String d) {
  final path = Path();
  final parts = RegExp(r'[MCLZ]|-?\d+(?:\.\d+)?')
      .allMatches(d)
      .map((m) => m[0]!)
      .toList();
  var i = 0;
  var command = 'M';
  double next() => double.parse(parts[i++]);
  while (i < parts.length) {
    if ('MCLZ'.contains(parts[i])) command = parts[i++];
    switch (command) {
      case 'M':
        path.moveTo(next(), next());
      case 'L':
        path.lineTo(next(), next());
      case 'C':
        path.cubicTo(next(), next(), next(), next(), next(), next());
      case 'Z':
        path.close();
    }
  }
  return path;
}

final _neck = _path(
  'M183,92 C183,112 181,130 176,146 L224,146 C219,130 217,112 217,92 Z',
);

final _half = _path(
  'M200,108 L184,108 C183,122 182,134 180,144 C160,150 140,154 122,158 C100,162 86,178 82,204 C78,226 77,250 78,276 C79,300 80,318 82,332 C74,352 68,378 64,404 C62,422 62,440 64,452 C58,466 58,486 64,500 C70,510 80,510 86,502 C92,490 92,470 88,456 C96,430 106,398 110,366 C112,352 113,342 112,334 C116,314 118,281.3 118,261.5 C118,251.6 120,243.3 124,236 C128,258.2 136,283 140,306.1 C140,325.9 136,345.7 130,363.9 C122,385.4 118,408.5 120,434.5 C122,486 128,537.4 136,577.7 C134,593.4 134,606.8 136,620.2 C134,656 138,696.3 146,734.4 C150,752.3 152,765.7 150,779.1 C146,790.3 138,799.3 140,806 C150,812.7 176,812.7 188,806 C190,794.8 186,781.4 182,768 C182,745.6 186,712 188,676.2 C190,644.9 188,615.8 184,591.1 C188,553.1 192,508.3 194,463.6 C196,445.7 198,430 200,425 Z',
);

final _frontRegions = <(String, Path)>[
  (
    '',
    _path(
      'M172,98 C178,118 188,138 196,156 L200,156 L200,150 C194,132 186,112 182,96 Z',
    ),
  ),
  (
    '',
    _path(
      'M180,128 C168,140 150,148 128,156 C146,158 162,158 176,152 C182,148 184,140 184,132 Z',
    ),
  ),
  (
    'upperArm',
    _path(
      'M86,222 C80,246 78,274 79,300 C80,314 82,324 85,332 C86,306 87,278 90,254 C88,244 87,232 86,222 Z',
    ),
  ),
  (
    'biceps',
    _path(
      'M100,236 C112,248 116,270 114,294 C112,312 106,326 98,334 C90,324 86,304 87,282 C88,262 92,246 100,236 Z',
    ),
  ),
  (
    'sideDelts',
    _path(
      'M124,158 C102,160 88,176 84,202 C82,224 85,240 90,254 C94,236 100,214 106,196 C110,184 116,170 124,158 Z',
    ),
  ),
  (
    'frontDelts',
    _path(
      'M124,158 C116,170 110,184 106,196 C100,214 94,236 90,254 C100,236 112,216 124,204 C130,188 136,172 142,162 C136,159 130,158 124,158 Z',
    ),
  ),
  (
    'upperChest',
    _path(
      'M146,162 C164,160 184,160 198,164 L198,192 C178,190 156,190 134,193 C138,180 142,170 146,162 Z',
    ),
  ),
  (
    'midChest',
    _path(
      'M134,193 C156,190 178,190 198,192 L198,220 C178,222 152,222 127,214 C127,206 130,199 134,193 Z',
    ),
  ),
  (
    'lowerChest',
    _path(
      'M127,214 C152,222 178,222 198,220 L198,232 C184,243.3 160,245 140,238 C130,232 125,222 127,214 Z',
    ),
  ),
  (
    'forearms',
    _path(
      'M86,338 C98,340 108,348 110,362 C108,392 98,424 88,452 L68,452 C64,424 68,394 74,368 C77,354 80,344 86,338 Z',
    ),
  ),
  (
    '',
    _path(
      'M126,238 C130,248.3 134,259.8 138,273 L144,258.2 C138,251.6 132,245 126,238 Z',
    ),
  ),
  (
    '',
    _path(
      'M142,245 L156,248.3 L154,254.9 L140,253.2 Z M142,258.2 L158,261.5 L156,268.1 L141,266.4 Z M141,271.4 L158,274.7 L157,281.3 L141,279.7 Z',
    ),
  ),
  (
    'abs',
    _path(
      'M173,247 C180,244 190,243 197,244 L197,268 C190,270 179,270 172,268 C170,261 170,253 173,247 Z',
    ),
  ),
  (
    'abs',
    _path(
      'M172,273 C180,271 190,271 197,273 L197,297 C190,299 180,299 172,297 C171,290 171,280 172,273 Z',
    ),
  ),
  (
    'abs',
    _path(
      'M173,302 C180,300 190,300 197,302 L197,325 C190,328 181,328 174,325 C173,318 173,309 173,302 Z',
    ),
  ),
  (
    'abs',
    _path(
      'M174,331 C181,333 190,333 197,331 L197,375 C190,373 183,365 179,353 C176,346 174,339 174,331 Z',
    ),
  ),
  (
    'obliques',
    _path(
      'M164,258 C168,266 168,280 168,296 L169,328 C171,346 178,366 190,381 C176,385 155,376 137,366 C142,348 144,330 143,306 C146,290 156,270 164,258 Z',
    ),
  ),
  (
    'quads',
    _path(
      'M146,375.5 C162,388.7 178,403.6 186,418.4 C190,461.3 186,508.3 178,553.1 C172,573.2 164,582.2 156,582.2 C146,582.2 138,571 134,550.9 C126,508.3 122,463.6 124,428.3 C128,408.5 136,388.7 146,375.5 Z',
    ),
  ),
  (
    'innerThigh',
    _path(
      'M180,410.2 C190,415.1 198,423.4 198,434.5 C196,470.3 190,501.6 182,533 C178,508.3 174,463.6 172,430 C172,420.1 176,413.5 180,410.2 Z',
    ),
  ),
  (
    'outerThigh',
    _path(
      'M134,363.9 C126,378.8 120,398.6 120,420.1 C124,430 130,441.2 136,447.9 C138,421.7 142,398.6 146,377.1 C142,372.2 138,367.2 134,363.9 Z',
    ),
  ),
  (
    '',
    _path(
      'M144,602.3 C150,595.6 158,595.6 162,604.6 C164,647.1 160,694.1 154,736.6 C150,738.9 148,736.6 147,732.1 C140,691.9 138,647.1 144,602.3 Z',
    ),
  ),
  (
    'shins',
    _path(
      'M170,602.3 C182,615.8 188,644.9 186,678.4 C184,700.8 178,714.2 172,712 C168,680.7 168,638.1 170,602.3 Z',
    ),
  ),
];

final _backRegions = <(String, Path)>[
  ('', _path('M187,100 C189,112 193,121 200,126 L200,100 Z')),
  (
    'lats',
    _path(
      'M124,236 C134,249.9 144,254.9 152,253.2 C166,248.3 176,238 182,232 C190,253.2 196,273 198,289.6 C196,294.5 190,299.5 186,302.8 C182,312.7 180,321 178,329.2 C160,322.6 148,311 140,296.2 C132,278 126,258.2 124,236 Z',
    ),
  ),
  (
    'lowerBack',
    _path(
      'M200,279.7 L200,378.8 C190,378.8 182,373.8 179,363.9 C176,339.1 178,311 186,287.9 C190,284.6 196,281.3 200,279.7 Z',
    ),
  ),
  (
    '',
    _path(
      'M140,299.5 C152,314.3 166,325.9 177,332.5 C177,349 179,362.3 181,370.5 C166,370.5 148,367.2 134,362.3 C138,344.1 140,322.6 140,299.5 Z',
    ),
  ),
  (
    'middleBack',
    _path(
      'M128,170 C140,172 152,178 162,186 C170,196 176,210 178,222 C164,230 146,234 132,230 C130,214 130,190 128,170 Z',
    ),
  ),
  (
    'middleBack',
    _path(
      'M132,234 C146,238 164,234 178,226 C176,238 166,246.6 152,251.6 C142,251.6 134,245 132,234 Z',
    ),
  ),
  (
    'traps',
    _path(
      'M200,128 C194,128 188,124 186,114 C184,130 172,144 150,154 C140,158 130,161 124,164 C134,168 144,172 152,178 C162,186 172,196 178,210 C186,232 194,258.2 200,286.3 Z',
    ),
  ),
  (
    'triceps',
    _path(
      'M86,214 C98,222 108,240 112,262 C114,288 110,312 102,332 L86,334 C80,312 78,286 79,262 C80,242 82,226 86,214 Z',
    ),
  ),
  (
    '',
    _path(
      'M124,164 C104,164 88,180 84,204 C82,224 86,240 94,254 C98,236 102,214 108,196 C112,184 118,172 124,164 Z',
    ),
  ),
  (
    'rearDelts',
    _path(
      'M124,164 C118,172 112,184 108,196 C102,214 98,236 94,254 C104,234 116,214 130,200 C132,186 130,174 124,164 Z',
    ),
  ),
  (
    '',
    _path(
      'M86,338 C98,340 108,348 110,362 C108,392 98,424 88,452 L68,452 C64,424 68,394 74,368 C77,354 80,344 86,338 Z',
    ),
  ),
  (
    '',
    _path(
      'M134,363.9 C148,368.9 164,372.2 176,373.8 C160,377.1 146,383.7 136,393.7 C130,387 128,375.5 134,363.9 Z',
    ),
  ),
  (
    'glutes',
    _path(
      'M200,375.5 C186,372.2 164,373.8 148,382.1 C134,390.3 126,403.6 128,418.4 C132,436.7 150,450.1 172,450.1 C188,450.1 198,441.2 200,432.2 Z',
    ),
  ),
  (
    'hamstrings',
    _path(
      'M130,434.5 C142,450.1 160,456.9 176,454.6 C184,490.4 184,533 176,573.2 C168,582.2 156,582.2 148,575.5 C136,541.9 128,499.4 126,463.6 C126,452.4 128,443.4 130,434.5 Z',
    ),
  ),
  (
    '',
    _path(
      'M178,452.4 C188,454.6 196,450.1 199,443.4 C199,472.5 196,497.1 190,521.8 C184,501.6 180,477 178,452.4 Z',
    ),
  ),
  (
    'calves',
    _path(
      'M146,597.9 C158,588.9 176,591.1 184,604.6 C190,633.7 188,669.5 180,700.8 C174,714.2 162,716.5 154,705.3 C142,676.2 138,633.7 146,597.9 Z',
    ),
  ),
];

final _frontLines = <Path>[
  _path('M150,156 C164,152 180,150 194,154'),
  _path('M160,397 C162,441.2 164,497.1 166,564.3'),
  _path('M144,415.1 C142,463.6 144,519.5 150,571'),
  _path('M180,508.3 C176,530.7 170,553.1 166,571'),
  _path('M84,350 C82,380 80,410 76,446'),
  _path('M100,252 C102,276 102,300 98,326'),
  _path('M150,582.2 C156,591.1 168,591.1 174,582.2'),
];

final _backLines = <Path>[
  _path('M200,130 L200,430'),
  _path('M136,200 C148,204 160,210 170,218'),
  _path('M92,262 C96,282 100,300 100,316 M104,262 C102,288 100,304 100,316'),
  _path('M150,273 C162,281.3 172,294.5 182,307.7'),
  _path('M138,441.2 C156,452.4 180,452.4 200,443.4'),
  _path('M156,463.6 C156,508.3 158,541.9 160,575.5'),
  _path('M164,602.3 C164,642.6 164,676.2 166,705.3'),
  _path('M84,350 C82,380 80,410 76,446'),
  _path('M148,582.2 C158,588.9 172,588.9 182,582.2'),
];
