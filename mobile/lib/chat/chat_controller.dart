import 'dart:async';

import 'package:flutter/foundation.dart';

import '../api/client.dart';
import '../api/models.dart';
import 'turns.dart';

/// The open conversation: its turns, the answer being streamed, and the actions on it.
class ChatController extends ChangeNotifier {
  ChatController(this.api);

  final ApiClient api;

  String? conversationId;
  String title = 'New chat';
  List<Turn> turns = const [];
  bool loading = false; // opening a saved conversation
  String? loadError;
  AnswerStream? _stream;
  int _seq = 0;

  bool get busy => _stream != null;
  bool get isEmpty => turns.isEmpty && !loading;

  /// Bumped whenever a conversation is created or changes, so the history tab can refresh.
  final changes = ValueNotifier<int>(0);

  void newChat() {
    stop();
    conversationId = null;
    title = 'New chat';
    turns = const [];
    loadError = null;
    loading = false;
    notifyListeners();
  }

  Future<void> open(String id) async {
    stop();
    conversationId = id;
    turns = const [];
    loading = true;
    loadError = null;
    notifyListeners();
    try {
      final (conv, messages) = await api.getConversation(id);
      if (conversationId != id) return; // another chat was opened meanwhile
      title = conv.title;
      turns = turnsFromMessages(messages);
    } catch (e) {
      loadError = e is ApiError ? e.message : 'Could not open this conversation.';
    } finally {
      if (conversationId == id) {
        loading = false;
        notifyListeners();
      }
    }
  }

  Future<void> send(String text) async {
    final q = text.trim();
    if (q.isEmpty || busy) return;
    await _run(userText: q, start: (id) => api.ask(id, question: q));
  }

  /// Answer one medicine-check question. [labels] are shown as the user's bubble.
  Future<void> answerTriage(int step, List<String> choices, List<String> labels) async {
    if (busy) return;
    await _run(
      userText: labels.join(', '),
      start: (id) => api.ask(id, triage: (step, choices)),
    );
  }

  Future<void> _run({
    required String userText,
    required AnswerStream Function(String id) start,
  }) async {
    final user = userTurn('u${_seq++}', userText);
    final key = 'a${_seq++}';
    turns = [...turns, user, pendingAssistant(key)];
    if (title == 'New chat') title = _titleFrom(userText);
    notifyListeners();

    AnswerStream? stream;
    // stop() clears _stream before closing the connection, so a mismatch means the user stopped it.
    bool stoppedByUser() => stream != null && !identical(_stream, stream);

    try {
      if (conversationId == null) {
        final conv = await api.createConversation();
        conversationId = conv.id;
      }
      stream = start(conversationId!);
      _stream = stream;
      notifyListeners();
      await for (final ev in stream.events) {
        _update(key, (t) => applyEvent(t, ev));
      }
      // Closing the connection can end the stream quietly instead of with an error.
      final stopped = stoppedByUser();
      _update(
        key,
        (t) => t.streaming
            ? t.copyWith(status: stopped ? 'aborted' : 'complete', clearStage: true)
            : t,
      );
    } catch (e) {
      final stopped = stoppedByUser();
      _update(
        key,
        (t) => stopped
            ? t.copyWith(status: 'aborted', clearStage: true)
            : t.copyWith(
                status: 'error',
                clearStage: true,
                text: e is ApiError
                    ? e.message
                    : e is TimeoutException
                    ? 'The server took too long to answer. Please try again.'
                    : 'Could not reach AskMedi. Check your connection and try again.',
              ),
      );
    } finally {
      if (identical(_stream, stream)) _stream = null;
      notifyListeners();
      changes.value++;
    }
  }

  void stop() {
    final s = _stream;
    _stream = null;
    s?.cancel();
  }

  Future<void> rate(Turn turn, int rating) async {
    final id = turn.messageId;
    if (id == null || turn.rating == rating) return;
    _update(turn.key, (t) => t.copyWith(rating: rating));
    try {
      await api.sendFeedback(id, rating);
    } catch (_) {
      // Feedback is best effort; the thumbs stay set locally.
    }
  }

  void _update(String key, Turn Function(Turn) f) {
    turns = [for (final t in turns) t.key == key ? f(t) : t];
    notifyListeners();
  }

  static String _titleFrom(String text) {
    final one = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return one.length <= 40 ? one : '${one.substring(0, 39)}…';
  }

  @override
  void dispose() {
    stop();
    changes.dispose();
    super.dispose();
  }
}
