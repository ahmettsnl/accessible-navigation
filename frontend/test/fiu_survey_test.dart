import 'package:accessible_navigation/fiu_campus/survey_data.dart' as data;
import 'package:accessible_navigation/fiu_campus/survey_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Survey alternatives share both endpoints and avoid stair segments', () {
    expect(data.detour.first, data.steps.first);
    expect(data.detour.last, data.steps.last);
    expect(data.detour.length, greaterThan(1));
    expect(data.pilotLines, isNotEmpty);
    expect(data.pedestrianLines, isNotEmpty);
    expect(data.serviceLines, isNotEmpty);
    for (var i = 1; i < data.steps.length; i++) {
      for (var j = 1; j < data.detour.length; j++) {
        final pair = {data.detour[j - 1], data.detour[j]};
        expect(pair.containsAll([data.steps[i - 1], data.steps[i]]), isFalse);
      }
    }
  });
  for (final size in [const Size(390, 844), const Size(1280, 800)]) {
    testWidgets(
      'Preview switches regions and keeps warnings at ${size.width}',
      (t) async {
        await t.binding.setSurfaceSize(size);
        addTearDown(() => t.binding.setSurfaceSize(null));
        await t.pumpWidget(
          const MaterialApp(home: SurveyPage(showTiles: false)),
        );
        await t.pumpAndSettle();
        expect(find.text('Other service roads'), findsOneWidget);
        final focus = find.byKey(const ValueKey('survey-fiu-focus'));
        expect(focus, findsOneWidget);
        await t.tap(focus);
        await t.pumpAndSettle();
        expect(focus, findsNothing);
        expect(
          find.textContaining('Do not use for navigation'),
          findsOneWidget,
        );
        await t.tap(find.byTooltip('Fit study area'));
        await t.pumpAndSettle();
        expect(focus, findsOneWidget);
        final toggle = find.byKey(const ValueKey('survey-toggle'));
        await t.ensureVisible(toggle);
        await t.tap(toggle);
        await t.pumpAndSettle();
        expect(find.text('Other service roads'), findsNothing);
        await t.tap(find.byKey(const ValueKey('survey-girne')));
        await t.pumpAndSettle();
        expect(find.text('Wheelchair access unknown'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('survey-stairs-marker')),
          findsOneWidget,
        );
        expect(find.text('Steps'), findsOneWidget);
        expect(find.text('A'), findsNothing);
        expect(find.text('B'), findsNothing);
        expect(find.textContaining('no ramp'), findsOneWidget);
        expect(find.textContaining('Other path ·'), findsOneWidget);
        await t.ensureVisible(toggle);
        await t.tap(toggle);
        await t.pumpAndSettle();
        expect(find.textContaining('Other path ·'), findsNothing);
        expect(find.text('Steps'), findsOneWidget);
        expect(
          find.textContaining('Do not use for navigation'),
          findsOneWidget,
        );
        await t.tap(find.byTooltip('Fit study area'));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('survey-fiu')));
        await t.pumpAndSettle();
        expect(find.text('Other service roads'), findsNothing);
        expect(t.takeException(), isNull);
      },
    );
  }
}
