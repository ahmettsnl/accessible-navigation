import 'package:accessible_navigation/fiu_account/auth_api.dart';
import 'package:accessible_navigation/fiu_account/navigation_profile.dart';
import 'package:accessible_navigation/fiu_reports/report_demo.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Finder key(String value) => find.byKey(ValueKey(value));
Future<void> tap(WidgetTester t, Finder target) async {
  await Scrollable.ensureVisible(t.element(target), alignment: .5);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> size(WidgetTester t, double width) async {
  await t.binding.setSurfaceSize(Size(width, 780));
  addTearDown(() => t.binding.setSurfaceSize(null));
}

Widget app(Widget child, double scale) => MaterialApp(
  home: Builder(
    builder: (ctx) => MediaQuery(
      data: MediaQuery.of(ctx).copyWith(textScaler: TextScaler.linear(scale)),
      child: child,
    ),
  ),
);

Widget profile() {
  final api = AuthApi(
    MockClient((request) async {
      expect(request.method, 'GET');
      return http.Response('{"profile":null}', 200);
    }),
  );
  addTearDown(api.client.close);
  return NavigationProfilePage(
    store: NavigationStore(
      api,
      const Session(
        'test',
        'user@example.org',
        'Test Student',
        'User',
        'wheelchair',
      ),
    ),
    area: 1,
    places: () async => {1: 'Main gate'},
    onExpired: () {},
  );
}

void main() {
  testWidgets('Draft and dropdown survive a window resize without saving', (
    t,
  ) async {
    await size(t, 1280);
    await t.pumpWidget(app(profile(), 1));
    await t.pumpAndSettle();
    final a = find.text('Your details'), b = find.text('Emergency contact');
    expect(t.getTopLeft(b).dx, greaterThan(t.getTopRight(a).dx));
    await t.enterText(key('nav-address'), 'Campus gate');
    await tap(t, key('nav-disability_type'));
    await t.binding.setSurfaceSize(const Size(360, 720));
    await t.pumpAndSettle();
    expect(t.getTopLeft(b).dy, greaterThan(t.getBottomLeft(a).dy));
    expect(find.text('Campus gate'), findsOneWidget);
    expect(key('disability-choice-Crutches user'), findsOneWidget);
    await tap(t, key('disability-choice-Crutches user'));
    expect(find.text('Crutches user'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('Large type stacks report and routes even in a wide window', (
    t,
  ) async {
    await size(t, 1280);
    await t.pumpWidget(app(const ReportDemo(), 1.6));
    await t.pumpAndSettle();
    expect(
      t.getTopLeft(find.text('Compare routes')).dy,
      greaterThan(t.getBottomLeft(find.text('Submit sample report')).dy),
    );
    expect(t.takeException(), isNull);
  });
  testWidgets(
    'Desktop report explains the selected profile and clears the block',
    (t) async {
      await size(t, 1280);
      await t.pumpWidget(app(const ReportDemo(), 1));
      expect(
        t.getTopLeft(find.text('Compare routes')).dx,
        greaterThan(t.getTopRight(find.text('Sample report')).dx),
      );
      await tap(t, find.text('Submit sample report'));
      await tap(t, find.text('Approve'));
      await tap(t, key('impact-profile_block'));
      await tap(t, key('affected-wheelchair'));
      await tap(t, key('confirmReview'));
      expect(find.textContaining('blocked for this profile'), findsOneWidget);
      await tap(t, key('demo-standard'));
      expect(find.textContaining('direct path costs less'), findsOneWidget);
      await tap(t, key('demo-wheelchair'));
      await tap(t, find.text('Resolve'));
      await tap(t, key('confirmReview'));
      expect(find.textContaining('blocked for this profile'), findsNothing);
      expect(find.text('Wheelchair · Direct path'), findsOneWidget);
    },
  );
  testWidgets('Small screen can reach profile validation with larger text', (
    t,
  ) async {
    await size(t, 320);
    await t.pumpWidget(app(profile(), 1.4));
    await t.pumpAndSettle();
    await tap(t, key('save-navigation'));
    expect(find.textContaining('Enter 2 to'), findsWidgets);
    expect(t.takeException(), isNull);
  });
  testWidgets('Narrow report retains the selected profile on resize', (
    t,
  ) async {
    await size(t, 320);
    await t.pumpWidget(app(const ReportDemo(), 1.4));
    await tap(t, key('demo-crutches'));
    await t.binding.setSurfaceSize(const Size(1200, 780));
    await t.pumpAndSettle();
    expect(find.text('Crutches · Direct path'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('Tripling the direct cost explains the 70 unit detour', (
    t,
  ) async {
    await size(t, 1050);
    await t.pumpWidget(app(const ReportDemo(), 1));
    await tap(t, find.text('Submit sample report'));
    await tap(t, find.text('Approve'));
    await tap(t, key('impact-cost_penalty'));
    await tap(t, key('affected-wheelchair'));
    await tap(t, find.text('×3.0'));
    await tap(t, key('confirmReview'));
    expect(find.text('Direct path: 120 · Detour: 70'), findsOneWidget);
    expect(find.textContaining('detour costs less'), findsOneWidget);
    await tap(t, key('demo-standard'));
    expect(find.text('Direct path: 40 · Detour: 70'), findsOneWidget);
    expect(find.textContaining('direct path costs less'), findsOneWidget);
  });
}
