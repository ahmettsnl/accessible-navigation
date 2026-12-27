import 'package:accessible_navigation/fiu_campus/survey_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  for (final girne in [false, true]) {
    testWidgets('Compare profiles in survey, Girne = $girne', (t) async {
      await t.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(const MaterialApp(home: SurveyPage(showTiles: false)));
      await t.pumpAndSettle();
      if (girne) {
        await t.tap(find.byKey(const ValueKey('survey-girne')));
        await t.pumpAndSettle();
      }
      final open = find.byKey(const ValueKey('survey-compare'));
      await t.ensureVisible(open);
      await t.pumpAndSettle();
      await t.tap(open);
      await t.pumpAndSettle();
      expect(find.text('Synthetic example'), findsNothing);
      expect(find.textContaining('150 m · Wide'), findsNothing);
      final demo = find.text('How routing works');
      await t.ensureVisible(demo);
      await t.pumpAndSettle();
      await t.tap(demo);
      await t.pumpAndSettle();
      expect(find.text('Synthetic example'), findsOneWidget);
      expect(find.textContaining('150 m · Wide'), findsOneWidget);
      expect(find.textContaining('Missing wheelchair access'), findsOneWidget);
      expect(
        find.text('Excluded by the stairs rule'),
        girne ? findsOneWidget : findsNothing,
      );
      const choices = {
        'Crutches': '70 m',
        'Limited mobility': '120 m',
        'Standard': '50 m',
      };
      for (final entry in choices.entries) {
        final chip = find.widgetWithText(ChoiceChip, entry.key);
        await t.ensureVisible(chip);
        await t.pumpAndSettle();
        await t.tap(chip);
        await t.pumpAndSettle();
        expect(
          find.textContaining('${entry.key} · ${entry.value} ·'),
          findsOneWidget,
        );
        if (entry.key == 'Standard') {
          expect(
            find.textContaining('Access remains unverified'),
            findsNWidgets(girne ? 2 : 1),
          );
          expect(find.textContaining('Missing '), findsNothing);
        } else {
          expect(find.text('Missing slope and clear width'), findsOneWidget);
        }
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(open, findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
