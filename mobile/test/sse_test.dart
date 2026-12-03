import 'package:askmedi/api/sse.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses events split across chunks', () async {
    final chunks = Stream.fromIterable([
      'event: status\ndata: {"sta',
      'ge":"searching"}\n\nevent: sentence\r\ndata: {"text":"Hi.","citations":[1]}\r\n',
      '\r\nevent: done\ndata: {"message_id":"m1","status":"complete"}',
    ]);
    final events = await readEvents(chunks).toList();
    expect(events.map((e) => e.type), ['status', 'sentence', 'done']);
    expect(events[0].data['stage'], 'searching');
    expect(events[1].data['citations'], [1]);
    expect(events[2].data['message_id'], 'm1');
  });

  test('skips blocks without data and bad JSON', () {
    expect(parseBlock(': keep-alive'), isNull);
    expect(parseBlock('event: x\ndata: {not json'), isNull);
    expect(parseBlock('data: [1,2]'), isNull); // only objects are events
  });

  test('defaults the event type to message', () {
    expect(parseBlock('data: {"a":1}')!.type, 'message');
  });
}
