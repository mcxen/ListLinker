import 'dart:convert';

import 'package:get/get.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:sp_util/sp_util.dart';

import '../constant.dart';
import 'everything_client.dart';
import 'everything_connection_config.dart';
import 'everything_item.dart';
import '../proxy.dart';

class EverythingService extends GetxService {
  EverythingService({EverythingClient? client})
      : client = client ?? EverythingClient();

  final EverythingClient client;
  final connections = <EverythingConnectionConfig>[].obs;
  final history = <String>[].obs;

  @override
  void onInit() {
    super.onInit();
    for (final entry
        in SpUtil.getStringList(AlistConstant.everythingConnections) ??
            <String>[]) {
      try {
        connections.add(EverythingConnectionConfig.fromJson(jsonDecode(entry)));
      } on FormatException {
        continue;
      } on TypeError {
        continue;
      }
    }
    history.assignAll(
        SpUtil.getStringList(AlistConstant.everythingSearchHistory) ??
            <String>[]);
  }

  void save(EverythingConnectionConfig config) {
    connections.removeWhere((entry) => entry.id == config.id);
    connections.insert(0, config);
    _persist();
  }

  void remove(String id) {
    connections.removeWhere((entry) => entry.id == id);
    _persist();
  }

  void _persist() {
    SpUtil.putStringList(AlistConstant.everythingConnections,
        connections.map(jsonEncode).toList());
  }

  void remember(String query) {
    if (query.isEmpty) return;
    history.remove(query);
    history.insert(0, query);
    if (history.length > 20) history.removeLast();
    SpUtil.putStringList(
        AlistConstant.everythingSearchHistory, history.toList());
  }

  void clearHistory() {
    history.clear();
    SpUtil.remove(AlistConstant.everythingSearchHistory);
  }

  Future<String> makeStreamableUrl(
    EverythingConnectionConfig config,
    EverythingItem item,
  ) async {
    final url = client.fileUri(config, item).toString();
    if (kIsWeb || config.requestHeaders.isEmpty) return url;
    final proxy = Get.isRegistered<ProxyServer>()
        ? Get.find<ProxyServer>()
        : Get.put(ProxyServer());
    await proxy.start();
    return proxy.makeProxyUrl(url, headers: config.requestHeaders).toString();
  }

  @override
  void onClose() {
    client.close();
    super.onClose();
  }
}
