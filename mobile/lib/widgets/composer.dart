import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';
import '../voice/device_model_store.dart';
import '../voice/device_recorder.dart';
import '../voice/dictation_controller.dart';
import '../voice/dictation_ports.dart';
import '../voice/dictation_state.dart';
import '../voice/transcript.dart';
import '../voice/voice_bar.dart';
import '../voice/voice_sheet.dart';

const maxQuestion = 1000;

/// The floating composer at the bottom: a text field and one round action that is "send"
/// while idle and "stop" while an answer streams, plus a mic that dictates into the field.
/// On the empty screen it is [big], like the web: a taller box with the field on top and a row
/// below that says answers are cited.
class Composer extends StatefulWidget {
  const Composer({
    super.key,
    required this.busy,
    required this.onSend,
    required this.onStop,
    this.big = false,
    this.recorder,
    this.store,
  });

  /// Voice typing parts. The phone's microphone and the on-device model unless a test passes fakes.
  final Recorder? recorder;
  final ModelStore? store;

  final bool busy;
  final bool big;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;

  @override
  State<Composer> createState() => ComposerState();
}

class ComposerState extends State<Composer> {
  final _text = TextEditingController();
  final focus = FocusNode();
  // Keeps the one field (and the keyboard) alive when the composer changes from big to small.
  final _field = GlobalKey();
  late final DictationController _voice;
  Timer? _errorTimer;
  Type _seen = Idle;

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
    _voice = DictationController(
      recorder: widget.recorder ?? DeviceRecorder(),
      store: widget.store ?? DeviceModelStore.instance,
      onTranscript: _insert,
    )..addListener(_onVoice);
  }

  @override
  void dispose() {
    _errorTimer?.cancel();
    _voice.dispose(); // also frees the native model
    _text.dispose();
    focus.dispose();
    super.dispose();
  }

  /// The spoken text goes after what is typed. It is never sent: the user reads it first.
  void _insert(String spoken) {
    final next = appendTranscript(_text.text, spoken, maxQuestion);
    _text.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) focus.requestFocus();
    });
  }

  void _onVoice() {
    final state = _voice.state;
    if (state.runtimeType != _seen) {
      _seen = state.runtimeType;
      if (state is Recording || state is Transcribing) HapticFeedback.lightImpact();
      if (state is NeedsModel) showVoiceConsent(context, _voice);
      _errorTimer?.cancel();
      if (state is DictationError) {
        _errorTimer = Timer(const Duration(seconds: 7), _voice.dismissError);
      }
    }
    setState(() {});
  }

  void _send() {
    final q = _text.text.trim();
    if (q.isEmpty || widget.busy) return;
    widget.onSend(q);
    _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final hasText = _text.text.trim().isNotEmpty;
    final near = _text.text.length > maxQuestion - 100;
    final field = TextField(
      key: _field,
      controller: _text,
      focusNode: focus,
      minLines: widget.big ? 2 : 1,
      maxLines: 5,
      textCapitalization: TextCapitalization.sentences,
      textInputAction: TextInputAction.send,
      onSubmitted: (_) => _send(),
      inputFormatters: [LengthLimitingTextInputFormatter(maxQuestion)],
      style: const TextStyle(color: Palette.fg, fontSize: TypeScale.body, height: 1.4),
      decoration: InputDecoration(
        hintText: 'Ask a health or medicine question',
        filled: false,
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        counterText: near ? '${_text.text.length} / $maxQuestion' : null,
        counterStyle: const TextStyle(color: Palette.faint, fontSize: TypeScale.caption),
      ),
    );
    final voice = _voice.state;
    final speaking = voice is Recording || voice is Transcribing;
    final problem = voice is DictationError ? voice.reason : null;
    final mic = widget.busy
        ? null
        : _MicButton(onTap: _voice.start);
    final action = _RoundAction(
      busy: widget.busy,
      enabled: widget.busy || hasText,
      onTap: widget.busy ? widget.onStop : _send,
    );

    final note = problem == null ? null : _VoiceProblem(reason: problem, onDismiss: _voice.dismissError);

    if (widget.big) {
      return Glass(
        strong: true,
        radius: Radii.panel,
        padding: speaking ? const EdgeInsets.all(8) : const EdgeInsets.fromLTRB(18, 6, 8, 8),
        child: speaking
            ? VoiceBar(controller: _voice)
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?note,
                  field,
                  const SizedBox(height: 4),
                  Row(children: [const _CitedChip(), const Spacer(), ?mic, const SizedBox(width: 4), action]),
                ],
              ),
      );
    }
    return Glass(
      strong: true,
      radius: 28,
      padding: speaking ? const EdgeInsets.all(4) : const EdgeInsets.fromLTRB(18, 4, 6, 4),
      child: speaking
          ? VoiceBar(controller: _voice)
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ?note,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: field),
                    ),
                    const SizedBox(width: 2),
                    if (mic != null) Padding(padding: const EdgeInsets.only(bottom: 2), child: mic),
                    const SizedBox(width: 4),
                    Padding(padding: const EdgeInsets.only(bottom: 2), child: action),
                  ],
                ),
              ],
            ),
    );
  }
}

