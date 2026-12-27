/// A person being registered on the phone, and the rules a record must meet
/// before it can be sent. Field names and codes match the website's API.
library;

/// draft: being filled in, never sent. ready: complete, sent at the next sync.
/// needsFixing: the server refused it. photoWaiting: saved on the server, its
/// photo still to send.
enum RecordState {
  draft('draft'),
  ready('ready'),
  needsFixing('needs_fixing'),
  photoWaiting('photo_waiting');

  const RecordState(this.code);
  final String code;

  static RecordState fromCode(String code) => values.firstWhere((state) => state.code == code);
}

/// A reason the server gave for refusing a record.
class SyncProblem {
  const SyncProblem({this.field, required this.message});

  factory SyncProblem.fromJson(Map<String, dynamic> json) =>
      SyncProblem(field: json['field'] as String?, message: json['message'] as String);

  final String? field;
  final String message;

  Map<String, dynamic> toJson() => {'field': field, 'message': message};
}

/// The member's details, keyed by the API's field names.
class MemberValues {
  MemberValues(Map<String, Object?> values) : _values = Map.unmodifiable(values);

  factory MemberValues.fromJson(Map<String, dynamic> json) => MemberValues(json);

  final Map<String, Object?> _values;

  Object? operator [](String field) => _values[field];
  String? text(String field) => _values[field] as String?;
  bool flag(String field) => _values[field] == true;

  /// A copy with one field changed.
  MemberValues set(String field, Object? value) => MemberValues({..._values, field: value});

  Map<String, Object?> toJson() => Map.of(_values);
}

