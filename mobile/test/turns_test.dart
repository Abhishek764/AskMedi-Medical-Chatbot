import 'package:askmedi/api/models.dart';
import 'package:askmedi/chat/turns.dart';
import 'package:flutter_test/flutter_test.dart';

Turn fold(List<ChatEvent> events) => events.fold(pendingAssistant('a'), applyEvent);

void main() {
  test('streams sentences with citation marks, then finishes', () {
    final t = fold(const [
      ChatEvent('status', {'stage': 'searching sources'}),
      ChatEvent('sentence', {'text': 'Dengue spreads through mosquito bites.', 'citations': [1, 2]}),
      ChatEvent('sentence', {'text': 'Most people recover.', 'citations': []}),
      ChatEvent('citations', {
        'items': [
          {'position': 1, 'title': 'Dengue', 'source': 'medlineplus', 'url': 'https://medlineplus.gov/dengue.html'},
          {'position': 2, 'title': 'Dengue review', 'source': 'pmc'},
        ],
        'disclaimer': 'General information.',
      }),
      ChatEvent('done', {'message_id': 'm1', 'status': 'complete'}),
    ]);
    expect(t.text, 'Dengue spreads through mosquito bites. [1][2] Most people recover.');
    expect(t.citations.map((c) => c.position), [1, 2]);
    expect(t.status, 'complete');
    expect(t.messageId, 'm1');
    expect(t.stage, isNull);
    expect(t.disclaimer, 'General information.');
  });

  test('capitalises the stage', () {
    expect(fold(const [ChatEvent('status', {'stage': 'searching'})]).stage, 'Searching');
  });

  test('refusal replaces the text', () {
    final t = fold(const [
      ChatEvent('refusal', {'reason': 'dosing', 'message': 'I can’t give doses.'}),
    ]);
    expect(t.status, 'refused');
    expect(t.text, 'I can’t give doses.');
    expect(t.refusalReason, 'dosing');
  });

  test('crisis and emergency payloads', () {
    final c = fold(const [
      ChatEvent('crisis', {
        'message': 'Help is available.',
        'helplines': [
          {'name': 'Tele MANAS', 'phone': '14416', 'note': '24/7'},
        ],
        'directory': 'https://findahelpline.com',
      }),
    ]);
    expect(c.status, 'crisis');
    expect(c.crisis!.helplines.single.phone, '14416');

    final e = fold(const [ChatEvent('emergency', {'message': 'Call now.', 'number': '112'})]);
    expect(e.status, 'emergency');
    expect(e.emergency!.number, '112');
  });

  test('banners are added once per kind', () {
    final t = fold(const [
      ChatEvent('banner', {'kind': 'emergency', 'number': '112'}),
      ChatEvent('banner', {'kind': 'emergency', 'number': '112'}),
      ChatEvent('banner', {
        'kind': 'crisis',
        'helplines': [
          {'phone': '14416'},
        ],
      }),
    ]);
    expect(t.banners.map((b) => (b.kind, b.phone)), [('emergency', '112'), ('crisis', '14416')]);
  });

  test('triage question and medicines', () {
    final t = fold(const [
      ChatEvent('triage', {
        'step': 1,
        'total': 3,
        'question': 'Who is this for?',
        'multi': false,
        'options': [
          {'id': 'me', 'label': 'Me (adult)'},
        ],
      }),
    ]);
    expect(t.status, 'triage');
    expect(t.text, 'Who is this for?');
    expect(t.triage!.options.single.label, 'Me (adult)');

    final m = fold(const [
      ChatEvent('medicines', {
        'symptom': 'headache',
        'items': [
          {'name': 'Paracetamol', 'citation': 1, 'directions': 'Take 1 tablet.', 'uses': null},
        ],
        'excluded': [
          {'name': 'Ibuprofen', 'reason': 'you have stomach ulcers'},
        ],
        'check_interactions': true,
        'see_doctor_if': 'it lasts more than 3 days',
      }),
    ]);
    final med = m.medicines!;
    expect(med.items.single.fields, {'directions': 'Take 1 tablet.'});
    expect(med.excluded.single, ('Ibuprofen', 'you have stomach ulcers'));
    expect(med.checkInteractions, isTrue);
  });

  test('error event shows its message', () {
    final t = fold(const [ChatEvent('error', {'message': 'Model unavailable.'})]);
    expect((t.status, t.text), ('error', 'Model unavailable.'));
  });

  test('tidyLists puts inline dash items on their own lines', () {
    expect(
      tidyLists('Symptoms include: - A high fever - Rash - Aches (joints) The rest.'),
      'Symptoms include:\n•  A high fever\n•  Rash\n•  Aches (joints) The rest.',
    );
    expect(tidyLists('COVID-19 is a virus.'), 'COVID-19 is a virus.');
  });

  test('splitCitations turns marks into numbers', () {
    expect(splitCitations('A [1][2]. B [3]'), ['A', 1, 2, '. B', 3]);
    expect(splitCitations('No marks.'), ['No marks.']);
  });

  test('saved messages become turns', () {
    final turns = turnsFromMessages([
      Message.fromJson(const {'id': 'u1', 'role': 'user', 'content': 'Hi', 'status': 'complete', 'citations': []}),
      Message.fromJson(const {
        'id': 'a1',
        'role': 'assistant',
        'content': 'Hello [1]',
        'status': 'complete',
        'citations': [
          {'position': 1, 'title': 'T', 'source': 'pmc'},
        ],
      }),
    ]);
    expect(turns.map((t) => t.role), ['user', 'assistant']);
    expect(turns.last.messageId, 'a1');
    expect(turns.last.citations.single.title, 'T');
  });
}
