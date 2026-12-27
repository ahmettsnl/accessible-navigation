import 'package:accessible_navigation/fiu_indoor/data.dart';
import 'package:accessible_navigation/fiu_indoor/entrance_access.dart';
import 'package:accessible_navigation/fiu_indoor/indoor.dart';
import 'package:accessible_navigation/fiu_indoor/viewer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Place hall(String name) => places.singleWhere((p) => p.name == name);

Future<void> tapKey(WidgetTester t, String name) async {
  final item = find.byKey(ValueKey(name));
  await t.ensureVisible(item);
  await t.pumpAndSettle();
  await t.tap(item);
  await t.pumpAndSettle();
}

void main() {
  test('Only the two mapped halls receive blank field forms', () {
    final halls = places.where(isFiuHall).toList();
    expect(halls, hasLength(2));
    for (final h in halls) {
      expect(h.floor, Level.ground);
      final text = entranceChecklist(h);
      expect(text, contains(h.title));
      expect(text, contains('Unverified until reviewed'));
      expect(text, contains('slope (%)'));
      expect(text, contains('door open (cm)'));
      expect(text, contains('Never assume zero'));
    }
    expect(() => entranceChecklist(places.first), throwsArgumentError);
  });

  for (final pair in const [
    ('standard', 'Standard', 'temporary barriers'),
    ('wheelchair', 'Wheelchair', 'space to turn'),
    ('crutches', 'Crutches', 'handrails'),
    ('limited_mobility', 'Limited mobility', 'places to rest'),
  ]) {
    testWidgets('Hall information for ${pair.$1} preserves uncertainty', (
      t,
    ) async {
      await t.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) {
              return Scaffold(
                body: TextButton(
                  key: const ValueKey('launch-access'),
                  onPressed: () => showFiuAccess(
                    context,
                    profile: pair.$1,
                    from: hall('Lower entrance hall'),
                    to: hall('Right entrance hall'),
                  ),
                  child: const Text('Open'),
                ),
              );
            },
          ),
        ),
      );
      await tapKey(t, 'launch-access');
      expect(find.text('Right entrance hall'), findsOneWidget);
      expect(find.text('${pair.$2} · Entry unverified'), findsOneWidget);
      expect(find.textContaining(pair.$3), findsOneWidget);
      expect(find.textContaining('as a whole'), findsOneWidget);
      expect(find.text('Not verified'), findsNWidgets(3));
      await tapKey(t, 'entrance-hall-0');
      expect(find.text('Lower entrance hall'), findsOneWidget);
      expect(find.text('Not verified'), findsNWidgets(3));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('Indoor link shows a single hall marker and preserves mobility', (
    t,
  ) async {
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final changes = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: IndoorPage(
          mobility: 'wheelchair',
          onMobilityChanged: changes.add,
        ),
      ),
    );
    await t.pumpAndSettle();
    await tapKey(t, 'indoorBuildingAccess');
    expect(find.text('Wheelchair · Entry unverified'), findsOneWidget);
    await tapKey(t, 'entrance-plan');
    FloorViewer marker() => t.widget<FloorViewer>(find.byType(FloorViewer));
    expect(marker().line, [hall('Lower entrance hall').at]);
    await tapKey(t, 'entrance-hall-1');
    expect(marker().line, [hall('Right entrance hall').at]);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(find.byType(IndoorPage), findsOneWidget);
    expect(changes, isEmpty);
    expect(t.takeException(), isNull);
  });
}
