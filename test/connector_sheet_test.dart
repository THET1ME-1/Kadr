import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kadr/l10n/locale_controller.dart';
import 'package:kadr/l10n/strings.dart';
import 'package:kadr/models/social.dart';
import 'package:kadr/screens/settings/connector_sheet.dart';
import 'package:kadr/services/social/social_controller.dart';
import 'package:kadr/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _url = 'https://kadr-social.badzoff.workers.dev/mcp/0123456789abcdef0123456789abcdef0123456789abcdef';

/// Сервер ссылки коннектора: выдача, отзыв, состояние.
MockClient _server() {
  var active = false;
  return MockClient((request) async {
    if (!request.url.path.endsWith('/cloud/connector')) {
      return http.Response('{"error":"not_found"}', 404);
    }
    switch (request.method) {
      case 'POST':
        active = true;
        return http.Response(jsonEncode({'url': _url}), 200);
      case 'DELETE':
        active = false;
        return http.Response('{"ok":true}', 200);
      default:
        return http.Response(jsonEncode({'active': active}), 200);
    }
  });
}

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.dark(AppTheme.defaultSeed),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showConnectorSheet(context),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SocialController.instance.debugSetSession(
      const SocialUser(
        id: 'me',
        displayName: 'Кинолюб',
        avatarVer: 0,
        friendCode: 'K7QM2X',
      ),
    );
  });

  testWidgets('выдать ссылку, увидеть её один раз, отозвать', (tester) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => LocaleController.instance.setCode('ru'));

    await http.runWithClient(() async {
      await _open(tester);
      expect(find.text(tr('cloud_link_get')), findsOneWidget);

      await tester.tap(find.text(tr('cloud_link_get')));
      await tester.pumpAndSettle();
      expect(find.text(_url), findsOneWidget);
      expect(find.text(tr('cloud_link_copy')), findsOneWidget);

      await tester.tap(find.text(tr('cloud_link_revoke')));
      await tester.pumpAndSettle();
      expect(find.text(_url), findsNothing);
      expect(find.text(tr('cloud_link_get')), findsOneWidget);
    }, _server);
  });

  for (final code in ['ru', 'en', 'de', 'fr', 'es', 'it', 'pt']) {
    testWidgets('лист коннектора на 320 dp: $code', (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.runAsync(() => LocaleController.instance.setCode(code));

      await http.runWithClient(() async {
        await _open(tester);
        await tester.tap(find.text(tr('cloud_link_get')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(tr('cloud_link_revoke')), findsOneWidget);
      }, _server);
    });
  }
}
