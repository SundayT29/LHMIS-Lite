import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lhmis/app_state.dart';
import 'package:lhmis/models/member.dart';
import 'package:lhmis/services/api.dart';
import 'package:lhmis/services/store.dart';
import 'package:lhmis/ui/member_form_screen.dart';
import 'package:lhmis/ui/theme.dart';

/// Keeps records in memory instead of the phone's encrypted database.
class MemoryStore extends Store {
  final List<LocalRecord> saved = [];

  @override
  Future<void> save(LocalRecord record) async => saved.add(record);
  @override
  Future<List<LocalRecord>> records() async => saved;
  @override
  Future<List<SentEntry>> sent() async => const [];
  @override
  Future<Reference> reference() async => const Reference();
}

void main() {
  testWidgets('the form ends with a prayer request, which is kept with the record', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final store = MemoryStore();
    final app = AppState(store: store)
      ..user = AppUser.fromJson(const {
        'email': 'collector@example.com',
        'first_name': 'Test',
        'last_name': 'Collector',
        'role': 'user',
      });
    await tester.pumpWidget(
      AppScope(state: app, child: MaterialApp(theme: buildTheme(), home: const MemberFormScreen())),
    );

    final label = find.text('Anything we can pray about?');
    await tester.scrollUntilVisible(label, 300, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(ListView), const Offset(0, -2000)); // to the very end
    await tester.pumpAndSettle();
    expect(find.text('PRAYER REQUEST'), findsOneWidget);
    expect(tester.getTopLeft(label).dy, greaterThan(tester.getTopLeft(find.text('Remarks')).dy));

    await tester.enterText(find.byType(TextField).last, 'Healing for her mother');
    await tester.tap(find.text('Save as draft'));
    await tester.pumpAndSettle();
    expect(store.saved.single.values['prayer_request'], 'Healing for her mother');
  });
}
