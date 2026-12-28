import 'dart:convert';
import 'dart:io';

import 'package:accessible_navigation/app_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Android launcher uses the EngelsizRota display name', () {
    expect(AppText.appName, 'EngelsizRota');
    final xml = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(xml, contains('android:label="${AppText.appName}"'));
  });

  test('Browser tab, loading screen and installed web app share one name', () {
    final index = File('web/index.html').readAsStringSync();
    final manifest = jsonDecode(File('web/manifest.json').readAsStringSync());
    expect(index, contains('<title>${AppText.appName}</title>'));
    expect(index, contains('<h1>${AppText.appName}</h1>'));
    expect(
      index,
      contains(
        'name="apple-mobile-web-app-title" content="${AppText.appName}"',
      ),
    );
    expect(manifest['name'], AppText.appName);
    expect(manifest['short_name'], AppText.appName);
  });
}
