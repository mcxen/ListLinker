import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import 'everything_connection_config.dart';
import 'everything_item.dart';

class EverythingClient {
  final _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    followRedirects: false,
  ))
    ..httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () => HttpClient()..badCertificateCallback = null,
    );

  void close() => _dio.close(force: true);

  Uri buildSearchUri(
      EverythingConnectionConfig config, EverythingSearchOptions options) {
    final search = Uri.encodeQueryComponent(options.buildEffectiveQuery());
    final parameters = Uri(queryParameters: {
      'json': '1',
      'path_column': '1',
      'size_column': '1',
      'date_modified_column': '1',
      'offset': '${options.offset}',
      'count': '${options.count}',
      'sort': options.sortBy.apiValue,
      'ascending': options.ascending ? '1' : '0',
      if (options.matchCase) 'case': '1',
      if (options.wholeWord) 'wholeword': '1',
      if (options.matchPath) 'path': '1',
      if (options.useRegex) 'regex': '1',
    });
    return config.baseUri.replace(query: 'search=$search&${parameters.query}');
  }

  Uri fileUri(EverythingConnectionConfig config, EverythingItem item) {
    final segments = item.pathSegments;
    if (item.isFolder ||
        item.name.isEmpty ||
        item.name.contains(RegExp(r'[/\\]')) ||
        segments.any((part) => part == '.' || part == '..')) {
      throw const FormatException('Invalid file path');
    }
    return config.baseUri.replace(pathSegments: [
      ...config.baseUri.pathSegments.where((part) => part.isNotEmpty),
      ...segments,
    ]);
  }

  Future<EverythingSearchResult> search(
    EverythingConnectionConfig config,
    EverythingSearchOptions options, {
    CancelToken? cancelToken,
  }) async {
    final response = await _dio.getUri<String>(
      buildSearchUri(config, options),
      options: Options(
          headers: config.requestHeaders, responseType: ResponseType.plain),
      cancelToken: cancelToken,
    );
    final decoded = jsonDecode(response.data ?? '');
    if (decoded is! Map || decoded['results'] is! List) {
      throw const FormatException('Invalid Everything response');
    }
    final total = int.tryParse('${decoded['totalResults']}');
    if (total == null || total < 0) {
      throw const FormatException('Invalid Everything result count');
    }
    final rawItems = (decoded['results'] as List).map((row) {
      if (row is! Map<String, dynamic> ||
          row['name'] is! String ||
          row['name'] == '') {
        throw const FormatException('Invalid Everything item');
      }
      return EverythingItem.fromJson(row);
    }).toList(growable: false);
    final items = options.hideHidden
        ? rawItems.where((item) => !item.isHidden).toList(growable: false)
        : rawItems;
    return EverythingSearchResult(
      totalResults: total,
      items: items,
      offset: options.offset,
      fetchedCount: rawItems.length,
      nextOffset: options.offset + rawItems.length,
    );
  }

  Future<({String text, bool truncated})> fetchTextPreview(
    EverythingConnectionConfig config,
    EverythingItem item, {
    int maxBytes = 256 * 1024,
    CancelToken? cancelToken,
  }) async {
    final response = await _dio.getUri<ResponseBody>(
      fileUri(config, item),
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: {...config.requestHeaders, 'Range': 'bytes=0-$maxBytes'},
      ),
    );
    final buffer = BytesBuilder(copy: false);
    var truncated = false;
    await for (final chunk in response.data!.stream) {
      final remaining = maxBytes - buffer.length;
      if (chunk.length > remaining) {
        buffer.add(chunk.sublist(0, remaining));
        truncated = true;
        break;
      }
      buffer.add(chunk);
    }
    return (
      text: utf8.decode(buffer.toBytes(), allowMalformed: true),
      truncated: truncated || (item.size ?? 0) > buffer.length,
    );
  }

  Future<File> download(
    EverythingConnectionConfig config,
    EverythingItem item, {
    required CancelToken cancelToken,
    required ProgressCallback onProgress,
    bool temporary = false,
    Directory? destination,
  }) async {
    final uri = fileUri(config, item);
    final root = destination ??
        (temporary
            ? await getTemporaryDirectory()
            : Platform.isIOS || Platform.isAndroid
                ? await getApplicationDocumentsDirectory()
                : await getDownloadsDirectory() ??
                    await getApplicationDocumentsDirectory());
    final directory = Directory(path.join(root.path, 'Everything'));
    await directory.create(recursive: true);
    final name = item.name.replaceAll(RegExp(r'[\x00-\x1f\\/:*?"<>|]'), '_');
    var file = File(path.join(directory.path, name));
    var suffix = 0;
    while (true) {
      try {
        await file.create(exclusive: true);
        break;
      } on FileSystemException {
        if (!await file.exists()) rethrow;
        file = File(path.join(directory.path,
            '${path.basenameWithoutExtension(name)} (${++suffix})${path.extension(name)}'));
      }
    }
    try {
      await _dio.downloadUri(
        uri,
        file.path,
        cancelToken: cancelToken,
        options: Options(headers: config.requestHeaders),
        onReceiveProgress: onProgress,
      );
      return file;
    } catch (_) {
      if (await file.exists()) await file.delete();
      rethrow;
    }
  }
}
