import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/cobalt.dart';
import '../../finance/domain/money.dart';
import '../domain/split_draft.dart';
import 'split_widgets.dart';

/// One person on the shared image.
typedef ShareLine = ({int person, String name, String detail, int cents});

/// The lines for the image: everyone else first, the owner last and quiet.
List<ShareLine> shareLines(SplitDraft draft) {
  final names = draft.names;
  final lines = <ShareLine>[];
  if (draft.mode == SplitMode.even) {
    for (final (p, cents) in draft.evenShares.indexed) {
      lines.add((person: p, name: names[p], detail: '', cents: cents));
    }
  } else {
    final shares = draft.shares;
    for (var p = 0; p < names.length; p++) {
      lines.add((
        person: p,
        name: names[p],
        detail: [
          for (final item in draft.items)
            if (item.owners.contains(p))
              '${_part(item.owners.length)}${item.name}',
        ].join(', '),
        cents: shares[p].totalCents,
      ));
    }
  }
  return [...lines.skip(1), lines.first];
}

String _part(int n) => switch (n) {
  1 => '',
  2 => '½ ',
  3 => '⅓ ',
  4 => '¼ ',
  _ => '1/$n ',
};

/// What lands in the group chat: the place, the total, and each person's
/// amount in their colour. Drawn at a fixed size so it reads the same
/// whatever the phone's text size.
class SplitShareCard extends StatelessWidget {
  const SplitShareCard({super.key, required this.draft, required this.date});

  final SplitDraft draft;
  final String date;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final place = draft.place.trim();
    final initials = draft.initials;
    final lines = shareLines(draft);
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.noScaling),
      child: Material(
        color: NightColors.ground,
        child: SizedBox(
          width: 390,
          child: Stack(
            children: [
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: CobaltField(height: 220, drift: false),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      place.isEmpty ? 'Split' : place,
                      style: text.headlineMedium?.copyWith(
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$date · ${formatMoney(draft.totalCents)}',
                      style: text.bodyMedium?.copyWith(color: NightColors.note),
                    ),
                    const SizedBox(height: 12),
                    for (final (k, line) in lines.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          border: k == lines.length - 1
                              ? null
                              : const Border(
                                  bottom: BorderSide(color: NightColors.rule),
                                ),
                        ),
                        child: Row(
                          children: [
                            Face(
                              person: line.person,
                              initials: initials[line.person],
                              size: 32,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    line.name,
                                    style: text.titleMedium?.copyWith(
                                      color: line.person == 0
                                          ? AppColors.inkSoft
                                          : null,
                                    ),
                                  ),
                                  if (line.detail.isNotEmpty)
                                    Text(
                                      line.detail,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.labelSmall,
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              formatMoney(line.cents),
                              style: text.titleLarge?.copyWith(
                                fontFamily: AppFonts.sans,
                                fontFeatures: AppFonts.tabular,
                                color: line.person == 0
                                    ? AppColors.inkSoft
                                    : AppColors.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Text(
                          'viOS',
                          style: text.titleSmall?.copyWith(
                            fontFamily: AppFonts.serif,
                            fontWeight: FontWeight.w800,
                            color: AppColors.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The card drawn out of sight behind a screen, ready to become a picture.
class HiddenShareCard extends StatelessWidget {
  const HiddenShareCard({
    super.key,
    required this.boundary,
    required this.card,
  });

  final GlobalKey boundary;
  final Widget card;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      top: 0,
      child: IgnorePointer(
        child: ExcludeSemantics(
          child: RepaintBoundary(key: boundary, child: card),
        ),
      ),
    );
  }
}

/// Turns the card behind [boundary] into a PNG and opens the share sheet,
/// with [text] for apps that only take words. Returns false when it
/// couldn't.
Future<bool> shareCard(GlobalKey boundary, String text) async {
  final render = boundary.currentContext?.findRenderObject();
  if (render is! RenderRepaintBoundary) return false;
  try {
    final image = await render.toImage(pixelRatio: 3);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    if (png == null) return false;
    await SharePlus.instance.share(
      ShareParams(
        text: text,
        files: [
          XFile.fromData(
            png.buffer.asUint8List(),
            mimeType: 'image/png',
            name: 'split.png',
          ),
        ],
      ),
    );
    return true;
  } catch (_) {
    return false;
  }
}

/// "Mon 26 Oct", for the image.
String shareDate(DateTime d) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}';
}

/// The same totals in words: "Corner Bistro: Anna $32.93, Alex $26.81".
String shareText(SplitDraft draft) {
  final place = draft.place.trim();
  final people = [
    for (final line in shareLines(draft))
      if (line.person != 0) '${line.name} ${formatMoney(line.cents)}',
  ].join(', ');
  return '${place.isEmpty ? 'Split' : place}: $people. '
      'Total ${formatMoney(draft.totalCents)}.';
}
