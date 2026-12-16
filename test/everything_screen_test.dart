import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:list_linker/l10n/alist_translations.dart';
import 'package:list_linker/screen/everything/everything_screen.dart';
import 'package:list_linker/util/everything/everything_client.dart';
import 'package:list_linker/util/everything/everything_connection_config.dart';
import 'package:list_linker/util/everything/everything_item.dart';
import 'package:list_linker/util/everything/everything_service.dart';
import 'package:list_linker/widget/platform_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

class _Client extends EverythingClient {
  final calls = <EverythingSearchOptions>[];

  @override
  Future<EverythingSearchResult> search(
      EverythingConnectionConfig config, EverythingSearchOptions options,
      {CancelToken? cancelToken}) async {
    calls.add(options);
    return EverythingSearchResult(
        totalResults: 2,
        offset: options.offset,
        items: [
          if (options.offset == 0)
            const EverythingItem(
                name: 'notes.txt', path: r'D:\Docs', isFolder: false, size: 12)
          else
            const EverythingItem(
                name: 'Reports', path: r'D:\Docs', isFolder: true),
        ]);
  }

  @override
  Future<({String text, bool truncated})> fetchTextPreview(
          EverythingConnectionConfig config, EverythingItem item,
          {int maxBytes = 256 * 1024, CancelToken? cancelToken}) async =>
      (text: 'Preview sample', truncated: false);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Client client;
  late EverythingService service;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
    client = _Client();
    service = Get.put(EverythingService(client: client));
    service.connections.clear();
    service.history.clear();
  });
  tearDown(() {
    Get.reset();
    PlatformInfo.debugIsIOSOverride = null;
    PlatformInfo.debugIOSVersionOverride = null;
  });

  Future<void> open(WidgetTester tester, Size size,
      {bool fold = false, bool saved = true}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.reset);
    if (saved) {
      service.save(
          EverythingConnectionConfig(address: 'localhost', name: 'Media'));
    }
    await tester.pumpWidget(GetMaterialApp(
      locale: const Locale('en', 'US'),
      translations: AlistTranslations(),
      home: Builder(
          builder: (context) => MediaQuery(
                data: MediaQuery.of(context).copyWith(displayFeatures: [
                  if (fold)
                    const DisplayFeature(
                      bounds: Rect.fromLTWH(350, 0, 20, 640),
                      type: DisplayFeatureType.fold,
                      state: DisplayFeatureState.postureHalfOpened,
                    ),
                ]),
                child: const EverythingScreen(),
              )),
    ));
    await tester.pumpAndSettle();
    if (saved) {
      await tester.tap(find.text('Media'));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('add and test a server before saving without an Alist login',
      (tester) async {
    await open(tester, const Size(360, 640), saved: false);
    await tester.tap(find.text('Add server'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'localhost:8080');
    await tester.tap(find.text('Test connection'));
    await tester.pumpAndSettle();
    expect(service.connections, isEmpty);
    expect(find.text('Connected · 2 items'), findsOneWidget);
    await tester.tap(find.text('Connect and save'));
    await tester.pumpAndSettle();
    expect(service.connections.single.baseUri.port, 8080);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('narrow search restores results and can jump to a file location',
      (tester) async {
    await open(tester, const Size(320, 568));
    await tester.enterText(find.byType(EditableText), 'old');
    await tester.enterText(find.byType(EditableText), 'notes');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(client.calls.map((call) => call.query), ['', 'notes']);
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(client.calls.last.offset, 1);
    await tester.tap(find.text('Reports'));
    await tester.pumpAndSettle();
    expect(client.calls.last.parentFolder, r'D:\Docs\Reports');
    final callsBeforeBack = client.calls.length;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(client.calls.length, callsBeforeBack);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('Reports'), findsNothing);
    await tester.tap(find.text('notes.txt'));
    await tester.pumpAndSettle();
    expect(client.calls.last.parentFolder, r'D:\Docs');
    final callsBeforeFileBack = client.calls.length;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(client.calls.length, callsBeforeFileBack);
    expect(find.text('notes.txt'), findsOneWidget);
    await tester.longPress(find.text('notes.txt').first);
    await tester.pumpAndSettle();
    expect(find.text('Preview sample'), findsOneWidget);
    expect(find.byType(AppSearchField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final fold in [false, true]) {
    testWidgets('location stays beside results, fold=$fold', (tester) async {
      await open(tester, Size(fold ? 720 : 1120, 640), fold: fold);
      await tester.tap(find.text('notes.txt'));
      await tester.pumpAndSettle();
      expect(client.calls.last.parentFolder, r'D:\Docs');
      await tester.longPress(find.text('notes.txt').first);
      await tester.pumpAndSettle();
      expect(find.text('Preview sample'), findsOneWidget);
      expect(find.byType(AppSearchField), findsOneWidget);
      if (fold) {
        expect(tester.getTopRight(find.byType(AppSearchField)).dx,
            lessThanOrEqualTo(350));
        expect(tester.getTopLeft(find.text('Preview sample')).dx,
            greaterThanOrEqualTo(370));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('iOS uses the platform search control', (tester) async {
    PlatformInfo.debugIsIOSOverride = true;
    PlatformInfo.debugIOSVersionOverride = 18;
    await open(tester, const Size(390, 844));
    expect(find.byType(AdaptiveTextField), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'report');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(client.calls.last.query, 'report');
    expect(tester.takeException(), isNull);
  });
}
