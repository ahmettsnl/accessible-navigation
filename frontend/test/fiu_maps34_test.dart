import 'package:accessible_navigation/fiu_campus/satellite_layer.dart';
import 'package:accessible_navigation/fiu_campus/traffic_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('Girne overview keeps a separate centre without a campus pin', () {
    final campus = fiuTrafficUri(wider: false).queryParameters;
    final region = fiuTrafficUri(wider: true).queryParameters;
    expect(region.containsKey('pin'), isFalse);
    expect(campus['pin'], '1');
    expect(region['lon'], isNot(campus['lon']));
    expect(int.parse(region['zoom']!), lessThan(int.parse(campus['zoom']!)));
  });

  test(
    'Only the FIU view uses a pin. Both views use fixed public coordinates',
    () {
      for (final wider in [false, true]) {
        final uri = fiuTrafficUri(wider: wider);
        expect(uri.origin, 'https://embed.waze.com');
        expect(uri.path, '/iframe');
        expect(
          uri.queryParameters,
          wider
              ? const {'zoom': '12', 'lat': '35.333', 'lon': '33.338'}
              : const {
                  'zoom': '15',
                  'lat': '35.329921',
                  'lon': '33.361406',
                  'pin': '1',
                },
        );
      }
    },
  );

  test('No stretched EOX at campus scale, imagery URL uses XYZ', () {
    expect(fiuImageryTemplate('  '), fiuSatelliteUrl);
    expect(fiuPlanAt(15.99, hasKey: false), isFalse);
    expect(fiuPlanAt(16, hasKey: false), isTrue);
    expect(fiuPlanAt(20, hasKey: true), isFalse);
    expect(
      fiuImageryTemplate('sample&value'),
      'https://api.maptiler.com/tiles/satellite-v2/{z}/{x}/{y}.jpg?key=sample%26value',
    );
  });

  testWidgets('Open in app, change scale, refresh and return', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 600);
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              const Text('A to B'),
              Builder(
                builder: (context) => TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    builder: (_) => FiuTrafficLink(
                      mapBuilder: (uri) =>
                          Text("Zoom ${uri.queryParameters['zoom']}"),
                    ),
                  ),
                  child: const Text('Map view'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    await t.tap(find.text('Map view'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('fiuTraffic')));
    await t.pumpAndSettle();
    expect(find.byType(FiuTrafficPage), findsOneWidget);
    expect(find.text('Zoom 15'), findsOneWidget);
    await t.tap(find.text('Girne area'));
    await t.pumpAndSettle();
    expect(find.text('Zoom 12'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('trafficReload')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('traffic-map-2')), findsOneWidget);
    expect(find.text('Zoom 12'), findsOneWidget);
    await t.tap(find.text('FIU campus'));
    await t.pumpAndSettle();
    expect(find.text('Zoom 15'), findsOneWidget);
    expect(find.text('Zoom 12'), findsNothing);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('A to B'), findsOneWidget);
    expect(find.byKey(const ValueKey('fiuTraffic')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('Plan credit explains the close view', (t) async {
    await t.pumpWidget(
      const MaterialApp(home: Scaffold(body: SatelliteCredit(plan: true))),
    );
    expect(find.textContaining('ArchiMap'), findsOneWidget);
    expect(find.textContaining('Sentinel-2'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
