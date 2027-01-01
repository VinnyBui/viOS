import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/motion.dart';
import '../../../core/widgets/press_in.dart';
import '../../../core/widgets/press_scale.dart';
import '../../../core/widgets/settings_sheet.dart';
import '../../../core/widgets/skeleton.dart';
import '../../finance/domain/money.dart';
import '../../../core/widgets/lit_tabs.dart';
import '../../../core/widgets/module_title.dart';
import '../data/split_group_providers.dart';
import '../domain/split_draft.dart';
import '../domain/split_group.dart';
import '../domain/split_group_repository.dart';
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

Future<Uint8List?> pickReceipt(
  BuildContext context,
  WidgetRef ref, {
  required bool camera,
}) async {
  try {
    return await ref.read(receiptPhotoProvider)(camera);
  } on PlatformException {
    if (context.mounted) {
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
    }
    return null;
  }
}

class SplitTabScreen extends ConsumerStatefulWidget {
  const SplitTabScreen({super.key});

  @override
  ConsumerState<SplitTabScreen> createState() => _SplitTabScreenState();
}

class _SplitTabScreenState extends ConsumerState<SplitTabScreen> {
  var _picking = false;
  var _settled = false;

  Future<void> _photo({required bool camera}) async {
    if (_picking) return;
    setState(() => _picking = true);
    final bytes = await pickReceipt(context, ref, camera: camera);
    if (!mounted) return;
    setState(() => _picking = false);
    if (bytes == null) return;
    // A bill from here belongs to no group.
    ref.read(billTargetProvider.notifier).choose(null);
    // Not awaited: the receipt is read while the next screen is filled in.
    ref.read(splitProvider.notifier).startScan(SplitMode.byItem, bytes);
    context.push(Routes.splitPeople);
  }

  void _type() {
    ref.read(billTargetProvider.notifier).choose(null);
    ref.read(splitProvider.notifier).start(SplitMode.byItem);
    context.push(Routes.splitPeople);
  }

  void _addBill() {
    showSettingsSheet<void>(
      context,
      title: 'Add a bill',
      builder: (sheet) {
        void pick(VoidCallback action) {
          Navigator.of(sheet).pop();
          action();
        }

        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _AddRow(
                icon: Icons.photo_camera_outlined,
                title: 'Scan receipt',
                note: 'Use the camera',
                onTap: () => pick(() => _photo(camera: true)),
              ),
              _AddRow(
                icon: Icons.photo_outlined,
                title: 'Choose a photo',
                note: 'From your gallery',
                onTap: () => pick(() => _photo(camera: false)),
              ),
              _AddRow(
                icon: Icons.edit_outlined,
                title: 'Type it in',
                note: 'Add the items yourself',
                last: true,
                onTap: () => pick(_type),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        floatingActionButton: PressScale(
          child: FloatingActionButton(
            heroTag: null,
            tooltip: 'Add a bill',
            onPressed: _picking ? null : _addBill,
            child: const Icon(Icons.add, size: 28),
          ),
        ),
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 88),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Lines the menu button up with Home's, 16 in.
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
                        const SizedBox(height: 8),
                        LitTabs(
                          labels: const ['Open', 'Settled'],
                          selected: _settled ? 1 : 0,
                          onChanged: (i) => setState(() => _settled = i == 1),
                          style: theme.textTheme.labelLarge!.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _FadeOnSwitch(
                          value: _settled,
                          child: _Groups(settled: _settled),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AddRow extends StatelessWidget {
  const _AddRow({
    required this.icon,
    required this.title,
    required this.note,
    required this.onTap,
    this.last = false,
  });

  final IconData icon;
  final String title;
  final String note;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: title,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          margin: const EdgeInsets.symmetric(horizontal: 24),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            border: last
                ? null
                : const Border(bottom: BorderSide(color: NightColors.rule)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: NightColors.rule,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 22, color: AppColors.ink),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: text.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                        color: AppColors.ink,
                      ),
                    ),
                    Text(
                      note,
                      style: text.bodySmall?.copyWith(color: AppColors.inkSoft),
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

/// The old list goes at once, so two lists never overlap.
class _FadeOnSwitch extends StatelessWidget {
  const _FadeOnSwitch({required this.value, required this.child});

  final bool value;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return AnimatedSwitcher(
      duration: Motion.medium,
      reverseDuration: Duration.zero,
      switchInCurve: Motion.easeOut,
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.topCenter,
        children: [...previous, ?current],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: reduced
            ? child
            : AnimatedBuilder(
                animation: animation,
                builder: (context, child) => Transform.translate(
                  offset: Offset(0, 6 * (1 - animation.value)),
                  child: child,
                ),
                child: child,
              ),
      ),
      child: KeyedSubtree(key: ValueKey(value), child: child),
    );
  }
}

class _Groups extends ConsumerWidget {
  const _Groups({required this.settled});

  final bool settled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final groups = ref.watch(splitGroupsProvider);
    final deleting = ref.watch(deletingGroupsProvider);
    void retry() => ref.invalidate(splitGroupsProvider);

    final Widget body;
    if (groups.value case final list?) {
      final shown = [
        for (final g in list)
          if (g.settled == settled && !deleting.contains(g.id)) g,
      ];
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final g in shown) _GroupRow(key: ValueKey(g.id), group: g),
          if (settled && shown.isEmpty)
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Nothing settled yet.', style: text.bodyMedium),
            ),
          if (!settled)
            InkWell(
              onTap: () => context.push(Routes.splitGroupNew),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Icon(Icons.add, color: AppColors.ink),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'New group',
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    } else if (groups.hasError) {
      final error = groups.error;
      body = Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              error is SplitGroupFailure
                  ? error.message
                  : "Couldn't load your groups. Try again.",
              style: text.bodyMedium?.copyWith(color: AppColors.seal),
            ),
            TextButton(onPressed: retry, child: const Text('Try again')),
          ],
        ),
      );
    } else {
      body = Skeleton(
        label: 'Loading your groups',
        onRetry: retry,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (name, sub, amount) in const [
              (112.0, 132.0, 64.0),
              (88.0, 104.0, 56.0),
            ])
              Container(
                constraints: const BoxConstraints(minHeight: 64),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: NightColors.rule)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SkeletonText(
                            style: text.bodyLarge,
                            width: name,
                            color: NightColors.rule,
                          ),
                          const SizedBox(height: 2),
                          SkeletonText(
                            style: text.bodySmall,
                            width: sub,
                            color: NightColors.rule,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        SkeletonText(
                          style: text.titleMedium,
                          width: amount,
                          alignment: AlignmentDirectional.centerEnd,
                          color: NightColors.rule,
                        ),
                        SkeletonText(
                          style: text.bodySmall,
                          width: 40,
                          alignment: AlignmentDirectional.centerEnd,
                          color: NightColors.rule,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            // Where "New group" will be.
            const SizedBox(height: 52),
          ],
        ),
      );
    }

    return Material(
      color: NightColors.card,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: body,
    );
  }
}

