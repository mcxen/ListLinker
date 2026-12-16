import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:list_linker/util/everything/everything_connection_config.dart';
import 'package:list_linker/util/everything/everything_item.dart';
import 'package:list_linker/util/everything/everything_service.dart';
import 'package:list_linker/util/proxy.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sp_util/sp_util.dart';

void main() {
  test('authenticated media URL proxies Range requests without downloading', () async {
    SharedPreferences.setMockInitialValues({});
    await SpUtil.getInstance();
    final target = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final service = Get.put(EverythingService());
    addTearDown(() async {
      await Get.find<ProxyServer>().stop();
      Get.reset();
      await target.close(force: true);
    });
    final received = <HttpRequest>[];
    target.listen((request) async {
      received.add(request);
      expect(request.headers.value(HttpHeaders.authorizationHeader),
          'Basic ${base64Encode(utf8.encode('user:secret'))}');
      expect(request.headers.value(HttpHeaders.rangeHeader), 'bytes=0-3');
      request.response.headers
        ..contentType = ContentType('video', 'mp4')
        ..set(HttpHeaders.contentRangeHeader, 'bytes 0-3/8')
        ..contentLength = 4;
      request.response.add(utf8.encode('ABCD'));
      await request.response.close();
    });
    final config = EverythingConnectionConfig(
      address: '127.0.0.1:${target.port}/files',
      username: 'user',
      password: 'secret',
    );
    const item = EverythingItem(
      name: 'movie.mp4',
      path: 'folder',
      isFolder: false,
      size: 8,
    );
    final proxyUri = Uri.parse(await service.makeStreamableUrl(config, item));
    expect(proxyUri.host, '127.0.0.1');
    expect(proxyUri.queryParameters['targetUrl'],
        contains('/files/folder/movie.mp4'));
    expect(proxyUri.queryParameters['listlinkerheader_Authorization'],
        startsWith('Basic '));

    final client = HttpClient();
    final request = await client.getUrl(proxyUri);
    request.headers.set(HttpHeaders.rangeHeader, 'bytes=0-3');
    final response = await request.close();
    expect(response.headers.value(HttpHeaders.contentRangeHeader),
        'bytes 0-3/8');
    expect(await utf8.decodeStream(response), 'ABCD');
    client.close(force: true);
    expect(received, hasLength(1));
  });
}
