import 'dart:async';

import 'package:accessible_navigation/fiu_campus/assistance.dart';
import 'package:accessible_navigation/fiu_campus/check_in.dart';
import 'package:accessible_navigation/fiu_campus/main.dart' as campus;
import 'package:accessible_navigation/fiu_campus/route_watch.dart';
import 'package:accessible_navigation/fiu_pilot/api.dart';
import 'package:accessible_navigation/fiu_pilot/campus_location.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

const _phone = '+15550100101';
const _person = (name: 'Test contact', phone: _phone);
const _minute = Duration(minutes: 1);
final _start = DateTime.utc(2026, 12, 1);
CampusFix _sample(int sec, {double metres = 0, double accuracy = 5}) =>
    CampusFix(
      35 + metres / 111195,
      33,
      accuracy,
      _start.add(Duration(seconds: sec)),
    );

Future<void> _tap(WidgetTester t, String text) async {
  final f = find.text(text);
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  expect(f.hitTestable(), findsOneWidget);
  await t.tap(f);
  await t.pumpAndSettle();
}

class _Example {
  final actions = <Uri>[];
  int reads = 0, lookups = 0;
  bool supported = true;
  Future<void> open(
    WidgetTester t, {
    bool guest = false,
    ContactReader? contact,
    LocationReader? gps,
  }) async {
    await t.pumpWidget(
      MaterialApp(
        home: AssistancePage(
          readContact: guest
              ? null
              : contact ??
                    () async {
                      lookups++;
                      return _person;
                    },
          readFix:
              gps ??
              () async {
                reads++;
                return CampusFix(35.33, 33.36, 6, DateTime.now());
              },
          openApp: (u) async {
            actions.add(u);
            return supported;
          },
        ),
      ),
    );
    await t.pumpAndSettle();
  }
}

