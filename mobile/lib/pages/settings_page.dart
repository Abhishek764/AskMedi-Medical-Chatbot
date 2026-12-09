import 'package:material_ui/material_ui.dart';

import '../api/client.dart' show apiBase;
import '../update/app_update.dart' show appVersion;
import '../auth/session.dart';
import '../theme/tokens.dart';
import '../ui/backdrop.dart';
import '../ui/glass.dart';
import 'auth_page.dart' show ErrorNote, errorText;

/// Account, the medical disclaimer, sign out and account deletion.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.session});
  final Session session;

  Future<void> _signOut(BuildContext context) async {
    Navigator.of(context).popUntil((r) => r.isFirst);
    await session.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final user = session.user;
    final pad = MediaQuery.paddingOf(context);
    return Scaffold(
      body: LiquidBackdrop(
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, pad.top + 12, 16, pad.bottom + 24),
          children: [
            Row(
              children: [
                GlassIconButton(
                  icon: Icons.arrow_back_rounded,
                  label: 'Back',
                  onTap: () => Navigator.pop(context),
                ),
                const SizedBox(width: 14),
                Semantics(header: true, child: Text('Settings', style: text.titleLarge)),
              ],
            ),
            const SizedBox(height: 20),
            _Section(
              title: 'Account',
              children: [
                _Fact(label: 'Email', value: user?.email ?? ''),
                _Fact(label: 'Email verified', value: (user?.emailVerified ?? false) ? 'Yes' : 'Not yet'),
                const SizedBox(height: 8),
                SecondaryButton(
                  label: 'Sign out',
                  icon: Icons.logout_rounded,
                  onTap: () => _signOut(context),
                ),
              ],
            ),
            const SizedBox(height: 14),
            const _Section(
              title: 'About AskMedi',
              children: [
                Text(
                  'AskMedi gives general health information from cited sources: MedlinePlus, US FDA drug labels and reviews on PubMed Central. It is not medical advice, a diagnosis or a prescription.',
                  style: TextStyle(color: Palette.muted, height: 1.5),
                ),
                SizedBox(height: 10),
                Text(
                  'In an emergency, call your local emergency number. In India, dial 112.',
                  style: TextStyle(color: Palette.fg, fontWeight: FontWeight.w600, height: 1.5),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _Section(
              title: 'Delete account',
              danger: true,
              children: [
                const Text(
                  'Permanently deletes your account and all conversations. This cannot be undone.',
                  style: TextStyle(color: Palette.muted, height: 1.5),
                ),
                const SizedBox(height: 12),
                PrimaryButton(
                  label: 'Delete my account',
                  danger: true,
                  onTap: () => showDialog<void>(
                    context: context,
                    builder: (_) => _DeleteDialog(session: session),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Text(
              'AskMedi $appVersion · Server: $apiBase',
              textAlign: TextAlign.center,
              style: text.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.danger = false});
  final String title;
  final List<Widget> children;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    return Glass(
      strong: true,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: TextStyle(
              color: danger ? Palette.danger : Palette.fg,
              fontSize: TypeScale.lead,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: Palette.muted)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Palette.fg),
            ),
          ),
        ],
      ),
    );
  }
}

class _DeleteDialog extends StatefulWidget {
  const _DeleteDialog({required this.session});
  final Session session;

  @override
  State<_DeleteDialog> createState() => _DeleteDialogState();
}

class _DeleteDialogState extends State<_DeleteDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password to confirm.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final password = _password.text;
    _password.clear(); // don't keep it in the field after it has been sent
    try {
      await widget.session.deleteAccount(password);
      nav.popUntil((r) => r.isFirst);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Every conversation goes with it. Confirm with your password.'),
          const SizedBox(height: 14),
          TextField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Password'),
          ),
          if (_error != null) ...[const SizedBox(height: 12), ErrorNote(_error!)],
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Palette.danger),
          onPressed: _busy ? null : _delete,
          child: Text(_busy ? 'Deleting…' : 'Delete account'),
        ),
      ],
    );
  }
}
