import 'package:material_ui/material_ui.dart';

import '../api/client.dart' show apiBase;
import '../update/app_update.dart' show appVersion;
import '../auth/session.dart';
import '../theme/tokens.dart';
import '../ui/backdrop.dart';
import '../ui/glass.dart';
import '../voice/device_model_store.dart';
import '../voice/dictation_ports.dart';
import '../voice/voice_sheet.dart' show megabytes;
import 'auth_page.dart' show ErrorNote, errorText;

/// Account, the medical disclaimer, sign out and account deletion.
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.session, this.voiceModel});
  final Session session;

  /// The speech model behind voice typing. The shared on-device one unless a test passes another.
  final ModelStore? voiceModel;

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
            _VoiceModelSection(store: voiceModel ?? DeviceModelStore.instance),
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
              'AskMedi $appVersion Â· Server: $apiBase',
              textAlign: TextAlign.center,
              style: text.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}

/// The speech model for voice typing: what it takes on the phone, and a way to remove it.
class _VoiceModelSection extends StatefulWidget {
  const _VoiceModelSection({required this.store});
  final ModelStore store;

  @override
  State<_VoiceModelSection> createState() => _VoiceModelSectionState();
}

class _VoiceModelSectionState extends State<_VoiceModelSection> {
  bool? _installed; // null while checking
  bool _removing = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final here = await widget.store.isInstalled();
    if (mounted) setState(() => _installed = here);
  }

  Future<void> _remove() async {
    setState(() => _removing = true);
    await widget.store.remove();
    if (mounted) {
      setState(() => _removing = false);
      await _check();
    }
  }

  @override
  Widget build(BuildContext context) {
    final installed = _installed ?? false;
    return _Section(
      title: 'Voice typing model',
      children: [
        Text(
          installed
              ? 'Speech is turned into text on this phone using a ${megabytes(widget.store.downloadBytes)} model. Your voice never leaves it.'
              : 'Not downloaded. Tap the mic in the chat box to set up voice typing. It is a one-time ${megabytes(widget.store.downloadBytes)} download.',
          style: const TextStyle(color: Palette.muted, height: 1.5),
        ),
        if (installed) ...[
          const SizedBox(height: 12),
          SecondaryButton(
            label: _removing ? 'Removing…' : 'Remove (${megabytes(widget.store.downloadBytes)})',
            icon: Icons.delete_outline_rounded,
            onTap: _removing ? null : _remove,
          ),
        ],
      ],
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
          child: Text(_busy ? 'Deletingâ€¦' : 'Delete account'),
        ),
      ],
    );
  }
}
