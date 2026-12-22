import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/data/supabase_auth_repository.dart';
import '../data/ask_providers.dart';
import '../data/finance_providers.dart';
import '../domain/ask.dart';
import '../domain/ask_repository.dart';

class AskTurn {
  const AskTurn(this.question, {this.answer, this.expanded = false});

  final String question;
  final AskAnswer? answer;

  final bool expanded;
}

class AskChatState {
  const AskChatState({
    this.turns = const [],
    this.open = false,
    this.error,
    this.deleted = const {},
    this.opened = const {},
  });

  final List<AskTurn> turns;

  final bool open;

  final AskError? error;

  final Set<String> deleted;

  /// Entries opened from the chat, which may have been edited there.
  final Set<String> opened;

  bool get sending => turns.isNotEmpty && turns.last.answer == null;

  AskChatState copyWith({
    List<AskTurn>? turns,
    bool? open,
    AskError? Function()? error,
    Set<String>? deleted,
    Set<String>? opened,
  }) => AskChatState(
    turns: turns ?? this.turns,
    open: open ?? this.open,
    error: error == null ? this.error : error(),
    deleted: deleted ?? this.deleted,
    opened: opened ?? this.opened,
  );
}

/// The conversation, kept in memory only and dropped with the account.
final askChatProvider = NotifierProvider<AskChat, AskChatState>(AskChat.new);

class AskChat extends Notifier<AskChatState> {
  /// Counts conversations, so a late answer can't land in the next one.
  int _conversation = 0;

  @override
  AskChatState build() {
    final auth = ref.watch(authRepositoryProvider);
    var account = auth.currentEmail;
    // Supabase also emits on token refreshes, so compare who is signed in.
    final changes = auth.signedInChanges.listen((_) {
      if (auth.currentEmail == account) return;
      account = auth.currentEmail;
      _clear();
    }, onError: (_) {});
    ref.onDispose(changes.cancel);
    return const AskChatState();
  }

  void _clear() {
    _conversation++;
    state = const AskChatState();
  }

  /// Returns why there's no answer, or null when there is
  /// one or the conversation has since been dropped.
  Future<AskError?> send(String question) async {
    if (state.sending) return null;
    final conversation = _conversation;
    final before = state.turns;
    state = state.copyWith(
      turns: [...before, AskTurn(question)],
      open: true,
      error: () => null,
    );
    try {
      final answer = await ref
          .read(askRepositoryProvider)
          .ask(
            question,
            today: ref.read(todayProvider),
            history: [
              for (final t in before)
                AskExchange(question: t.question, answer: t.answer!.text),
            ],
          );
      if (conversation != _conversation) return null;
      state = state.copyWith(
        turns: [
          ...before,
          AskTurn(question, answer: answer),
        ],
      );
      return null;
    } catch (e) {
      if (conversation != _conversation) return null;
      final error = e is AskFailure ? e.error : AskError.failed;
      if (error == AskError.accessOff) {
        _clear();
        ref.invalidate(askAccessProvider);
      } else {
        state = state.copyWith(turns: before, error: () => error);
      }
      return error;
    }
  }

  void show() => state = state.copyWith(open: true);

  void close() => state = state.copyWith(open: false);

  void toggleExpanded(int index) {
    final turns = [...state.turns];
    final t = turns[index];
    turns[index] = AskTurn(t.question, answer: t.answer, expanded: !t.expanded);
    state = state.copyWith(turns: turns);
  }

  void markOpened(String id) =>
      state = state.copyWith(opened: {...state.opened, id});

  void hide(String id) =>
      state = state.copyWith(deleted: {...state.deleted, id});

  void unhide(String id) =>
      state = state.copyWith(deleted: {...state.deleted}..remove(id));
}