/// A quiet reminder of the promise, under the field: every answer comes with its sources.
class _CitedChip extends StatelessWidget {
  const _CitedChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
      decoration: BoxDecoration(
        color: Palette.glassFillStrong,
        borderRadius: BorderRadius.circular(Radii.pill),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.verified_outlined, size: 16, color: Palette.signal),
          SizedBox(width: 6),
          Text(
            'Cited answers',
            style: TextStyle(color: Palette.muted, fontSize: TypeScale.caption, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({required this.busy, required this.enabled, required this.onTap});
  final bool busy;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: busy ? 'Stop answering' : 'Send',
      child: Pressable(
        radius: Radii.pill,
        label: busy ? 'Stop answering' : 'Send',
        // Disabled send stays fully opaque; its grey fill already says "not yet".
        onTap: enabled ? onTap : () {},
        child: AnimatedContainer(
          duration: motion(context, Motion.short),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: busy || !enabled ? Palette.glassFillStrong : Palette.signal,
          ),
          child: AnimatedSwitcher(
            duration: motion(context, Motion.short),
            child: Icon(
              busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
              key: ValueKey(busy),
              size: 22,
              color: busy ? Palette.fg : (enabled ? Palette.onSignal : Palette.faint),
            ),
          ),
        ),
      ),
    );
  }
}

class _MicButton extends StatelessWidget {
  const _MicButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Type with your voice',
      child: Pressable(
        radius: Radii.pill,
        label: 'Type with your voice',
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Palette.glassFillStrong),
          child: const Icon(Icons.mic_none_rounded, size: 22, color: Palette.fg),
        ),
      ),
    );
  }
}

/// Why voice typing did not produce text, in the composer, for a few seconds.
class _VoiceProblem extends StatelessWidget {
  const _VoiceProblem({required this.reason, required this.onDismiss});
  final DictationFailure reason;
  final VoidCallback onDismiss;

  String get _text => switch (reason) {
    DictationFailure.denied =>
      'Microphone access is off for AskMedi. Turn it on in your phone Settings, under Apps, AskMedi, Permissions.',
    DictationFailure.noSpeech => "Didn't catch that. Hold the phone closer and try again.",
    DictationFailure.model => 'Voice typing could not start. Try again, or type your question.',
  };

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 2, right: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(top: 2),
              child: Icon(Icons.info_outline_rounded, size: 18, color: Palette.danger),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_text, style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small, height: 1.4)),
            ),
            Pressable(
              radius: Radii.pill,
              label: 'Dismiss',
              onTap: onDismiss,
              child: const SizedBox(width: 48, height: 32, child: Icon(Icons.close_rounded, size: 18, color: Palette.muted)),
            ),
          ],
        ),
      ),
    );
  }
}
