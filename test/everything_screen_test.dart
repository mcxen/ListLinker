import 'dart:async';
import 'dart:ui'
    show
        DisplayFeature,
        DisplayFeatureState,
        DisplayFeatureType,
        PointerDeviceKind;

import 'package:adaptive_platform_ui/adaptive_platform_ui.dart';
import 'package:dio/dio.dart';
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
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
  Completer<void>? pendingFolder;
  bool largeDirectory = false;
  CancelToken? lastToken;

  @override
  Future<EverythingSearchResult> search(
      EverythingConnectionConfig config, EverythingSearchOptions options,
      {CancelToken? cancelToken}) async {
    calls.add(options);
    lastToken = cancelToken;
    if (options.parentFolder != null) {
      if (pendingFolder != null) await pendingFolder!.future;
      if (largeDirectory) {
        return EverythingSearchResult(
          totalResults: 300,
          offset: options.offset,
          items: List.generate(options.count, (index) {
            final position = index + options.offset;
            return EverythingItem(
              name: position == 158 ? 'notes.txt' : 'file-$position.txt',
              path: r'D:\Docs',
              isFolder: false,
            );
          }),
        );
      }
      return EverythingSearchResult(
        totalResults: 2,
        offset: options.offset,
        items: const [
          EverythingItem(name: 'notes.txt', path: r'D:\Docs', isFolder: false),
          EverythingItem(
              name: 'sibling.txt', path: r'D:\Docs', isFolder: false),
        ],
      );
    }
    if (options.query == 'long') {
      return EverythingSearchResult(
        totalResults: 40,
        offset: 0,
        items: List.generate(
            40,
            (index) => EverythingItem(
                  name: index == 15 ? 'notes.txt' : 'match-$index.txt',
                  path: r'D:\Docs',
                  isFolder: false,
                )),
      );
    }
    if (options.query == 'media') {
      return const EverythingSearchResult(
        totalResults: 2,
        offset: 0,
        items: [
          EverythingItem(
              name: 'image-one.png', path: r'D:\Media', isFolder: false),
          EverythingItem(
              name: 'image-two.jpg', path: r'D:\Media', isFolder: false),
        ],
      );
    }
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
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('notes'), findsOneWidget);
    expect(find.text('sibling.txt'), findsNothing);
    await tester.tap(find.text('notes.txt'));
    await tester.pumpAndSettle();
    expect(client.calls.last.parentFolder, r'D:\Docs');
    final callsBeforeFileBack = client.calls.length;
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(client.calls.length, callsBeforeFileBack);
    expect(find.text('notes.txt'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('sibling.txt'), findsNothing);
    await tester.longPress(find.text('notes.txt').first);
    await tester.pumpAndSettle();
    expect(find.text('Preview sample'), findsOneWidget);
    expect(find.byType(AppSearchField), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'system back discards a late folder response and restores the query',
      (tester) async {
    await open(tester, const Size(390, 720));
    await tester.enterText(find.byType(EditableText), 'notes');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    client.pendingFolder = Completer<void>();
    await tester.tap(find.text('notes.txt'));
    await tester.pump();
    final token = client.lastToken!;
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(token.isCancelled, isTrue);
    client.pendingFolder!.complete();
    await tester.pumpAndSettle();
    expect(find.text('notes'), findsOneWidget);
    expect(find.text('sibling.txt'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(client.calls, hasLength(3));
  });

  testWidgets(
      'sibling tap previews without another folder visit and back cancels debounce',
      (tester) async {
    await open(tester, const Size(390, 720));
    await tester.tap(find.text('notes.txt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('sibling.txt'));
    await tester.pumpAndSettle();
    expect(find.text('Preview sample'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'still typing');
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pumpAndSettle();
    expect(client.calls, hasLength(2));
    expect(find.text('Media'), findsOneWidget);
    expect(find.text('sibling.txt'), findsNothing);
  });

  testWidgets(
      'cross-page target is visible and selected and back restores the exact scroll position',
      (tester) async {
    client.largeDirectory = true;
    await open(tester, const Size(390, 720));
    await tester.enterText(find.byType(EditableText), 'long');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    final results = find.byType(CustomScrollView);
    await tester.drag(results, const Offset(0, -990));
    await tester.pumpAndSettle();
    final hit = find.text('notes.txt');
    final original = tester.getTopLeft(hit);
    await tester.tap(hit);
    await tester.pumpAndSettle();
    expect(
        client.calls
            .where((call) => call.parentFolder != null)
            .map((call) => call.offset),
        [0, 100]);
    expect(hit.hitTestable(), findsOneWidget);
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'notes.txt'))
            .selected,
        isTrue);
    final scroll = tester.widget<CustomScrollView>(results).controller!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(client.calls.last.offset, 200);
    scroll.jumpTo(158 * 72);
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<ListTile>(find.widgetWithText(ListTile, 'notes.txt'))
            .selected,
        isTrue);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(hit), original);
    expect(find.text('long'), findsOneWidget);
    expect(client.calls, hasLength(5));
  });

  testWidgets(
      'mouse double click previews without starting a directory request',
      (tester) async {
    await open(tester, const Size(1040, 700));
    final hit = find.text('notes.txt');
    await tester.tap(hit, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tap(hit, kind: PointerDeviceKind.mouse);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Preview sample'), findsOneWidget);
    expect(client.calls, hasLength(1));
  });

  testWidgets('media preview switches with capsule controls', (tester) async {
    await open(tester, const Size(1040, 700));
    await tester.enterText(find.byType(EditableText), 'media');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('image-one.png').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_right_rounded));
    await tester.pumpAndSettle();
    expect(find.text('image-two.jpg').last, findsOneWidget);
    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('image-one.png').last, findsOneWidget);
  });

  testWidgets('secondary mouse click opens a result context menu',
      (tester) async {
    await open(tester, const Size(1040, 700));
    await tester.tap(
      find.text('notes.txt').first,
      kind: PointerDeviceKind.mouse,
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    expect(find.text('Preview'), findsOneWidget);
    expect(find.text('Open location'), findsOneWidget);
    expect(find.text('Copy path'), findsOneWidget);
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
