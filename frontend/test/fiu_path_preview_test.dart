import 'package:accessible_navigation/fiu_campus/survey_page.dart';
import 'package:accessible_navigation/fiu_campus/survey_paths.dart';
import 'package:accessible_navigation/fiu_campus/survey_data.dart' as data;
import 'package:accessible_navigation/fiu_campus/mobility_samples.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

Finder keyed(String id) => find.byKey(ValueKey(id));

Future<void> press(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

void main() {
  test('FIU filters only change visible preview geometry', () {
    final all = previewPaths(girne: false, services: true, alternative: true);
    final some = previewPaths(girne: false, services: false, alternative: true);
    expect(all.length, data.extended.length);
    expect(all.length, 33);
    expect(some.length, 10);
    expect(some.where((p) => p.kind == PathKind.service), isEmpty);
    expect(all.map((p) => p.id).toSet(), hasLength(all.length));
    expect(all.where((p) => p.kind == PathKind.campus), hasLength(8));
    expect(all.last.assessment(0), contains('No profile assessment'));
  });

  test('Distances follow bends and Girne uses the original estimates', () {
    expect(
      mappedMetres(const [LatLng(0, 0), LatLng(0, .001), LatLng(.001, .001)]),
      closeTo(222.39, .1),
    );
    final items = previewPaths(girne: true, services: false, alternative: true);
    expect(items.first.metres, data.stairsLength);
    expect(items.last.metres, data.detourLength);
    for (final item in items) {
      expect(mappedMetres(item.points), closeTo(double.parse(item.metres), .3));
    }
    expect(
      items.first.assessment(previewProfileIndex('crutches')),
      contains('Excluded'),
    );
    expect(
      items.last.assessment(previewProfileIndex('wheelchair')),
      contains('Missing'),
    );
  });

  test('The campus profile codes select existing defaults', () {
    for (final sample in mobilitySamples) {
      final code = sample.label.toLowerCase().replaceAll(' ', '_');
      expect(mobilitySamples[previewProfileIndex(code)].label, sample.label);
    }
  });

  testWidgets(
    'Browse a line, clear it, change layer visibility and switch regions',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(360, 740);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      await t.pumpWidget(
        const MaterialApp(
          home: SurveyPage(showTiles: false, profile: 'crutches'),
        ),
      );
      await t.pumpAndSettle();
      expect(
        find.textContaining('Crutches · Profile defaults'),
        findsOneWidget,
      );
      await press(t, keyed('path-browser'));
      await press(t, keyed('path-item-campus-0'));
      expect(keyed('path-inspection'), findsOneWidget);
      expect(find.text('Campus road 1'), findsOneWidget);
      await press(t, keyed('path-clear'));
      expect(keyed('path-inspection'), findsNothing);
      await press(t, keyed('survey-toggle'));
      expect(find.text('Browse paths (10)'), findsOneWidget);
      await press(t, keyed('survey-girne'));
      await press(t, keyed('survey-girne-focus'));
      expect(find.text('Path detail'), findsOneWidget);
      await press(t, keyed('path-browser'));
      await press(t, keyed('path-item-around-0'));
      expect(find.textContaining('43.2 m · Estimated'), findsOneWidget);
      await press(t, keyed('survey-toggle'));
      expect(keyed('path-inspection'), findsNothing);
      expect(find.text('Browse paths (1)'), findsOneWidget);
      await t.tap(find.text('Steps'));
      await t.pumpAndSettle();
      expect(find.text('Mapped steps'), findsOneWidget);
      expect(find.textContaining('1.3 m · Estimated'), findsOneWidget);
      await press(t, keyed('survey-compare'));
      expect(find.textContaining('The other path is hidden'), findsOneWidget);
      expect(find.textContaining('43.2 m'), findsNothing);
      expect(find.text('Synthetic example'), findsNothing);
      await press(t, find.widgetWithText(ChoiceChip, 'Standard'));
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(
        find.textContaining('Standard · Profile defaults'),
        findsOneWidget,
      );
      expect(t.takeException(), isNull);
    },
  );
}
