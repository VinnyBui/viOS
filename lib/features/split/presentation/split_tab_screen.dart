import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/glow_backdrop.dart';
import '../../../core/widgets/press_scale.dart';
import '../../finance/presentation/module_title.dart';
import '../domain/split_draft.dart';
import 'split_controller.dart';

/// Picks the photo. Overridable so tests and the dev harness don't open
/// the camera.
final receiptPhotoProvider = Provider<Future<Uint8List?> Function(bool camera)>(
  (ref) => (camera) async {
    final photo = await ImagePicker().pickImage(
      source: camera ? ImageSource.camera : ImageSource.gallery,
      // Enough to read receipt print, small enough to upload quickly.
      maxWidth: 1200,
      maxHeight: 1200,
      imageQuality: 75,
      requestFullMetadata: false,
    );
    return photo?.readAsBytes();
  },
);

/// The Split tab: how to split, then how the bill gets in.
class SplitTabScreen extends ConsumerStatefulWidget {
  const SplitTabScreen({super.key});

  @override
  ConsumerState<SplitTabScreen> createState() => _SplitTabScreenState();
}

class _SplitTabScreenState extends ConsumerState<SplitTabScreen> {
  var _mode = SplitMode.byItem;
  var _picking = false;

  String get _next =>
      _mode == SplitMode.even ? Routes.splitEven : Routes.splitPeople;

  Future<void> _photo({required bool camera}) async {
    if (_picking) return;
    setState(() => _picking = true);
    final Uint8List? bytes;
    try {
      bytes = await ref.read(receiptPhotoProvider)(camera);
    } on PlatformException {
      if (!mounted) return;
      setState(() => _picking = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              camera
                  ? "The camera isn't allowed. Allow it in Settings, or "
                        'choose a photo.'
                  : "Photos aren't allowed. Allow them in Settings, or type "
                        'it in.',
            ),
          ),
        );
      return;
    }
    if (!mounted) return;
    setState(() => _picking = false);
    if (bytes == null) return;
    // Not awaited: the receipt is read while the next screen is filled in.
    ref.read(splitProvider.notifier).startScan(_mode, bytes);
    context.push(_next);
  }

  void _type() {
    ref.read(splitProvider.notifier).start(_mode);
    context.push(_next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          children: [
            const Positioned(top: 0, left: 0, right: 0, child: GlowBackdrop()),
            SafeArea(
              bottom: false,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight,
                    ),
                    child: IntrinsicHeight(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // The title's tap area pads its text by 8; this
                            // lines the text up with Home's.
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Transform.translate(
                                offset: const Offset(-8, 0),
                                child: const ModuleTitle(),
                              ),
                            ),
                            const SizedBox(height: 32),
                            Semantics(
                              header: true,
                              child: Text(
                                'Split a bill',
                                style: theme.textTheme.headlineLarge,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Work out who owes what.',
                              style: theme.textTheme.bodyLarge?.copyWith(
                                color: NightColors.note,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 24),
                            _ModeSwitch(
                              mode: _mode,
                              onChanged: (m) => setState(() => _mode = m),
                            ),
                            const SizedBox(height: 24),
                            _Steps(mode: _mode),
                            const Spacer(),
                            const SizedBox(height: 24),
                            PressScale(
                              child: FilledButton.icon(
                                onPressed: _picking
                                    ? null
                                    : () => _photo(camera: true),
                                icon: const Icon(Icons.photo_camera_outlined),
                                label: const Text('Scan receipt'),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              alignment: WrapAlignment.spaceEvenly,
                              children: [
                                TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: _picking
                                      ? null
                                      : () => _photo(camera: false),
                                  child: const Text('Choose a photo'),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(48, 48),
                                  ),
                                  onPressed: _picking ? null : _type,
                                  child: const Text('Type it in'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// By item or evenly, as two halves of one pill.
class _ModeSwitch extends StatelessWidget {
  const _ModeSwitch({required this.mode, required this.onChanged});

  final SplitMode mode;
  final ValueChanged<SplitMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge
        ?.copyWith(fontWeight: FontWeight.w600);
    Widget half(SplitMode value, String label) {
      final on = mode == value;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          inMutuallyExclusiveGroup: true,
          child: Material(
            color: on ? NightColors.rule : Colors.transparent,
            shape: const StadiumBorder(),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: () {
                if (on) return;
                HapticFeedback.selectionClick();
                onChanged(value);
              },
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Center(
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: style?.copyWith(
                      color: on ? Colors.white : AppColors.inkSoft,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const ShapeDecoration(
        color: NightColors.card,
        shape: StadiumBorder(),
      ),
      child: Row(
        children: [
          half(SplitMode.byItem, 'By item'),
          const SizedBox(width: 4),
          half(SplitMode.even, 'Evenly'),
        ],
      ),
    );
  }
}

/// What happens next, in three lines.
class _Steps extends StatelessWidget {
  const _Steps({required this.mode});

  final SplitMode mode;

  @override
  Widget build(BuildContext context) {
    final steps = mode == SplitMode.byItem
        ? const [
            (
              'Snap the receipt',
              'Items, tax and tip fill in. You check them first.',
            ),
            (
              'Say who had what',
              'Shared items split between the people on them.',
            ),
            (
              'Share the totals',
              'Send everyone one picture. Log your share if you like.',
            ),
          ]
        : const [
            ('Snap the receipt', 'The bill fills in. Or type the total.'),
            ('Pick the tip and how many', 'Everyone pays the same.'),
            (
              'Share the totals',
              'Send everyone one picture. Log your share if you like.',
            ),
          ];
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: NightColors.card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          for (final (i, (title, line)) in steps.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: i == steps.length - 1
                    ? null
                    : const Border(bottom: BorderSide(color: NightColors.rule)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(
                        color: NightColors.rule,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: text.labelMedium?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(line, style: text.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