void main() {
  test('Only simple telephone numbers, no USSD or URI parameters', () {
    expect(helpNumber(' +1 (555) 010-0101 '), _phone);
    for (final value in [
      '',
      '12',
      '#21#',
      '*1234567',
      '1234567?body=x',
      '1234567,1',
      '1234567;ext=1',
      '1234567890123456',
    ]) {
      expect(helpNumber(value), isNull);
    }
  });
  test(
    'Off stays off and a continuous cluster triggers only at the interval',
    () {
      final w = StillnessWindow();
      for (final sec in [0, 15, 30, 45, 60]) {
        final f = _sample(sec);
        expect(w.observe(f, f.measuredAt, Duration.zero), isFalse);
      }
      expect(w.hasSignal, isFalse);
      for (final sec in [70, 85, 100, 115, 129, 130, 131]) {
        final f = _sample(sec, metres: sec % 3.0);
        expect(w.observe(f, f.measuredAt, _minute), sec == 130);
      }
    },
  );
  test('Movement, gaps, stale or weak fixes do not imply inactivity', () {
    final w = StillnessWindow();
    bool step(int s, {double y = 0, double accuracy = 5, int age = 0}) {
      final f = _sample(s, metres: y, accuracy: accuracy);
      return w.observe(f, f.measuredAt.add(Duration(seconds: age)), _minute);
    }

    for (final s in [0, 15, 30, 45]) {
      expect(step(s), isFalse);
    }
    expect(step(60, y: 18), isFalse);
    expect(w.elapsed, Duration.zero);
    expect(step(75, y: 19), isFalse);
    expect(step(75, y: 19), isFalse);
    expect(w.elapsed.inSeconds, 15);
    expect(step(110, y: 19), isFalse);
    expect(w.elapsed, Duration.zero);
    expect(step(120, y: 20, accuracy: 18), isFalse);
    expect(w.hasSignal, isFalse);
    expect(step(135, age: 26), isFalse);
    expect(w.hasSignal, isFalse);
  });
  testWidgets('Guest SOS works even if the route network is empty', (t) async {
    final client = MockClient((_) async => http.Response('[]', 200));
    addTearDown(client.close);
    await t.pumpWidget(
      MaterialApp(home: campus.PilotPage(showTiles: false, transport: client)),
    );
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('openSOS')));
    await t.pumpAndSettle();
    expect(find.text('SOS assistance'), findsOneWidget);
    expect(find.text('Use saved emergency contact'), findsNothing);
  });
  testWidgets(
    'Practice can be cancelled or completed without GPS, contacts or apps',
    (t) async {
      await t.binding.setSurfaceSize(const Size(360, 740));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final s = _Example();
      await s.open(t);
      await _tap(t, 'Try check-in demo');
      await _tap(t, 'Cancel demo');
      await t.pump(const Duration(seconds: 6));
      expect(find.text('Are you okay?'), findsNothing);
      await _tap(t, 'Try check-in demo');
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      await _tap(t, 'Preview SOS');
      expect(find.text('SOS preview'), findsOneWidget);
      await _tap(t, 'End practice');
      expect(s.actions, isEmpty);
      expect(s.reads + s.lookups, 0);
    },
  );
  testWidgets(
    'Contact is opt-in. Cancel prevents launch and phone never includes a pin',
    (t) async {
      final s = _Example();
      await s.open(t);
      expect(s.lookups, 0);
      await _tap(t, 'Use saved emergency contact');
      expect(find.text(_person.name), findsOneWidget);
      await _tap(t, 'Add my location');
      await _tap(t, 'Call contact');
      await _tap(t, 'Cancel');
      expect(s.actions, isEmpty);
      await _tap(t, 'Call contact');
      await _tap(t, 'Open phone');
      expect(s.actions.single.toString(), 'tel:$_phone');
      await t.pumpWidget(const SizedBox.shrink());
    },
  );
  testWidgets(
    'SMS shares only the confirmed text and an optional recent reading',
    (t) async {
      final s = _Example();
      await s.open(t, guest: true);
      await t.enterText(find.byKey(const ValueKey('sosNumber')), _phone);
      await t.pumpAndSettle();
      await _tap(t, 'Prepare SMS');
      await _tap(t, 'Open messages');
      expect(s.reads, 0);
      expect(s.actions.single.queryParameters['body'], helpMessage(null));
      await _tap(t, 'Add my location');
      await _tap(t, 'Prepare SMS');
      expect(s.actions, hasLength(1));
      await _tap(t, 'Open messages');
      expect(s.actions.last.scheme, 'sms');
      expect(s.actions.last.path, _phone);
      expect(
        s.actions.last.queryParameters['body'],
        contains('35.330000, 33.360000'),
      );
      await _tap(t, 'Remove location');
      s.supported = false;
      await _tap(t, 'Prepare SMS');
      await _tap(t, 'Open messages');
      expect(s.actions.last.queryParameters['body'], helpMessage(null));
      expect(find.textContaining('Could not open the app'), findsOneWidget);
    },
  );
  testWidgets('Expired pin during confirmation blocks old draft', (t) async {
    final s = _Example();
    await s.open(t);
    await _tap(t, 'Use saved emergency contact');
    await _tap(t, 'Add my location');
    await _tap(t, 'Prepare SMS');
    await t.pump(const Duration(seconds: 61));
    await _tap(t, 'Open messages');
    expect(s.actions, isEmpty);
    expect(find.textContaining('Location expired'), findsOneWidget);
  });
  testWidgets('A slow profile cannot overwrite a manually typed phone number', (
    t,
  ) async {
    final result = Completer<HelpContact?>();
    final s = _Example();
    await s.open(t, contact: () => result.future);
    await _tap(t, 'Use saved emergency contact');
    await t.enterText(find.byKey(const ValueKey('sosNumber')), '123456789');
    result.complete(_person);
    await t.pumpAndSettle();
    expect(find.text('123456789'), findsOneWidget);
    expect(find.text(_person.name), findsNothing);
  });
  testWidgets('A stopped location request cannot add a pin later', (t) async {
    final request = Completer<CampusFix>();
    final s = _Example();
    await s.open(t, gps: () => request.future);
    await _tap(t, 'Add my location');
    await _tap(t, 'Cancel location request');
    request.complete(CampusFix(35, 33, 7, DateTime.now()));
    await t.pumpAndSettle();
    expect(find.text('Remove location'), findsNothing);
    expect(s.actions, isEmpty);
  });
  for (final help in [false, true]) {
    testWidgets(
      'Foreground check-in stops GPS and waits for the user, help=$help',
      (t) async {
        final stream = StreamController<CampusFix>.broadcast();
        addTearDown(stream.close);
        var now = _start;
        var lookups = 0;
        await t.pumpWidget(
          MaterialApp(
            home: RouteWatchPage(
              route: const Journey(
                [
                  StopPoint(1, 'A', LatLng(35, 33)),
                  StopPoint(2, 'B', LatLng(35.001, 33)),
                ],
                111,
                [],
              ),
              destination: 'B',
              profile: 'Standard',
              nearNetwork: (_) => true,
              readings: () => stream.stream,
              clock: () => now,
              readContact: () async {
                lookups++;
                return _person;
              },
              recalculate: (_) => throw StateError('unexpected route request'),
            ),
          ),
        );
        await t.pumpAndSettle();
        await _tap(t, '1 min');
        await _tap(t, 'Start tracking');
        for (final s in [0, 15, 30, 45, 60]) {
          if (s == 30 && !help) {
            t.binding.handleAppLifecycleStateChanged(
              AppLifecycleState.inactive,
            );
            await t.pumpAndSettle();
            expect(stream.hasListener, isTrue);
            t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
            await t.pumpAndSettle();
            expect(find.text('Little movement · 15 / 60 s'), findsOneWidget);
          }
          now = _sample(s).measuredAt;
          stream.add(_sample(s));
          await t.pumpAndSettle();
          expect(
            find.text('Are you okay?'),
            s == 60 ? findsOneWidget : findsNothing,
          );
        }
        expect(stream.hasListener, isFalse);
        await t.pump(const Duration(minutes: 2));
        expect(find.text('Are you okay?'), findsOneWidget);
        await _tap(t, help ? 'Open SOS options' : 'I’m okay');
        expect(
          find.text('SOS assistance'),
          help ? findsOneWidget : findsNothing,
        );
        expect(lookups, 0);
        expect(stream.hasListener, isFalse);
      },
    );
  }
}
