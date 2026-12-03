import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import '../ui/glass.dart';

const maxQuestion = 1000;

/// The floating glass pill at the bottom: a text field and one round action that is
/// "send" while idle and "stop" while an answer streams.
class Composer extends StatefulWidget {
  const Composer({super.key, required this.busy, required this.onSend, required this.onStop});

  final bool busy;
  final ValueChanged<String> onSend;
  final VoidCallback onStop;

  @override
  State<Composer> createState() => ComposerState();
}

class ComposerState extends State<Composer> {
  final _text = TextEditingController();
  final focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _text.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    focus.dispose();
    super.dispose();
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
    return Glass(
      strong: true,
      radius: 28,
      padding: const EdgeInsets.fromLTRB(18, 4, 6, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: TextField(
                controller: _text,
                focusNode: focus,
                minLines: 1,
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
              ),
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: _RoundAction(
              busy: widget.busy,
              enabled: widget.busy || hasText,
              onTap: widget.busy ? widget.onStop : _send,
            ),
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
        // Disabled send stays fully opaque; its glass look already says "not yet".
        onTap: enabled ? onTap : () {},
        child: AnimatedContainer(
          duration: motion(context, Motion.short),
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: busy || !enabled ? Palette.glassFillStrong : Palette.signal,
            border: busy || !enabled ? Border.all(color: Palette.glassEdge) : null,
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
