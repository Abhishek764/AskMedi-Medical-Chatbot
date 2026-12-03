import 'package:material_ui/material_ui.dart';

import '../auth/session.dart';
import '../theme/tokens.dart';
import '../ui/backdrop.dart';
import '../ui/glass.dart';
import 'auth_page.dart';

/// Shown once to accounts created before the disclaimer existed, or after the terms change.
class ConsentPage extends StatefulWidget {
  const ConsentPage({super.key, required this.session});
  final Session session;

  @override
  State<ConsentPage> createState() => _ConsentPageState();
}

class _ConsentPageState extends State<ConsentPage> {
  bool _adult = false;
  bool _accept = false;
  bool _busy = false;
  String? _error;

  Future<void> _continue() async {
    if (!(_adult && _accept)) {
      setState(() => _error = 'Please confirm both boxes to continue.');
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.session.acceptConsent();
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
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
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Glass(
                  strong: true,
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Before you continue', style: text.titleLarge),
                      const SizedBox(height: 8),
                      Text(
                        'AskMedi answers from cited sources, but it cannot examine you. Please confirm:',
                        style: text.bodyLarge?.copyWith(color: Palette.muted),
                      ),
                      const SizedBox(height: 12),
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
                      if (_error != null) ...[const SizedBox(height: 12), ErrorNote(_error!)],
                      const SizedBox(height: 20),
                      PrimaryButton(label: 'Continue', busy: _busy, onTap: _continue),
                      TextButton(
                        onPressed: widget.session.signOut,
                        child: const Text('Sign out'),
                      ),
                    ],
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