class LocalRecord {
  const LocalRecord({
    required this.id,
    required this.state,
    required this.owner,
    required this.values,
    this.photo,
    this.problems = const [],
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final RecordState state;
  final String owner;
  final MemberValues values;

  /// The photo file on the phone, already made small.
  final String? photo;
  final List<SyncProblem> problems;
  final DateTime createdAt;
  final DateTime updatedAt;

  LocalRecord copyWith({RecordState? state, String? photo}) => LocalRecord(
    id: id,
    state: state ?? this.state,
    owner: owner,
    values: values,
    photo: photo ?? this.photo,
    problems: problems,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );
}

class PickOption {
  const PickOption(this.value, this.label);

  factory PickOption.fromJson(Map<String, dynamic> json) =>
      PickOption(json['value'] as String, json['label'] as String);

  final String value;
  final String label;

  Map<String, dynamic> toJson() => {'value': value, 'label': label};
}

/// The pick-lists kept on the phone for working offline.
class Reference {
  const Reference({this.codesets = const {}, this.neighbourhoods = const [], this.updatedAt});

  factory Reference.fromJson(Map<String, dynamic> json) => Reference(
    codesets: (json['codesets'] as Map<String, dynamic>).map(
      (type, options) => MapEntry(
        type,
        [for (final option in options as List) PickOption.fromJson(option as Map<String, dynamic>)],
      ),
    ),
    neighbourhoods: [
      for (final option in json['neighbourhoods'] as List) PickOption.fromJson(option as Map<String, dynamic>),
    ],
    updatedAt: json['updatedAt'] == null ? null : DateTime.parse(json['updatedAt'] as String),
  );

  final Map<String, List<PickOption>> codesets;
  final List<PickOption> neighbourhoods;
  final DateTime? updatedAt;

  Map<String, dynamic> toJson() => {
    'codesets': codesets.map((type, options) => MapEntry(type, [for (final o in options) o.toJson()])),
    'neighbourhoods': [for (final o in neighbourhoods) o.toJson()],
    'updatedAt': updatedAt?.toIso8601String(),
  };
}

const Map<String, String> labels = {
  'title': 'Title',
  'gender': 'Gender',
  'first_name': 'First name',
  'surname': 'Surname',
  'other_name': 'Other name',
  'relationship_status': 'Marital status',
  'age_group': 'Age group',
  'dob': 'Date of birth',
  'nationality': 'Nationality',
  'profession': 'Profession',
  'phone_number': 'Phone number',
  'phone_number_2': 'Second phone number',
  'email': 'Email',
  'neighbourhood_id': 'Neighbourhood',
  'address': 'Address',
  'visit_date': 'First visit date',
  'invited_by': 'Invited by',
  'present_location': 'Present location',
  'born_again': 'Born again',
  'born_again_year': 'Year born again',
  'spirit_filled': 'Spirit filled',
  'remarks': 'Remarks',
  'prayer_request': 'Prayer request',
};

/// Fields a new registration must have, as on the website.
const List<String> requiredFields = [
  'title',
  'gender',
  'first_name',
  'surname',
  'relationship_status',
  'age_group',
  'visit_date',
];

/// Which pick-list each coded field draws from.
const Map<String, String> codeFields = {
  'title': 'TITLE',
  'gender': 'GENDER',
  'relationship_status': 'MARITAL_STATUS',
  'age_group': 'AGE_GROUP',
  'nationality': 'NATIONALITY',
};

/// A date as YYYY-MM-DD.
String isoDate(DateTime date) =>
    '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';

MemberValues emptyMember([DateTime? today]) => MemberValues({
  'title': null,
  'first_name': '',
  'surname': '',
  'other_name': null,
  'gender': null,
  'relationship_status': null,
  'age_group': null,
  'nationality': 'NIGERIA',
  'dob': null,
  'profession': null,
  'phone_number': null,
  'phone_number_2': null,
  'email': null,
  'address': null,
  'neighbourhood_id': null,
  'visit_date': isoDate(today ?? DateTime.now()),
  'invited_by': null,
  'invited_by_member_id': null,
  'present_location': null,
  'born_again': false,
  'born_again_year': null,
  'spirit_filled': false,
  'remarks': null,
  'prayer_request': null,
  'profile_picture_link': null,
});

String displayName(MemberValues values) {
  final name = [values.text('first_name'), values.text('other_name'), values.text('surname')]
      .map((part) => part?.trim() ?? '')
      .where((part) => part.isNotEmpty)
      .join(' ');
  return name.isEmpty ? 'Unnamed person' : name;
}

/// The values as they are saved and sent: trimmed text, blanks as nothing.
MemberValues tidy(MemberValues values) {
  final result = values.toJson();
  for (final entry in values.toJson().entries) {
    final value = entry.value;
    if (value is String) {
      final trimmed = value.trim();
      final keepEmpty = entry.key == 'first_name' || entry.key == 'surname';
      result[entry.key] = trimmed.isEmpty && !keepEmpty ? null : trimmed;
    }
  }
  final email = result['email'] as String?;
  if (email != null) result['email'] = email.toLowerCase();
  if (result['born_again'] != true) result['born_again_year'] = null;
  result['profile_picture_link'] = null; // the photo is sent on its own
  return MemberValues(result);
}

final RegExp _email = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');
final RegExp _phone = RegExp(r'^\+?[\d\s()-]{7,20}$');

/// What stops a record being marked ready, by field. Empty when it may be
/// sent. The server checks again with the same rules.
Map<String, String> problemsForReady(MemberValues values, Reference reference, [DateTime? now]) {
  final today = now ?? DateTime.now();
  final problems = <String, String>{};
  final tidied = tidy(values);

  for (final field in requiredFields) {
    final value = tidied[field];
    if (value == null || value == '') problems[field] = '${labels[field]} is required';
  }
  final email = tidied.text('email');
  if (email != null && !_email.hasMatch(email)) problems['email'] = 'Enter a valid email address';
  for (final field in ['phone_number', 'phone_number_2']) {
    final phone = tidied.text(field);
    if (phone != null && !_phone.hasMatch(phone)) problems[field] = 'Enter a valid phone number';
  }
  final todayIso = isoDate(today);
  for (final field in ['visit_date', 'dob']) {
    final value = tidied.text(field);
    if (value != null && value.compareTo(todayIso) > 0) {
      problems[field] = '${labels[field]} cannot be in the future';
    }
  }
  final year = tidied['born_again_year'];
  if (tidied.flag('born_again') && year != null) {
    if (year is! int || year < 1900 || year > today.year) {
      problems['born_again_year'] = 'Enter a year between 1900 and ${today.year}';
    }
  }
  // A pick-list value must still be on offer (it may have been withdrawn since a draft was made).
  codeFields.forEach((field, type) {
    final code = tidied.text(field);
    final options = reference.codesets[type];
    if (code != null && options != null && !options.any((option) => option.value == code)) {
      problems[field] = "${labels[field]} '$code' is no longer available; choose another";
    }
  });
  final place = tidied.text('neighbourhood_id');
  if (place != null && !reference.neighbourhoods.any((option) => option.value == place)) {
    problems['neighbourhood_id'] = 'This neighbourhood is no longer available; choose another';
  }
  return problems;
}

/// A server problem in words a collector understands.
String describeProblem(SyncProblem problem) {
  final field = problem.field?.split('.').last;
  final label = field == null ? null : labels[field];
  return label == null ? problem.message : '$label: ${problem.message}';
}
