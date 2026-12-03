import '../api/models.dart';

/// One reminder attached to an ordinary answer on a sensitive topic.
class Banner {
  const Banner(this.kind, this.phone);
  final String kind; // crisis | emergency
  final String? phone;
}

/// One bubble in the conversation. Immutable: [applyEvent] returns a new one per event.
class Turn {
  const Turn({
    required this.key,
    required this.role,
    this.text = '',
    this.status = 'complete',
    this.stage,
    this.messageId,
    this.citations = const [],
    this.disclaimer,
    this.refusalReason,
    this.crisis,
    this.emergency,
    this.banners = const [],
    this.triage,
    this.medicines,
    this.rating,
  });

  final String key;
  final String role; // user | assistant
  final String text;
  final String status; // streaming | complete | refused | crisis | emergency | aborted | error | triage
  final String? stage;
  final String? messageId;
  final List<Citation> citations;
  final String? disclaimer;
  final String? refusalReason;
  final CrisisPayload? crisis;
  final EmergencyPayload? emergency;
  final List<Banner> banners;
  final TriageQuestion? triage;
  final MedicinesPayload? medicines;
  final int? rating;

  bool get isUser => role == 'user';
  bool get streaming => status == 'streaming';

  Turn copyWith({
    String? text,
    String? status,
    String? stage,
    bool clearStage = false,
    String? messageId,
    List<Citation>? citations,
    String? disclaimer,
    String? refusalReason,
    CrisisPayload? crisis,
    EmergencyPayload? emergency,
    List<Banner>? banners,
    TriageQuestion? triage,
    MedicinesPayload? medicines,
    int? rating,
  }) => Turn(
    key: key,
    role: role,
    text: text ?? this.text,
    status: status ?? this.status,
    stage: clearStage ? null : (stage ?? this.stage),
    messageId: messageId ?? this.messageId,
    citations: citations ?? this.citations,
    disclaimer: disclaimer ?? this.disclaimer,
    refusalReason: refusalReason ?? this.refusalReason,
    crisis: crisis ?? this.crisis,
    emergency: emergency ?? this.emergency,
    banners: banners ?? this.banners,
    triage: triage ?? this.triage,
    medicines: medicines ?? this.medicines,
    rating: rating ?? this.rating,
  );
}

/// Saved messages -> turns. Helpline cards are not stored, so crisis turns show their saved text.
List<Turn> turnsFromMessages(List<Message> messages) => [
  for (final m in messages)
    Turn(
      key: m.id,
      role: m.role,
      text: m.content,
      status: m.status,
      messageId: m.id,
      citations: m.citations,
      refusalReason: m.refusalReason,
    ),
];

Turn userTurn(String key, String text) => Turn(key: key, role: 'user', text: text);

Turn pendingAssistant(String key) =>
    Turn(key: key, role: 'assistant', status: 'streaming', stage: 'Thinking');

String _capitalise(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Fold one streamed event into the assistant turn being built. Pure, so it is unit-tested.
Turn applyEvent(Turn turn, ChatEvent ev) {
  final d = ev.data;
  switch (ev.type) {
    case 'status':
      return turn.copyWith(stage: _capitalise(d['stage'] as String? ?? ''));
    case 'sentence':
      final marks = (d['citations'] as List? ?? const []).map((n) => '[$n]').join();
      final piece = '${d['text'] ?? ''}${marks.isEmpty ? '' : ' $marks'}';
      return turn.copyWith(text: turn.text.isEmpty ? piece : '${turn.text} $piece');
    case 'citations':
      return turn.copyWith(
        citations: (d['items'] as List? ?? const []).cast<Json>().map(Citation.fromJson).toList(),
        disclaimer: d['disclaimer'] as String?,
      );
    case 'refusal':
      return turn.copyWith(
        text: d['message'] as String? ?? '',
        status: 'refused',
        refusalReason: d['reason'] as String?,
      );
    case 'crisis':
      return turn.copyWith(crisis: CrisisPayload.fromJson(d), status: 'crisis');
    case 'emergency':
      return turn.copyWith(emergency: EmergencyPayload.fromJson(d), status: 'emergency');
    case 'banner':
      final kind = d['kind'] as String? ?? 'emergency';
      if (turn.banners.any((b) => b.kind == kind)) return turn;
      final phone = kind == 'crisis'
          ? ((d['helplines'] as List?)?.cast<Json>().firstOrNull?['phone'] as String?)
          : d['number'] as String?;
      return turn.copyWith(banners: [...turn.banners, Banner(kind, phone)]);
    case 'triage':
      final q = TriageQuestion.fromJson(d);
      return turn.copyWith(triage: q, text: q.question, status: 'triage');
    case 'medicines':
      return turn.copyWith(medicines: MedicinesPayload.fromJson(d));
    case 'done':
      return turn.copyWith(
        status: d['status'] as String? ?? 'complete',
        messageId: d['message_id'] as String?,
        clearStage: true,
      );
    case 'error':
      return turn.copyWith(text: d['message'] as String? ?? 'Something went wrong.', status: 'error');
    default:
      return turn;
  }
}

/// Answers arrive sentence by sentence, so a list the model wrote as "include: - A - B" ends up
/// on one line. Put each item back on its own line with a bullet.
String tidyLists(String text) => text.replaceAllMapped(
  RegExp(r'(?<=[:\w).]) - (?=[A-Z(])'),
  (_) => '\n•  ',
);

/// Split answer text into plain runs and citation numbers: "Dengue spreads [1][2]." ->
/// ["Dengue spreads ", 1, 2, "."]. The renderer turns numbers into tappable chips.
List<Object> splitCitations(String text) {
  final out = <Object>[];
  final re = RegExp(r'\s?\[(\d{1,3})\]');
  var at = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > at) out.add(text.substring(at, m.start));
    out.add(int.parse(m.group(1)!));
    at = m.end;
  }
  if (at < text.length) out.add(text.substring(at));
  return out;
}
