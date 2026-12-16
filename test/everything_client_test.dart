import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:list_linker/util/everything/everything_client.dart';
import 'package:list_linker/util/everything/everything_connection_config.dart';
import 'package:list_linker/util/everything/everything_item.dart';
import 'package:list_linker/widget/text_preview.dart';

void main() {
  late EverythingClient client;
  late HttpServer server;
  late EverythingConnectionConfig config;
  const item =
      EverythingItem(name: '测试 #1.txt', path: r'C:\My Files', isFolder: false);

  setUp(() async {
    client = EverythingClient();
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    config = EverythingConnectionConfig(
      address: '127.0.0.1:${server.port}/files',
      username: 'user',
      password: 'session-secret',
    );
  });
  tearDown(() async {
    client.close();
    await server.close(force: true);
  });

  test('validates URLs and excludes passwords from saved profiles', () {
    for (final invalid in [
      '',
      'file:///tmp',
      'http://u:p@host',
      'host:99999',
      'host?test'
    ]) {
      expect(() => EverythingConnectionConfig(address: invalid),
          throwsFormatException);
    }
    expect(
        EverythingConnectionConfig(address: 'https://[::1]').baseUri.port, 443);
    expect(jsonEncode(config), isNot(contains(config.password)));
    expect(EverythingConnectionConfig.fromJson(config.toJson()).baseUri,
        config.baseUri);
    expect(
        () => client.fileUri(
            config,
            const EverythingItem(
              name: 'bad.txt',
              path: r'C:\..\outside',
              isFolder: false,
            )),
        throwsFormatException);
  });

  test('search sends credentials and pagination and parses Windows metadata',
      () async {
    server.listen((request) async {
      expect(request.headers.value('authorization'),
          'Basic ${base64Encode(utf8.encode('user:session-secret'))}');
      expect(request.uri.path, '/files/');
      final query = request.uri.queryParameters;
      expect(query['search'], r'parent:"C:\My Files" folder: 项目 & data');
      expect(query['json'], '1');
      expect(query['offset'], '50');
      expect(query['count'], '2');
      expect(query['ascending'], '0');
      expect(query['sort'], 'size');
      expect(query['path'], '1');
      request.response.write(jsonEncode({
        'totalResults': '100',
        'results': [
          {'type': 'folder', 'name': '项目', 'path': 'C:'},
          {
            'type': 'file',
            'name': item.name,
            'path': item.path,
            'size': '17',
            'date_modified': '133444736000000000'
          },
        ],
      }));
      await request.response.close();
    });
    final result = await client.search(
        config,
        const EverythingSearchOptions(
          query: '项目 & data',
          parentFolder: r'C:\My Files',
          filter: EverythingFileFilter.folder,
          sortBy: EverythingSortField.size,
          matchPath: true,
          ascending: false,
          offset: 50,
          count: 2,
        ));
    expect(result.hasMore, isTrue);
    expect(result.items.first.fullPath, r'C:\项目');
    expect(result.items.last.size, 17);
    expect(
        result.items.last.dateModified?.millisecondsSinceEpoch, 1700000000000);
  });

  test('empty connection probe explicitly sends search= before JSON options',
      () async {
    server.listen((request) async {
      expect(request.uri.query, startsWith('search=&json=1&'));
      expect(request.uri.queryParameters['count'], '1');
      request.response.write('{"totalResults":0,"results":[]}');
      await request.response.close();
    });
    final result =
        await client.search(config, const EverythingSearchOptions(count: 1));
    expect(result.totalResults, 0);
  });

  test('filters dot files and folders while preserving pagination offsets',
      () async {
    server.listen((request) async {
      request.response.write(jsonEncode({
        'totalResults': '4',
        'results': [
          {'type': 'file', 'name': '.hidden.txt', 'path': r'C:\Docs'},
          {'type': 'folder', 'name': '.cache', 'path': r'C:\Docs'},
          {'type': 'file', 'name': 'visible.txt', 'path': r'C:\Docs'},
        ],
      }));
      await request.response.close();
    });
    final result =
        await client.search(config, const EverythingSearchOptions(count: 3));
    expect(result.items.map((item) => item.name), ['visible.txt']);
    expect(result.fetchedCount, 3);
    expect(result.nextOffset, 3);
    expect(result.hasMore, isTrue);
  });

  test('rejects unrelated JSON and empty success responses', () async {
    final bodies = ['{}', '', '<html>login</html>'];
    var index = 0;
    server.listen((request) async {
      request.response.write(bodies[index++]);
      await request.response.close();
    });
    for (final _ in bodies) {
      await expectLater(client.search(config, const EverythingSearchOptions()),
          throwsFormatException);
    }
  });

  test(
      'limits previews when the server ignores Range and preserves existing files',
      () async {
    server.listen((request) async {
      expect(request.uri.pathSegments, ['files', 'C:', 'My Files', item.name]);
      if (request.headers.value('range') != null) {
        expect(request.headers.value('range'), 'bytes=0-4');
      }
      request.response.write('0123456789');
      await request.response.close();
    });
    final snippet = await client.fetchTextPreview(config, item, maxBytes: 4);
    expect(snippet.text, '0123');
    expect(snippet.truncated, isTrue);
    final directory =
        await Directory.systemTemp.createTemp('listlinker-preview-');
    addTearDown(() => directory.delete(recursive: true));
    Future<File> download() => client.download(config, item,
        cancelToken: CancelToken(),
        onProgress: (_, __) {},
        destination: directory);
    final first = await download();
    await first.writeAsString('keep');
    final second = await download();
    expect(second.path, isNot(first.path));
    expect(await first.readAsString(), 'keep');
    expect((await readLocalSnippet(second)).text, '0123456789');
  });
}
