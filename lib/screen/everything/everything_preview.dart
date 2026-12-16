import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/screen/audio_player_screen.dart';
import 'package:list_linker/screen/pdf_reader_screen.dart';
import 'package:list_linker/screen/video_player_screen.dart';
import 'package:list_linker/util/everything/everything_connection_config.dart';
import 'package:list_linker/util/everything/everything_item.dart';
import 'package:list_linker/util/everything/everything_service.dart';
import 'package:list_linker/util/file_type.dart';
import 'package:list_linker/util/file_utils.dart';
import 'package:list_linker/util/named_router.dart';
import 'package:list_linker/util/smb/smb_service.dart';
import 'package:list_linker/util/video_player_util.dart';
import 'package:list_linker/widget/platform_controls.dart';
import 'package:list_linker/widget/text_preview.dart';

import 'server_dialog.dart';

class EverythingPreview extends StatefulWidget {
  const EverythingPreview(
      {super.key, required this.config, required this.item});
  final EverythingConnectionConfig config;
  final EverythingItem item;

  @override
  State<EverythingPreview> createState() => _EverythingPreviewState();
}

class _EverythingPreviewState extends State<EverythingPreview> {
  final _service = Get.find<EverythingService>();
  final _client = Get.find<EverythingService>().client;
  final _reader = CancelToken();
  CancelToken? _download;
  double? _progress;
  String? _message;
  File? _local;
  EverythingItem get item => widget.item;
  late final _image = _client.fileUri(widget.config, item);

  @override
  void dispose() {
    _reader.cancel();
    _download?.cancel();
    super.dispose();
  }

  Future<void> _transfer({required bool open}) async {
    if (_download != null) return;
    final token = CancelToken();
    setState(() {
      _download = token;
      _progress = null;
      _message = null;
    });
    try {
      final media =
          item.fileType == FileType.video || item.fileType == FileType.audio;
      final stream = open && media;
      String? streamUrl;
      if (stream) {
        streamUrl = await _service.makeStreamableUrl(widget.config, item);
      }
      if (!stream && (!open || _local == null)) {
        _local = await _client.download(
          widget.config,
          item,
          temporary: open,
          cancelToken: token,
          onProgress: (received, total) {
            if (mounted && !token.isCancelled && total > 0) {
              setState(() => _progress = (received / total).clamp(0, 1));
            }
          },
        );
      }
      if (!mounted || token.isCancelled) return;
      final remotePath = 'everything://${widget.config.id}/${item.fullPath}';
      if (!open) {
        _message = '${Intl.smb_downloadDone.tr}\n${_local!.path}';
      } else if (item.fileType == FileType.pdf) {
        Get.toNamed(NamedRouter.pdfReader, arguments: {
          'pdfItem': PdfItem(
              name: item.name,
              localPath: _local!.path,
              remotePath: remotePath,
              provider: 'Everything'),
        });
      } else if (item.fileType == FileType.audio && !GetPlatform.isDesktop) {
        Get.toNamed(NamedRouter.audioPlayer, arguments: {
          'audios': [
            AudioItem(
                name: item.name,
                localPath: _local?.path,
                remotePath: remotePath,
                provider: 'Everything',
                playUrl: streamUrl),
          ],
          'index': 0,
        });
      } else {
        VideoPlayerUtil.go([
          VideoItem(
            name: item.name,
            localPath: _local?.path,
            remotePath: remotePath,
            playUrl: stream ? streamUrl : null,
            provider: 'Everything',
            thumb: null,
            size: item.size,
            modifiedMilliseconds: item.dateModified?.millisecondsSinceEpoch,
          ),
        ], 0, null);
      }
    } catch (error) {
      if (!token.isCancelled) {
        _message = error is FileSystemException
            ? Intl.smb_downloadFailed.tr
            : everythingError(error);
      }
    } finally {
      if (mounted) setState(() => _download = null);
    }
  }

  Future<void> _openSmbLocation() async {
    final smb = Get.find<SmbService>();
    final mapping = smb.connections.firstWhereOrNull(
      (connection) => connection.id == widget.config.smbConnectionId,
    );
    if (mapping == null) return;
    final rawPath = item.path.replaceAll('\\', '/');
    final prefix = widget.config.smbPathPrefix?.replaceAll('\\', '/');
    var mappedPath = rawPath;
    if (prefix != null && prefix.isNotEmpty && mappedPath.startsWith(prefix)) {
      mappedPath = mappedPath.substring(prefix.length);
    }
    mappedPath = mappedPath.replaceAll(RegExp(r'^/+'), '');
    await smb.connect(mapping);
    Get.toNamed(
      NamedRouter.smbBrowser,
      arguments: {
        'title': mapping.name,
        'path': mappedPath.isEmpty ? '' : '/$mappedPath',
      },
    );
  }

  Widget _content() {
    final type = item.fileType;
    if (type == FileType.image) {
      return InteractiveViewer(
        maxScale: 6,
        child: Center(
            child: Image.network(
          _image.toString(),
          headers: widget.config.requestHeaders,
          fit: BoxFit.contain,
          cacheWidth: 2048,
          frameBuilder: (_, child, frame, __) => frame == null
              ? const CircularProgressIndicator.adaptive()
              : child,
          errorBuilder: (_, __, ___) => Text('ev_unavailable'.tr),
        )),
      );
    }
    if (canPreviewText(item.name)) {
      return TextPreview(
        load: () =>
            _client.fetchTextPreview(widget.config, item, cancelToken: _reader),
        errorLabel: everythingError,
      );
    }
    final media = type == FileType.video || type == FileType.audio;
    return Center(
        child: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Image.asset(FileUtils.getFileIcon(false, item.name), width: 76),
        const SizedBox(height: 16),
        if (media || type == FileType.pdf)
          AppPrimaryButton(
            label: media ? Intl.smb_action_play.tr : Intl.fileManager_open.tr,
            onPressed: _download == null ? () => _transfer(open: true) : null,
          )
        else
          Text('ev_unavailable'.tr),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final metadata = [
      if (item.size != null) FileUtils.formatBytes(item.size!),
      if (item.dateModified != null)
        FileUtils.getReformatTime(item.dateModified, ''),
    ].join(' · ');
    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(metadata.isEmpty ? item.path : metadata,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.config.smbConnectionId != null)
                IconButton(
                  tooltip: 'service_smb'.tr,
                  onPressed: _openSmbLocation,
                  icon: const Icon(Icons.open_in_new_rounded),
                ),
              if (_download == null)
                IconButton(
                  tooltip: Intl.smb_action_download.tr,
                  onPressed: () => _transfer(open: false),
                  icon: const Icon(Icons.download_outlined),
                )
              else
                IconButton(
                  tooltip: Intl.smb_cancel.tr,
                  onPressed: () => _download?.cancel(),
                  icon: const Icon(Icons.close_rounded),
                ),
            ],
          ),
        ),
        if (_download != null) LinearProgressIndicator(value: _progress),
        if (_message != null)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: SelectableText(_message!, maxLines: 3)),
        const Divider(height: 1),
        Expanded(child: _content()),
      ]),
    );
  }
}
