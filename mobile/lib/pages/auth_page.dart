import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../auth/session.dart';
import '../theme/tokens.dart';
import '../ui/backdrop.dart';
import '../ui/glass.dart';
import '../ui/mark.dart';

String errorText(Object e) =>
    e is ApiError ? e.message : 'Could not reach AskMedi. Check your connection and try again.';

/// Sign in and create account on one screen, switched by a liquid segmented control.
class AuthPage extends StatefulWidget {
  const AuthPage({super.key, required this.session});
  final Session session;

  @override
  State<AuthPage> createState() => _AuthPageState();
}

class _AuthPageState extends State<AuthPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _adult = false;
  bool _accept = false;
  bool _busy = false;
  bool _hidden = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.session.notice;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (_register && !(_adult && _accept)) {
      setState(() => _error = 'Please confirm both boxes to continue.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_register) {
        await widget.session.register(_email.text, _password.text);
      } else {
        await widget.session.signIn(_email.text, _password.text);
      }
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => _ForgotDialog(session: widget.session, email: _email.text),
    );
    if (sent == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('If that email has an account, a reset link is on its way.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: LiquidBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Row(
                      children: [
                        Mark(size: 36),
                        SizedBox(width: 10),
                        Text(
                          'AskMedi',
                          style: TextStyle(
                            fontFamily: Faces.display,
                            fontWeight: FontWeight.w800,
                            fontSize: TypeScale.title,
                            color: Palette.signal,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 40),
                    Text(
                      _register ? 'Create your account' : 'Welcome back',
                      style: text.headlineMedium,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _register
                          ? 'Free. Your conversations stay private to you.'
                          : 'Sign in to continue your conversations.',
                      style: text.bodyLarge?.copyWith(color: Palette.muted),
                    ),
                    const SizedBox(height: 28),
                    Glass(
                      strong: true,
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _form,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              LiquidSegments(
                                labels: const ['Sign in', 'Create account'],
                                index: _register ? 1 : 0,
                                onChanged: (i) => setState(() {
                                  _register = i == 1;
                                  _error = null;
                                }),
                              ),
                              const SizedBox(height: 20),
                              TextFormField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                textInputAction: TextInputAction.next,
                                decoration: const InputDecoration(labelText: 'Email'),
                                validator: (v) => (v ?? '').contains('@') ? null : 'Enter your email address.',
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _password,
                                obscureText: _hidden,
                                autofillHints: [
                                  _register ? AutofillHints.newPassword : AutofillHints.password,
                                ],
                                textInputAction: TextInputAction.done,
                                onFieldSubmitted: (_) => _submit(),
                                decoration: InputDecoration(
                                  labelText: 'Password',
                                  helperText: _register ? 'At least 10 characters' : null,
                                  helperStyle: const TextStyle(color: Palette.faint),
                                  suffixIcon: IconButton(
                                    tooltip: _hidden ? 'Show password' : 'Hide password',
                                    icon: Icon(
                                      _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                      color: Palette.muted,
                                    ),
                                    onPressed: () => setState(() => _hidden = !_hidden),
                                  ),
                                ),
                                validator: (v) {
                                  if ((v ?? '').isEmpty) return 'Enter your password.';
                                  if (_register && v!.length < 10) return 'Use at least 10 characters.';
                                  return null;
                                },
                              ),
                              if (_register) ...[
                                const SizedBox(height: 16),
                                ConsentBox(
                                  value: _adult,
                                  label: 'I am 18 or older.',
                                  onChanged: (v) => setState(() => _adult = v),
                                ),
                                ConsentBox(
                                  value: _accept,
                                  label:
                                      'I understand AskMedi gives general information only, not medical advice, diagnosis or prescriptions.',
                                  onChanged: (v) => setState(() => _accept = v),
                                ),
                              ],
                              if (_error != null) ...[
                                const SizedBox(height: 14),
                                ErrorNote(_error!),
                              ],
                              const SizedBox(height: 20),
                              PrimaryButton(
                                label: _register ? 'Create account' : 'Sign in',
                                busy: _busy,
                                onTap: _submit,
                              ),
                              if (!_register)
                                Align(
                                  child: TextButton(
                                    onPressed: _forgot,
                                    child: const Text('Forgot password?'),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'AskMedi gives general health information from cited sources. It is not medical advice. In an emergency, call your local emergency number.',
                      style: text.bodySmall?.copyWith(color: Palette.faint),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Two options on a glass track; a lighter glass thumb slides to the chosen one.
class LiquidSegments extends StatelessWidget {
  const LiquidSegments({
    super.key,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 48,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Palette.glassFill,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: Palette.line),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            alignment: Alignment(index == 0 ? -1 : 1, 0),
            duration: motion(context, Motion.short),
            curve: Curves.easeOutCubic,
            child: FractionallySizedBox(
              widthFactor: 1 / labels.length,
              heightFactor: 1,
              child: const CustomPaint(painter: GlassPainter(radius: Radii.pill, strong: true)),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Expanded(
                  child: Pressable(
                    radius: Radii.pill,
                    selected: i == index,
                    label: labels[i],
                    onTap: i == index ? () {} : () => onChanged(i),
                    child: Center(
                      child: Text(
                        labels[i],
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: TypeScale.small,
                          color: i == index ? Palette.fg : Palette.muted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class ConsentBox extends StatelessWidget {
  const ConsentBox({super.key, required this.value, required this.label, required this.onChanged});
  final bool value;
  final String label;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.chip),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    label,
                    style: const TextStyle(color: Palette.muted, fontSize: TypeScale.small, height: 1.4),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ErrorNote extends StatelessWidget {
  const ErrorNote(this.message, {super.key});
  final String message;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Palette.danger.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(Radii.control),
          border: Border.all(color: Palette.danger.withValues(alpha: 0.4)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.error_outline, size: 20, color: Palette.danger),
            const SizedBox(width: 10),
            Expanded(
              child: Text(message, style: const TextStyle(color: Palette.fg, fontSize: TypeScale.small)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ForgotDialog extends StatefulWidget {
  const _ForgotDialog({required this.session, required this.email});
  final Session session;
  final String email;

  @override
  State<_ForgotDialog> createState() => _ForgotDialogState();
}

class _ForgotDialogState extends State<_ForgotDialog> {
  late final _email = TextEditingController(text: widget.email);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_email.text.contains('@')) {
      setState(() => _error = 'Enter your email address.');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.session.api.requestPasswordReset(_email.text.trim());
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reset your password'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('We will email you a link to choose a new password.'),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorNote(_error!)],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send link')),
      ],
    );
  }
}
