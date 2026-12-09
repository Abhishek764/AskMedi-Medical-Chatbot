import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import '../auth/session.dart';
import '../chat/chat_controller.dart';
import '../theme/tokens.dart';
import '../ui/glass.dart';
import 'auth_page.dart' show errorText;
import 'settings_page.dart';
import 'transitions.dart';

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];

String whenLabel(DateTime at, DateTime now) {
  final local = at.toLocal();
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff <= 0) return 'Today';
  if (diff == 1) return 'Yesterday';
  if (diff < 7) return _days[local.weekday - 1];
  final base = '${local.day} ${_months[local.month - 1]}';
  return local.year == now.year ? base : '$base ${local.year}';
}

/// Your chats: a glass panel that slides in from the left over the open conversation.
/// Returns the id of the chat to open, or null.
class HistoryPage extends StatefulWidget {
  const HistoryPage({super.key, required this.session, required this.chat});
  final Session session;
  final ChatController chat;

  @override
  State<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends State<HistoryPage> {
  List<Conversation>? _items;
  String? _error;
  final _pendingDelete = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await widget.session.api.listConversations();
      if (mounted) setState(() => _items = items);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    }
  }

  /// Hide the chat now; delete it on the server only if Undo is not tapped.
  void _remove(Conversation c) {
    setState(() => _pendingDelete.add(c.id));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    var undone = false;
    messenger
        .showSnackBar(
          SnackBar(
            content: const Text('Chat deleted'),
            duration: const Duration(seconds: 4),
            action: SnackBarAction(
              label: 'Undo',
              onPressed: () {
                undone = true;
                if (mounted) setState(() => _pendingDelete.remove(c.id));
              },
            ),
          ),
        )
        .closed
        .then((_) async {
          if (undone) return;
          try {
            await widget.session.api.deleteConversation(c.id);
            if (widget.chat.conversationId == c.id) widget.chat.newChat();
            if (mounted) {
              setState(() {
                _items = _items?.where((x) => x.id != c.id).toList();
                _pendingDelete.remove(c.id);
              });
            }
          } catch (e) {
            if (mounted) {
              setState(() => _pendingDelete.remove(c.id));
              messenger.showSnackBar(SnackBar(content: Text('Could not delete: ${errorText(e)}')));
            }
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final pad = MediaQuery.paddingOf(context);
    final width = math.min(400.0, size.width * 0.88);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Tap outside the panel to close.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.pop(context),
              child: Semantics(label: 'Close your chats', button: true),
            ),
          ),
          Positioned(
            left: 8,
            top: pad.top + 8,
            bottom: pad.bottom + 8,
            width: width,
            child: Glass(
              strong: true,
              radius: 28,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 8, 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text('Your chats', style: Theme.of(context).textTheme.titleLarge),
                          ),
                        ),
                        GlassIconButton(
                          icon: Icons.close_rounded,
                          label: 'Close',
                          onTap: () => Navigator.pop(context),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                    child: _Row(
                      icon: Icons.edit_square,
                      title: 'New chat',
                      accent: true,
                      onTap: () {
                        widget.chat.newChat();
                        Navigator.pop(context);
                      },
                    ),
                  ),
                  const Divider(height: 1, indent: 20, endIndent: 20),
                  Expanded(child: _list()),
                  const Divider(height: 1, indent: 20, endIndent: 20),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: _Row(
                      icon: Icons.person_outline_rounded,
                      title: widget.session.user?.email ?? 'Account',
                      subtitle: 'Settings and privacy',
                      onTap: () =>
                          Navigator.of(context).push(slideFromRight(SettingsPage(session: widget.session))),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _list() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _error!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Palette.muted),
              ),
              const SizedBox(height: 12),
              TextButton(onPressed: _load, child: const Text('Try again')),
            ],
          ),
        ),
      );
    }
    final items = _items?.where((c) => !_pendingDelete.contains(c.id)).toList();
    if (items == null) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          for (var i = 0; i < 6; i++) ...[
            Skeleton(width: 160.0 + (i % 3) * 40, height: 16),
            const SizedBox(height: 8),
            const Skeleton(width: 70, height: 12),
            const SizedBox(height: 22),
          ],
        ],
      );
    }
    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(28),
          child: Text(
            'Your conversations will appear here. Ask your first question to start one.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Palette.muted, height: 1.5),
          ),
        ),
      );
    }
    final now = DateTime.now();
    return RefreshIndicator(
      onRefresh: _load,
      color: Palette.signal,
      backgroundColor: Palette.nightRaised,
      child: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        itemCount: items.length,
        itemBuilder: (context, i) {
          final c = items[i];
          return Dismissible(
            key: ValueKey(c.id),
            direction: DismissDirection.endToStart,
            onDismissed: (_) => _remove(c),
            background: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 20),
              decoration: BoxDecoration(
                color: Palette.danger.withValues(alpha: 0.2),
                borderRadius: BorderRadius.circular(Radii.control),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.delete_outline_rounded, color: Palette.danger),
                  SizedBox(width: 6),
                  Text(
                    'Delete',
                    style: TextStyle(color: Palette.danger, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
            child: _Row(
              title: c.title,
              subtitle: whenLabel(c.updatedAt, now),
              selected: c.id == widget.chat.conversationId,
              onTap: () => Navigator.pop(context, c.id),
            ),
          );
        },
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.onTap,
    this.subtitle,
    this.icon,
    this.selected = false,
    this.accent = false,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final bool selected;
  final bool accent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      label: subtitle == null ? title : '$title, $subtitle',
      selected: selected,
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? Palette.glassFillStrong : null,
          borderRadius: BorderRadius.circular(Radii.control),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: accent ? Palette.signal : Palette.muted),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: accent ? Palette.signal : Palette.fg,
                      fontSize: TypeScale.body,
                      fontWeight: accent || selected ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: const TextStyle(color: Palette.faint, fontSize: TypeScale.caption),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
