import 'package:flutter_test/flutter_test.dart';
import 'package:lhmis/services/api.dart';

void main() {
  test('a temporary password is read from the server and cleared once changed', () {
    final user = AppUser.fromJson({
      'id': 'u-1',
      'email': 'ada@example.com',
      'first_name': 'Ada',
      'last_name': 'Obi',
      'role': 'user',
      'must_change_password': true,
    });
    expect(user.mustChangePassword, isTrue);
    final changed = user.withPasswordChanged();
    expect((changed.id, changed.email, changed.mustChangePassword), ('u-1', 'ada@example.com', false));
    // Kept on the phone and read back the same way.
    expect(AppUser.fromJson(changed.toJson()).mustChangePassword, isFalse);
  });

  test('people saved by an older version of the app are read without the new fields', () {
    final user = AppUser.fromJson({'email': 'a@b.c', 'first_name': 'A', 'last_name': 'B', 'role': 'user'});
    expect((user.id, user.mustChangePassword), ('', false));
  });
}
