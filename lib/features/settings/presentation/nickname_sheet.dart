import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/settings_sheet.dart';
import '../../auth/data/supabase_auth_repository.dart';
import '../../auth/domain/auth_repository.dart';

const _maxLength = 40;

/// Edits the nickname. Closes itself once the save has gone through.
Future<void> showNicknameSheet(BuildContext context) => showSettingsSheet<void>(
  context,
  title: 'Nickname',
  builder: (_) => const _NicknameForm(),
);

class _NicknameForm extends ConsumerStatefulWidget {
  const _NicknameForm();

  @override
  ConsumerState<_NicknameForm> createState() => _NicknameFormState();
}

class _NicknameFormState extends ConsumerState<_NicknameForm> {
  late final _controller = TextEditingController(
    text: ref.read(displayNameProvider) ?? '',
  );
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(displayNameProvider.notifier).save(_controller.text);
      if (mounted) Navigator.of(context).pop();
    } on AuthFailure catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = "Couldn't save. Try again.");
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const top = BorderRadius.vertical(top: Radius.circular(14));
    InputBorder line(Color color, [double width = 1]) => UnderlineInputBorder(
      borderRadius: top,
      borderSide: BorderSide(color: color, width: width),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: TextField(
            controller: _controller,
            autofocus: true,
            readOnly: _saving,
            maxLength: _maxLength,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _save(),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            cursorColor: AppColors.outline,
            style: theme.textTheme.bodyLarge,
            buildCounter:
                (_, {required currentLength, required isFocused, maxLength}) =>
                    currentLength >= _maxLength - 8
                    ? Text(
                        '$currentLength/$_maxLength',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.inkSoft,
                        ),
                      )
                    : null,
            decoration: InputDecoration(
              labelText: 'Nickname',
              labelStyle: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.inkSoft,
              ),
              floatingLabelStyle: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.inkSoft,
              ),
              floatingLabelBehavior: FloatingLabelBehavior.always,
              filled: true,
              fillColor: NightColors.rule,
              contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              errorText: _error,
              border: line(AppColors.inkMuted),
              enabledBorder: line(AppColors.inkMuted),
              disabledBorder: line(AppColors.inkMuted),
              focusedBorder: line(AppColors.outline, 2),
              errorBorder: line(AppColors.seal),
              focusedErrorBorder: line(AppColors.seal, 2),
            ),
          ),
        ),
        const SizedBox(height: 20),
        SettingsSheetPrimary(label: 'Save', saving: _saving, onPressed: _save),
        SettingsSheetSecondary(
          label: 'Cancel',
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
