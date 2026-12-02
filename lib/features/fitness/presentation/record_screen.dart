import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../data/fitness_providers.dart';
import '../domain/fitness.dart';
import 'fitness_widgets.dart';

/// Starts a workout: type a new name, or pick a past one to repeat. Typing
/// filters the past ones.
class RecordScreen extends ConsumerStatefulWidget {
  const RecordScreen({super.key});

  @override
  ConsumerState<RecordScreen> createState() => _RecordScreenState();
}

class _RecordScreenState extends ConsumerState<RecordScreen> {
  final _name = TextEditingController();

  @override
  void initState() {
    super.initState();
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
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
    final typed = _name.text.trim();
    final key = typed.toLowerCase();
    final past = log.pastByName();
    final exact = typed.isEmpty ? null : log.lastNamed(typed);
    final shown = [
      for (final w in past)
        if (w != exact && w.name.toLowerCase().contains(key)) w,
    ];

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
                    const SizedBox(height: 4),
                    for (final w in shown)
                      _Row(
                        title: w.name,
                        subtitle: _summary(w),
                        trailing: 'Repeat',
                        onTap: () => _repeat(w, log),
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

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.onTap,
    this.subtitle,
    this.lead,
    this.trailing,
    this.strong = false,
  });

  final String title;
  final String? subtitle, trailing;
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
            if (trailing case final t?) ...[
              const SizedBox(width: 12),
              Text(
                t,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: AppColors.inkSoft,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
