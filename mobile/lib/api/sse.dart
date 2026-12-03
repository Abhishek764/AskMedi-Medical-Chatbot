import 'dart:convert';

import 'models.dart';

/// Turn a stream of text chunks (a text/event-stream body) into [ChatEvent]s.
/// Chunks can split an event anywhere, so text is buffered until a blank line ends a block.
Stream<ChatEvent> readEvents(Stream<String> chunks) async* {
  var buffer = '';
  await for (final chunk in chunks) {
    buffer += chunk.replaceAll('\r', '');
    var split = buffer.indexOf('\n\n');
    while (split != -1) {
      final event = parseBlock(buffer.substring(0, split));
      buffer = buffer.substring(split + 2);
      if (event != null) yield event;
      split = buffer.indexOf('\n\n');
    }
  }
  final last = parseBlock(buffer);
  if (last != null) yield last;
}

ChatEvent? parseBlock(String block) {
  var type = 'message';
  final data = <String>[];
  for (final line in block.split('\n')) {
    if (line.startsWith('event:')) {
      type = line.substring(6).trim();
    } else if (line.startsWith('data:')) {
      data.add(line.substring(5).trimLeft());
    }
  }
  if (data.isEmpty) return null;
  try {
    final decoded = jsonDecode(data.join('\n'));
    return decoded is Map<String, dynamic> ? ChatEvent(type, decoded) : null;
  } on FormatException {
    return null;
  }
}
