import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/util/everything/everything_connection_config.dart';
import 'package:list_linker/util/everything/everything_item.dart';
import 'package:list_linker/util/everything/everything_service.dart';
import 'package:list_linker/util/smb/smb_connection_config.dart';
import 'package:list_linker/util/smb/smb_service.dart';
import 'package:list_linker/widget/app_ui.dart';
import 'package:list_linker/widget/platform_controls.dart';

String everythingError(Object error) {
  if (error is FormatException) return 'ev_invalid'.tr;
  if (error is DioException) {
    if (error.response?.statusCode == 401) return 'ev_auth'.tr;
    if (error.response?.statusCode == 403) return 'ev_denied'.tr;
  }
  return 'ev_failed'.tr;
}

class ServerDialog extends StatefulWidget {
  const ServerDialog({super.key, this.config});
  final EverythingConnectionConfig? config;

  @override
  State<ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<ServerDialog> {
  late final _name = TextEditingController(text: widget.config?.name);
  late final _address =
      TextEditingController(text: widget.config?.baseUri.toString());
  late final _username = TextEditingController(text: widget.config?.username);
  late final _password = TextEditingController(text: widget.config?.password);
  late final _smbPathPrefix =
      TextEditingController(text: widget.config?.smbPathPrefix);
  String? _smbConnectionId;
  CancelToken? _pending;
  String? _error;
  String? _success;

  @override
  void initState() {
    super.initState();
    _smbConnectionId = widget.config?.smbConnectionId;
  }

  @override
  void dispose() {
    _pending?.cancel();
    for (final field in [
      _name,
      _address,
      _username,
      _password,
      _smbPathPrefix
    ]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _connect({required bool save}) async {
    if (_pending != null) return;
    final service = Get.find<EverythingService>();
    final EverythingConnectionConfig config;
    try {
      config = EverythingConnectionConfig(
        id: widget.config?.id,
        name: _name.text.trim(),
        address: _address.text,
        username: _username.text.trim(),
        password: _password.text,
        smbConnectionId: _smbConnectionId,
        smbPathPrefix: _smbPathPrefix.text.trim(),
      );
    } on FormatException {
      setState(() => _error = Intl.loginScreen_tips_serverUrlError.tr);
      return;
    }
    setState(() {
      _pending = CancelToken();
      _error = _success = null;
    });
    try {
      final result = await service.client.search(
          config, const EverythingSearchOptions(count: 1),
          cancelToken: _pending);
      if (!mounted || _pending!.isCancelled) return;
      if (save) {
        service.save(config);
        Navigator.pop(context, config);
      } else {
        _success = 'ev_success'.trParams({'count': '${result.totalResults}'});
      }
    } catch (error) {
      _error = everythingError(error);
    } finally {
      if (mounted) setState(() => _pending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _pending != null;
    final smbConnections = Get.isRegistered<SmbService>()
        ? Get.find<SmbService>().connections.toList()
        : const <SmbConnectionConfig>[];
    Widget field(TextEditingController controller, String label,
            {String? hint}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: TextField(
            enabled: !busy,
            controller: controller,
            autocorrect: false,
            enableSuggestions: false,
            obscureText: controller == _password,
            keyboardType: controller == _address ? TextInputType.url : null,
            textInputAction: controller == _password
                ? TextInputAction.done
                : TextInputAction.next,
            onSubmitted:
                controller == _password ? (_) => _connect(save: true) : null,
            onChanged: (_) {
              if (_success != null || _error != null) {
                setState(() => _error = _success = null);
              }
            },
            decoration:
                AppUi.fieldDecoration(context, label: label, hint: hint),
          ),
        );
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(16),
      title: Text(widget.config == null ? 'ev_add'.tr : widget.config!.title),
      content: SizedBox(
        width: 420,
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          field(_address, Intl.loginScreen_label_serverUrl.tr,
              hint: 'http://192.168.1.10:8080'),
          field(_name, Intl.smb_label_name.tr),
          field(_username, Intl.smb_label_username.tr),
          field(_password, Intl.smb_label_password.tr),
          if (smbConnections.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                value: _smbConnectionId,
                decoration:
                    AppUi.fieldDecoration(context, label: 'ev_smb_mapping'.tr),
                items: [
                  for (final connection in smbConnections)
                    DropdownMenuItem(
                      value: connection.id,
                      child: Text(connection.name,
                          overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (value) => setState(() => _smbConnectionId = value),
              ),
            ),
          field(_smbPathPrefix, 'ev_smb_prefix'.tr, hint: r'D:\share\folder'),
          Text('ev_session'.tr, style: Theme.of(context).textTheme.bodySmall),
          if (busy) const LinearProgressIndicator(),
          if (_error != null)
            Text(_error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (_success != null) Text(_success!),
        ]),
      ),
      actions: [
        TextButton(
            onPressed: () {
              _pending?.cancel();
              Navigator.pop(context);
            },
            child: Text(Intl.smb_cancel.tr)),
        TextButton(
            onPressed: busy ? null : () => _connect(save: false),
            child: Text('ev_test'.tr)),
        AppPrimaryButton(
            label: 'ev_connect'.tr,
            onPressed: busy ? null : () => _connect(save: true)),
      ],
    );
  }
}
