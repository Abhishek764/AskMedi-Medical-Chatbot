// Shapes returned by the AskMedi /v1 API (backend/app/api/v1/schemas.py).
// Mirrors web/src/api/types.ts.

typedef Json = Map<String, dynamic>;

List<T> _list<T>(Object? raw, T Function(Json) f) =>
    (raw as List? ?? const []).cast<Json>().map(f).toList();

class User {
  const User({
    required this.id,
    required this.email,
    required this.role,
    required this.emailVerified,
    required this.consentRequired,
  });

  factory User.fromJson(Json j) => User(
    id: j['id'] as String,
    email: j['email'] as String,
    role: j['role'] as String? ?? 'public',
    emailVerified: j['email_verified'] as bool? ?? false,
    consentRequired: j['consent_required'] as bool? ?? false,
  );

  final String id;
  final String email;
  final String role;
  final bool emailVerified;
  final bool consentRequired;
}

class Tokens {
  const Tokens(this.access, this.refresh);
  factory Tokens.fromJson(Json j) =>
      Tokens(j['access_token'] as String? ?? '', j['refresh_token'] as String? ?? '');
  final String access;
  final String refresh;
}

class Conversation {
  const Conversation({
    required this.id,
    required this.title,
    required this.elevated,
    required this.updatedAt,
  });

  factory Conversation.fromJson(Json j) => Conversation(
    id: j['id'] as String,
    title: (j['title'] as String?)?.trim().isNotEmpty == true ? j['title'] as String : 'New chat',
    elevated: j['risk_level'] == 'elevated',
    updatedAt: DateTime.tryParse(j['updated_at'] as String? ?? '') ?? DateTime.now(),
  );

  final String id;
  final String title;
  final bool elevated;
  final DateTime updatedAt;
}

class Citation {
  const Citation({
    required this.position,
    required this.title,
    required this.source,
    this.section,
    this.url,
  });

  factory Citation.fromJson(Json j) => Citation(
    position: (j['position'] as num).toInt(),
    title: j['title'] as String? ?? 'Source',
    source: j['source'] as String? ?? '',
    section: j['section'] as String?,
    url: j['url'] as String?,
  );

  final int position;
  final String title;
  final String source;
  final String? section;
  final String? url;
}

class Message {
  const Message({
    required this.id,
    required this.role,
    required this.content,
    required this.status,
    required this.citations,
    this.refusalReason,
  });

  factory Message.fromJson(Json j) => Message(
    id: j['id'] as String,
    role: j['role'] as String,
    content: j['content'] as String? ?? '',
    status: j['status'] as String? ?? 'complete',
    refusalReason: j['refusal_reason'] as String?,
    citations: _list(j['citations'], Citation.fromJson),
  );

  final String id;
  final String role;
  final String content;
  final String status;
  final String? refusalReason;
  final List<Citation> citations;
}

class Helpline {
  const Helpline(this.name, this.phone, this.note);
  factory Helpline.fromJson(Json j) =>
      Helpline(j['name'] as String? ?? '', j['phone'] as String? ?? '', j['note'] as String? ?? '');
  final String name;
  final String phone;
  final String note;
}

class CrisisPayload {
  const CrisisPayload(this.message, this.helplines, this.directory);
  factory CrisisPayload.fromJson(Json j) => CrisisPayload(
    j['message'] as String? ?? '',
    _list(j['helplines'], Helpline.fromJson),
    j['directory'] as String? ?? '',
  );
  final String message;
  final List<Helpline> helplines;
  final String directory;
}

class EmergencyPayload {
  const EmergencyPayload(this.message, this.number);
  factory EmergencyPayload.fromJson(Json j) =>
      EmergencyPayload(j['message'] as String? ?? '', j['number'] as String? ?? '');
  final String message;
  final String number;
}

class TriageOption {
  const TriageOption(this.id, this.label);
  final String id;
  final String label;
}

/// One question of the three-step medicine check.
class TriageQuestion {
  const TriageQuestion({
    required this.step,
    required this.total,
    required this.question,
    required this.options,
    required this.multi,
    this.intro,
    this.error,
  });

  factory TriageQuestion.fromJson(Json j) => TriageQuestion(
    step: (j['step'] as num).toInt(),
    total: (j['total'] as num).toInt(),
    question: j['question'] as String? ?? '',
    multi: j['multi'] as bool? ?? false,
    intro: j['intro'] as String?,
    error: j['error'] as String?,
    options: _list(j['options'], (o) => TriageOption(o['id'] as String, o['label'] as String)),
  );

  final int step;
  final int total;
  final String question;
  final List<TriageOption> options;
  final bool multi;
  final String? intro;
  final String? error;
}

/// A non-prescription medicine, copied from its FDA Drug Facts label.
class MedicineCard {
  const MedicineCard({required this.name, required this.citation, required this.fields});

  factory MedicineCard.fromJson(Json j) => MedicineCard(
    name: j['name'] as String? ?? '',
    citation: (j['citation'] as num? ?? 0).toInt(),
    fields: {
      for (final k in fieldKeys)
        if (j[k] != null && j[k].toString().isNotEmpty) k: j[k].toString(),
    },
  );

  static const fieldKeys = [
    'active_ingredient',
    'directions',
    'uses',
    'do_not_use',
    'ask_doctor',
    'ask_pharmacist',
    'stop_use',
    'pregnancy',
  ];

  final String name;
  final int citation;
  final Map<String, String> fields;
}

class MedicinesPayload {
  const MedicinesPayload({
    required this.symptom,
    required this.items,
    required this.excluded,
    required this.checkInteractions,
    required this.seeDoctorIf,
  });

  factory MedicinesPayload.fromJson(Json j) => MedicinesPayload(
    symptom: j['symptom'] as String? ?? '',
    items: _list(j['items'], MedicineCard.fromJson),
    excluded: _list(
      j['excluded'],
      (e) => (e['name'] as String? ?? '', e['reason'] as String? ?? ''),
    ),
    checkInteractions: j['check_interactions'] as bool? ?? false,
    seeDoctorIf: j['see_doctor_if'] as String? ?? '',
  );

  final String symptom;
  final List<MedicineCard> items;
  final List<(String, String)> excluded;
  final bool checkInteractions;
  final String seeDoctorIf;
}

/// One server-sent event from POST /v1/conversations/{id}/messages.
class ChatEvent {
  const ChatEvent(this.type, this.data);
  final String type;
  final Json data;
}

class ApiError implements Exception {
  const ApiError(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;
  @override
  String toString() => message;
}
