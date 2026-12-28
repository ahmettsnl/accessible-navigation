import 'package:accessible_navigation/fiu_campus/estimate_panel.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'fiu_estimated45_test.dart' show key, tap, points, reply, payload;

void main() {
  for (final (size, scale) in [
    (const Size(320, 568), 2.0),
    (const Size(640, 320), 2.0),
    (const Size(360, 720), 1.0),
    (const Size(1440, 900), 1.0),
  ]) {
    testWidgets('Consent stays readable at $size with text scale $scale', (
      t,
    ) async {
      t.view.devicePixelRatio = 1.0;
      t.view.physicalSize = size;
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      bool? choice;
      await t.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  choice = await confirmEstimate(
                    context,
                    'limited_mobility',
                    afterMissingData: true,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tap(t, find.text('Open'));
      expect(t.takeException(), isNull);
      expect(find.text('Limited mobility'), findsOneWidget);
      expect(find.textContaining('No GPS guidance'), findsOneWidget);
      final rect = t.getRect(key('estimateConsentBody'));
      expect(rect.width, lessThanOrEqualTo(504));
      expect(rect.right, lessThanOrEqualTo(size.width - 16));
      expect(rect.bottom, lessThanOrEqualTo(size.height - 16));
      expect(rect.left, greaterThanOrEqualTo(16));
      final action = key('confirmEstimate');
      final cancel = find.text('Cancel');
      expect(t.getSize(action).height, greaterThanOrEqualTo(48));
      if (scale > 1.5 || size.width < 480) {
        expect(
          t.getRect(cancel).top,
          greaterThanOrEqualTo(t.getRect(action).bottom),
        );
      }
      await tap(t, cancel);
      expect(choice, isFalse);
      await tap(t, find.text('Open'));
      await tap(t, action);
      expect(choice, isTrue);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('Escape dismisses without consent', (t) async {
    bool? choice;
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                choice = await confirmEstimate(context, 'standard');
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tap(t, find.text('Open'));
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(choice, isFalse);
  });
  testWidgets(
    'Explain a longer lower-score path only when both options exist',
    (t) async {
      final api = PilotApi(MockClient((r) async => reply(payload())));
      final options = await api.estimates(points, 110, 119, 'wheelchair');
      Widget page(List<RouteEstimate> paths) => MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: EstimatePanel(
              options: paths,
              current: paths.first.path,
              onChoose: (_) {},
            ),
          ),
        ),
      );
      await t.pumpWidget(page(options));
      expect(find.textContaining('1.88 m longer'), findsOneWidget);
      expect(find.textContaining('4.10 points lower'), findsOneWidget);
      await t.pumpWidget(page([options.first]));
      expect(find.textContaining('points lower'), findsNothing);
      expect(t.takeException(), isNull);
    },
  );
}