class _GroupRow extends ConsumerWidget {
  const _GroupRow({super.key, required this.group});

  final SplitGroup group;

  /// Takes the row away and offers Undo, as a deleted transaction does. The
  /// group is only deleted once Undo has passed, so undoing restores nothing
  /// and closing the app in time keeps it. Back if the delete fails.
  void _delete(BuildContext context, WidgetRef ref) {
    // The row goes now, so nothing past here leans on it.
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final repository = ref.read(splitGroupRepositoryProvider);
    final deleting = ref.read(deletingGroupsProvider.notifier);
    final id = group.id;
    deleting.add(id);
    messenger.hideCurrentSnackBar();
    final bar = messenger.showSnackBar(
      SnackBar(
        content: Text('${group.name} deleted'),
        duration: Motion.undo,
        // Screen reader users get as long as they need to reach Undo.
        persist: false,
        action: SnackBarAction(label: 'Undo', onPressed: () {}),
      ),
    );
    bar.closed.then((reason) async {
      if (reason == SnackBarClosedReason.action) {
        deleting.remove(id);
        return;
      }
      try {
        await repository.deleteGroup(id);
        container.invalidate(splitGroupsProvider);
      } on SplitGroupFailure catch (e) {
        deleting.remove(id);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(e.message)));
      }
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void edit() => context.push(Routes.splitGroupEdit(group.id));
    final text = Theme.of(context).textTheme;
    final balance = group.myBalanceCents;
    final bills = group.bills.length;
    final people = group.people.length;
    final subtitle =
        '$bills ${bills == 1 ? 'bill' : 'bills'} · '
        '$people ${people == 1 ? 'person' : 'people'}';
    final amount = formatMoney(
      group.settled ? group.billsCents : balance.abs(),
    );
    final word = group.settled
        ? 'in all'
        : balance > 0
        ? 'owed to you'
        : balance < 0
        ? 'you owe'
        : 'even';
    // As on Home: right opens the group's edit screen and the row springs
    // back, left deletes. A settled group is read-only, so it only deletes.
    // Screen readers get these as actions, since they can't swipe the row.
    return Dismissible(
      key: ValueKey(group.id),
      direction: group.settled
          ? DismissDirection.endToStart
          : DismissDirection.horizontal,
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          edit();
          return false;
        }
        return true;
      },
      // A buzz as the drag passes the point where letting go acts.
      onUpdate: (details) {
        if (details.reached && !details.previousReached) {
          HapticFeedback.mediumImpact();
        }
      },
      onDismissed: (_) => _delete(context, ref),
      background: const EditTile(),
      secondaryBackground: const DeleteTile(),
      child: Semantics(
        button: true,
        label: '${group.name}, $subtitle, $amount $word',
        excludeSemantics: true,
        customSemanticsActions: {
          if (!group.settled) const CustomSemanticsAction(label: 'Edit'): edit,
          const CustomSemanticsAction(label: 'Delete'): () =>
              _delete(context, ref),
        },
        // Opaque, so the tiles only show once the row moves.
        child: Material(
          color: NightColors.card,
          child: InkWell(
            onTap: () => context.push(Routes.splitGroup(group.id)),
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: NightColors.rule)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.name,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(subtitle, style: text.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        amount,
                        style: text.titleMedium?.copyWith(
                          color: !group.settled && balance > 0
                              ? AppColors.teal
                              : null,
                        ),
                      ),
                      Text(word, style: text.bodySmall),
                    ],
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
