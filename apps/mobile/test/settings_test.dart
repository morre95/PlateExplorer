import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plate_explorer/features/scanner/plate_reader.dart';
import 'package:plate_explorer/features/settings/app_settings.dart';
import 'package:plate_explorer/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Preferences extends Fake implements SharedPreferencesAsync {
  final values = <String, Object?>{};

  @override
  Future<Map<String, Object?>> getAll({Set<String>? allowList}) async => values;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;
}

const camera = MethodChannel('plate_explorer/camera');

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test(
    'Retired engines use the default and preserve other preferences',
    () async {
      final prefs = _Preferences();
      for (final name in ['mlKit', 'yoloMlKit']) {
        prefs.values.addAll({
          'engine': name,
          'language': 'sv',
          'confirmation': 'weighted',
        });
        final settings = await AppSettings.load(prefs);
        expect(settings.engine, ScannerEngine.yoloFastPlate);
        expect(settings.language, AppLanguage.sv);
        expect(settings.confirmation, ConfirmationMode.weighted);
      }
    },
  );

  test('Unknown and disabled engines cannot be selected or restored', () async {
    final prefs = _Preferences();
    for (final name in ['removed', 'custom', 'customOcr']) {
      prefs.values.addAll({'engine': name, 'language': 'unsupported'});
      final settings = await AppSettings.load(prefs);
      expect(settings.language, AppLanguage.system);
      expect(settings.engine, ScannerEngine.yoloFastPlate);
      await settings.setEngine(ScannerEngine.custom);
      await settings.setEngine(ScannerEngine.customOcr);
      expect(settings.engine, ScannerEngine.yoloFastPlate);
    }
  });

  testWidgets(
    'Swedish system language, engine choices and saved English override',
    (tester) async {
      tester.view.physicalSize = const Size(360, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = const [Locale('sv', 'SE')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      final prefs = _Preferences();
      final settings = await AppSettings.load(prefs);
      await tester.pumpWidget(PlateExplorer(settings: settings));
      await tester.pumpAndSettle();
      expect(find.text('Starta kameran'), findsOneWidget);
      expect(find.text('YOLO + Fast Plate OCR'), findsOneWidget);
      expect(find.text('Tre i rad'), findsOneWidget);
      await tap(tester, find.byTooltip('Inställningar'));
      expect(find.text('Utvecklarinställningar'), findsOneWidget);
      final tiles = tester.widgetList<RadioListTile<ScannerEngine>>(
        find.byType(RadioListTile<ScannerEngine>),
      );
      expect(tiles.map((tile) => (tile.value, tile.enabled)), [
        (ScannerEngine.yoloFastPlate, true),
        (ScannerEngine.yoloPerspective, true),
        (ScannerEngine.custom, false),
        (ScannerEngine.customOcr, false),
      ]);
      expect(find.textContaining('Standardläge'), findsOneWidget);
      expect(find.text('Inte tillgänglig än'), findsNWidgets(2));
      await tap(tester, find.text('Egen tränad modell'));
      await tap(tester, find.text('Egen tränad modell + egen tränad OCR'));
      expect(settings.engine, ScannerEngine.yoloFastPlate);
      await tap(
        tester,
        find.textContaining('perspektivkorrigering (experimentellt läge)'),
      );
      expect(settings.engine, ScannerEngine.yoloPerspective);
      await tap(tester, find.text('YOLO + Fast Plate OCR'));
      await tester.drag(find.byType(ListView), const Offset(0, 600));
      await tester.pumpAndSettle();
      await tap(tester, find.byType(DropdownButton<AppLanguage>));
      await tap(tester, find.text('English').last);
      expect(find.text('Developer settings'), findsOneWidget);
      expect(
        find.textContaining('perspective correction (experimental)'),
        findsOneWidget,
      );
      expect(find.text('Not yet available'), findsNWidgets(2));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Start camera'), findsOneWidget);
      expect(find.text('YOLO + Fast Plate OCR'), findsOneWidget);
      tester.view.physicalSize = const Size(740, 360);
      await tester.pumpAndSettle();
      expect(find.text('Start camera').hitTestable(), findsOneWidget);
      expect(prefs.values, {'engine': 'yoloFastPlate', 'language': 'en'});
      final saved = await AppSettings.load(prefs);
      expect(saved.engine, ScannerEngine.yoloFastPlate);
      expect(saved.language, AppLanguage.en);
    },
  );

  testWidgets('Weighted voting is opt-in and remembered across both engines', (
    tester,
  ) async {
    final prefs = _Preferences();
    prefs.values['confirmation'] = 'unknown';
    final settings = await AppSettings.load(prefs);
    expect(settings.confirmation, ConfirmationMode.consecutive);
    await tester.pumpWidget(PlateExplorer(settings: settings));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Settings'));
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Confidence-weighted voting'));
    expect(settings.confirmation, ConfirmationMode.weighted);
    await tap(tester, find.textContaining('with perspective correction'));
    expect(settings.engine, ScannerEngine.yoloPerspective);
    expect(settings.confirmation, ConfirmationMode.weighted);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Confidence-weighted voting'), findsOneWidget);
    final saved = await AppSettings.load(prefs);
    expect(saved.engine, ScannerEngine.yoloPerspective);
    expect(saved.confirmation, ConfirmationMode.weighted);
    await saved.setEngine(ScannerEngine.yoloFastPlate);
    expect(saved.confirmation, ConfirmationMode.weighted);
  });

  testWidgets(
    'Permission errors follow language changes, with English fallback',
    (tester) async {
      tester.platformDispatcher.localesTestValue = const [Locale('fr')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        camera,
        (_) async => false,
      );
      final settings = await AppSettings.load(_Preferences());
      await tester.pumpWidget(PlateExplorer(settings: settings));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Start camera'));
      expect(find.textContaining('Allow camera access'), findsOneWidget);
      await settings.setLanguage(AppLanguage.sv);
      await tester.pumpAndSettle();
      expect(find.textContaining('Tillåt kamera'), findsOneWidget);
    },
  );

  testWidgets(
    'Switching engines recreates the camera and resets confirmations',
    (tester) async {
      final prefs = _Preferences();
      final settings = await AppSettings.load(prefs);
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(camera, (_) async => true);
      final sessions = <int, Object?>{};
      messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
        call,
      ) async {
        final args = call.arguments as Map;
        if (call.method == 'create') {
          final bytes = args['params'] as Uint8List;
          final id = args['id'] as int;
          sessions[id] = const StandardMessageCodec().decodeMessage(
            ByteData.sublistView(bytes),
          );
          return id;
        }
        return null;
      });
      Future<void> event(
        String method,
        int id,
        int ms, {
        String text = 'ABC123',
        String? rejection,
      }) async {
        final call = MethodCall(method, {
          'id': id,
          'ms': ms,
          'lines': [text],
          'rejection': rejection,
          'observations': [
            if (rejection == null)
              {
                'text': text,
                'box': [40.0, 60.0, 200.0, 40.0],
                'scores': List.filled(text.length, 0.95),
              },
          ],
          'detected': true,
          'code': 'engine',
        });
        await messenger.handlePlatformMessage(
          camera.name,
          camera.codec.encodeMethodCall(call),
          (_) {},
        );
        await tester.pump();
      }

      await tester.pumpWidget(PlateExplorer(settings: settings));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Start camera'));
      expect(sessions.values, ['yoloFastPlate']);
      final first = sessions.keys.single;
      for (final ms in [0, 120, 240]) {
        await event('frame', first, ms, text: 'ST38026');
      }
      expect(find.text('ST 38026'), findsOneWidget);
      await event('frame', first, 360);
      await event('frame', first, 480);
      expect(find.text('Checking plate · 2/3'), findsOneWidget);
      await tap(tester, find.byTooltip('Settings'));
      expect(find.byType(AndroidView, skipOffstage: false), findsNothing);
      await tap(tester, find.textContaining('with perspective correction'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(sessions.values, ['yoloFastPlate', 'yoloPerspective']);
      final second = sessions.keys.last;
      await event('frame', first, 300);
      await event('frame', second, 400);
      expect(find.text('Checking plate · 1/3'), findsOneWidget);
      await event('frame', second, 500);
      await event('frame', second, 600);
      expect(find.text('ABC 123'), findsOneWidget);
      expect(prefs.values, {'engine': 'yoloPerspective'});
      await tap(tester, find.byTooltip('Settings'));
      await tester.drag(find.byType(ListView), const Offset(0, -600));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Confidence-weighted voting'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      final third = sessions.keys.last;
      expect(sessions[third], 'yoloPerspective');
      expect(find.text('ABC 123'), findsNothing);
      await event('frame', third, 700, rejection: 'corners');
      expect(find.textContaining('Four corners not found'), findsOneWidget);
      await event('frame', third, 800, rejection: 'quality');
      expect(find.textContaining('Low image quality'), findsOneWidget);
      await event('frame', third, 900);
      await event('frame', third, 1000, text: 'ABC128');
      await event('frame', third, 1100);
      expect(find.text('Collecting reads · 2/3'), findsOneWidget);
      await event('frame', third, 1200, text: 'ABG123');
      expect(find.text('ABC 123'), findsOneWidget);
      expect(find.text('Confirmed by character voting'), findsOneWidget);
      await tap(tester, find.byTooltip('Settings'));
      await tap(tester, find.text('YOLO + Fast Plate OCR'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(sessions[sessions.keys.last], 'yoloFastPlate');
      expect(settings.confirmation, ConfirmationMode.weighted);
      expect(find.text('ABC 123'), findsNothing);
      expect(settings.extended, isFalse);
      for (final ms in [1300, 1420, 1540]) {
        await event('frame', sessions.keys.last, ms, text: 'EK76832');
      }
      expect(find.text('EK 76832'), findsOneWidget);
      await tap(tester, find.byTooltip('Settings'));
      await tap(tester, find.text('More plate formats'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect((await AppSettings.load(prefs)).extended, isTrue);
      expect(find.text('EK 76832'), findsNothing);
      for (final ms in [1700, 1800, 1900]) {
        await event('frame', sessions.keys.last, ms, text: '7TECKEN');
      }
      expect(find.text('7TECKEN'), findsOneWidget);
      await tap(tester, find.byTooltip('Settings'));
      await tap(tester, find.text('More plate formats'));
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('7TECKEN'), findsNothing);
      await event('failure', sessions.keys.last, 2000);
      expect(
        find.text('Could not load the plate recognition engine.'),
        findsOneWidget,
      );
      expect(find.text('Start camera'), findsOneWidget);
    },
  );
}
