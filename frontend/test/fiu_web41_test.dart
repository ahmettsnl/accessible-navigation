import 'package:accessible_navigation/fiu_campus/assistance.dart';
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> tap(WidgetTester t, String label) async {
  final f = find.text(label);
  await Scrollable.ensureVisible(t.element(f), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('Desktop SOS copies only the draft after an explicit tap', (
    t,
  ) async {
    final values = <String>[];
    var launches = 0;
    await t.pumpWidget(
      MaterialApp(
        home: AssistancePage(
          browserMode: true,
          copyDraft: (v) async {
            values.add(v);
          },
          openApp: (u) async {
            launches++;
            return true;
          },
        ),
      ),
    );
    await t.enterText(find.byType(TextField), '+15550100202');
    await t.pumpAndSettle();
    expect(values, isEmpty);
    await tap(t, 'Copy message');
    expect(values, [helpMessage(null)]);
    expect(launches, 0);
    expect(find.textContaining('Draft copied.'), findsOneWidget);
  });
  testWidgets('A location is copied only when chosen and still fresh', (
    t,
  ) async {
    final values = <String>[];
    final fix = CampusFix(35.33, 33.36, 5, DateTime.now());
    await t.pumpWidget(
      MaterialApp(
        home: AssistancePage(
          browserMode: true,
          copyDraft: (v) async {
            values.add(v);
          },
          readFix: () async => fix,
        ),
      ),
    );
    await tap(t, 'Add my location');
    expect(values, isEmpty);
    expect(find.textContaining('clipboard may keep'), findsOneWidget);
    await tap(t, 'Copy message with location');
    expect(values, [helpMessage(fix)]);
    await t.pump(const Duration(seconds: 61));
    await t.pumpAndSettle();
    expect(find.text('Copy message with location'), findsNothing);
    await tap(t, 'Copy message');
    expect(values.last, helpMessage(null));
  });
  testWidgets(
    'Clipboard denial keeps the selectable preview and hides low level errors',
    (t) async {
      await t.binding.setSurfaceSize(const Size(360, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          home: AssistancePage(
            browserMode: true,
            copyDraft: (v) async => throw StateError('private failure'),
          ),
        ),
      );
      await tap(t, 'Copy message');
      expect(find.textContaining('Clipboard unavailable.'), findsOneWidget);
      expect(find.textContaining('private failure'), findsNothing);
      expect(find.byType(SelectableText), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );
  testWidgets(
    'Phone keeps existing call and SMS controls without the web button',
    (t) async {
      await t.pumpWidget(
        const MaterialApp(home: AssistancePage(browserMode: false)),
      );
      expect(find.byKey(const ValueKey('copyWebDraft')), findsNothing);
      expect(find.text('Call contact'), findsOneWidget);
      expect(find.text('Prepare SMS'), findsOneWidget);
    },
  );
}
