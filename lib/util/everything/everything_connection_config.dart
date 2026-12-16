import 'dart:convert';

import 'package:uuid/uuid.dart';

class EverythingConnectionConfig {
  EverythingConnectionConfig({
    String? id,
    required String address,
    this.name = '',
    this.username = '',
    this.password = '',
    this.smbConnectionId,
    this.smbPathPrefix,
  })  : id = id ?? const Uuid().v4(),
        baseUri = _parse(address);

  final String id;
  final Uri baseUri;
  final String name;
  final String username;
  final String password;
  final String? smbConnectionId;
  final String? smbPathPrefix;

  static Uri _parse(String address) {
    final raw = address.trim();
    final uri = Uri.parse(raw.contains('://') ? raw : 'http://$raw');
    if (!['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.host.contains('%') ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535) {
      throw const FormatException('Invalid server address');
    }
    return uri.path.endsWith('/') ? uri : uri.replace(path: '${uri.path}/');
  }

  String get title => name.isEmpty ? baseUri.authority : name;

  Map<String, String> get requestHeaders => {
        if (username.isNotEmpty || password.isNotEmpty)
          'Authorization':
              'Basic ${base64Encode(utf8.encode('$username:$password'))}',
      };

  Map<String, dynamic> toJson() => <String, dynamic>{
        'id': id,
        'name': name,
        'address': baseUri.toString(),
        'username': username,
        if (smbConnectionId != null) 'smbConnectionId': smbConnectionId!,
        if (smbPathPrefix != null) 'smbPathPrefix': smbPathPrefix!,
      };

  factory EverythingConnectionConfig.fromJson(Map<String, dynamic> data) =>
      EverythingConnectionConfig(
        id: data['id'] as String,
        address: data['address'] as String,
        name: data['name'] as String,
        username: data['username'] as String,
        smbConnectionId: data['smbConnectionId'] as String?,
        smbPathPrefix: data['smbPathPrefix'] as String?,
      );
}
