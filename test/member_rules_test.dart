import 'package:flutter_test/flutter_test.dart';
import 'package:lhmis/models/member.dart';

final today = DateTime(2026, 11, 30);

const reference = Reference(
  codesets: {
    'TITLE': [PickOption('MR', 'Mr'), PickOption('SIS', 'Sis')],
    'GENDER': [PickOption('MALE', 'Male'), PickOption('FEMALE', 'Female')],
    'MARITAL_STATUS': [PickOption('SINGLE', 'Single')],
    'AGE_GROUP': [PickOption('ADULT', 'Adult')],
    'NATIONALITY': [PickOption('NIGERIA', 'Nigeria')],
  },
  neighbourhoods: [PickOption('n-1', 'Barrack Road')],
);

MemberValues complete() => emptyMember(today)
    .set('title', 'SIS')
    .set('gender', 'FEMALE')
    .set('first_name', 'Ada')
    .set('surname', 'Obi')
    .set('relationship_status', 'SINGLE')
    .set('age_group', 'ADULT');

void main() {
  group('a new person', () {
    test('starts with today as the first visit and Nigeria as nationality', () {
      final person = emptyMember(today);
      expect(person.text('visit_date'), '2026-11-30');
      expect(person.text('nationality'), 'NIGERIA');
      expect(person.flag('born_again'), isFalse);
    });

    test('is shown by name, or as unnamed', () {
      expect(displayName(complete().set('first_name', ' Ada ')), 'Ada Obi');
      expect(displayName(emptyMember(today)), 'Unnamed person');
    });
  });

  group('marking a record ready', () {
    test('accepts a complete record', () {
      expect(problemsForReady(complete(), reference, today), isEmpty);
    });

    test('does not need a prayer request, and sends one when given', () {
      expect(tidy(complete())['prayer_request'], isNull);
      final asked = complete().set('prayer_request', ' Healing for her mother ');
      expect(problemsForReady(asked, reference, today), isEmpty);
      expect(tidy(asked)['prayer_request'], 'Healing for her mother');
    });

    test('needs the same fields as the website', () {
      final problems = problemsForReady(emptyMember(today), reference, today);
      expect(
        problems.keys.toSet(),
        {'title', 'gender', 'first_name', 'surname', 'relationship_status', 'age_group'},
      );
      expect(problems['first_name'], 'First name is required');
    });

    test('treats blank names as missing', () {
      expect(problemsForReady(complete().set('surname', '   '), reference, today), contains('surname'));
    });

    test('checks email, phone, dates and the born-again year', () {
      final problems = problemsForReady(
        complete()
            .set('email', 'ada@')
            .set('phone_number', 'call me')
            .set('visit_date', '2026-12-01')
            .set('dob', '2027-01-01')
            .set('born_again', true)
            .set('born_again_year', 1850),
        reference,
        today,
      );
      expect(problems.keys.toSet(), {'email', 'phone_number', 'visit_date', 'dob', 'born_again_year'});
    });

    test('accepts usual Nigerian phone numbers', () {
      for (final phone in ['08031234567', '+234 803 123 4567', '0803-123-4567']) {
        expect(problemsForReady(complete().set('phone_number', phone), reference, today), isEmpty);
      }
    });

    test('refuses a pick-list value withdrawn since the draft was made', () {
      final problems = problemsForReady(
        complete().set('title', 'PASTOR').set('neighbourhood_id', 'gone'),
        reference,
        today,
      );
      expect(problems['title'], contains('no longer available'));
      expect(problems['neighbourhood_id'], contains('no longer available'));
    });
  });

  group('tidying before saving', () {
    test('trims text, drops blanks and lower-cases the email', () {
      final tidied = tidy(
        complete().set('first_name', ' Ada ').set('other_name', '  ').set('email', ' Ada@Example.COM '),
      );
      expect(tidied.text('first_name'), 'Ada');
      expect(tidied.text('other_name'), isNull);
      expect(tidied.text('email'), 'ada@example.com');
    });

    test('drops the born-again year when not born again, and never sends a photo link', () {
      final tidied = tidy(
        complete().set('born_again', false).set('born_again_year', 2001).set('profile_picture_link', 'x.jpg'),
      );
      expect(tidied['born_again_year'], isNull);
      expect(tidied['profile_picture_link'], isNull);
    });
  });

  test('describes server problems with the field label', () {
    expect(
      describeProblem(const SyncProblem(field: 'surname', message: 'String should have at least 1 character')),
      'Surname: String should have at least 1 character',
    );
    expect(
      describeProblem(const SyncProblem(message: "'X' is not an available title")),
      "'X' is not an available title",
    );
  });

  test('pick-lists survive being stored and read back', () {
    final stored = Reference.fromJson(
      Reference(codesets: reference.codesets, neighbourhoods: reference.neighbourhoods, updatedAt: today).toJson(),
    );
    expect(stored.codesets['TITLE']!.map((option) => option.label), ['Mr', 'Sis']);
    expect(stored.neighbourhoods.single.value, 'n-1');
    expect(stored.updatedAt, today);
  });
}
