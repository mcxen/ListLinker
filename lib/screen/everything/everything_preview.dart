import 'dart:io';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
      {super.key,
      required this.config,
      required this.item,
      this.items = const [],
      this.onIndexChanged});
  final EverythingConnectionConfig config;
  final EverythingItem item;
  final List<EverythingItem> items;
  final ValueChanged<EverythingItem>? onIndexChanged;

  @override
  State<EverythingPreview> createState() => _EverythingPreviewState();
}

class _EverythingPreviewState extends State<EverythingPreview> {
  final _service = Get.find<EverythingService>();
  final _client = Get.find<EverythingService>().client;
  CancelToken? _reader;
  CancelToken? _download;
  double? _progress;
  String? _message;
  File? _local;
  late int _currentIndex;
  late EverythingItem _currentItem;
  late PageController _pageController;

  List<int> get _mediaIndexes {
    final indexes = <int>[];
    for (var index = 0; index < widget.items.length; index++) {
      final type = widget.items[index].fileType;
      if (type == FileType.image || type == FileType.video) indexes.add(index);
    }
    return indexes;
  }

  int get _mediaPosition {
    final position = _mediaIndexes.indexOf(_currentIndex);
    return position < 0 ? 0 : position;
  }

  EverythingItem get item => _currentItem;
  Uri get _image => _client.fileUri(widget.config, item);

  @override
  void initState() {
    super.initState();
    final index = widget.items.indexOf(widget.item);
    _currentIndex = index < 0 ? 0 : index;
    _currentItem =
        widget.items.isEmpty ? widget.item : widget.items[_currentIndex];
    _reader = CancelToken();
    _pageController = PageController(initialPage: _mediaPosition);
  }

  @override
  void dispose() {
    _reader?.cancel();
    _download?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant EverythingPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.item.fullPath != oldWidget.item.fullPath) {
      final index = widget.items.indexWhere(
        (entry) => entry.fullPath == widget.item.fullPath,
      );
      _currentIndex = index < 0 ? 0 : index;
      _currentItem =
          widget.items.isEmpty ? widget.item : widget.items[_currentIndex];
      _reader?.cancel();
      _reader = CancelToken();
      _download?.cancel();
      _download = null;
      _local = null;
      _progress = null;
      _message = null;
      if (_pageController.hasClients) {
        _pageController.jumpToPage(_mediaPosition);
      }
    }
  }

  void _selectIndex(int index) {
    if (index < 0 || index >= widget.items.length) return;
    _reader?.cancel();
    _download?.cancel();
    setState(() {
      _currentIndex = index;
      _currentItem = widget.items[index];
      _reader = CancelToken();
      _download = null;
      _local = null;
      _progress = null;
      _message = null;
    });
    if (_pageController.hasClients) {
      _pageController.jumpToPage(_mediaPosition);
    }
    widget.onIndexChanged?.call(_currentItem);
  }

  bool get _canPrevious {
    return _mediaIndexes.indexOf(_currentIndex) > 0;
  }

  bool get _canNext {
    final indexes = _mediaIndexes;
    final position = indexes.indexOf(_currentIndex);
    return position >= 0 && position < indexes.length - 1;
  }

  void _previous() {
    final indexes = _mediaIndexes;
    final position = indexes.indexOf(_currentIndex);
    if (position > 0) _selectIndex(indexes[position - 1]);
  }

  void _next() {
    final indexes = _mediaIndexes;
    final position = indexes.indexOf(_currentIndex);
    if (position >= 0 && position < indexes.length - 1) {
      _selectIndex(indexes[position + 1]);
    }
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

  void _showContextMenu(Offset position) {
    final media =
        item.fileType == FileType.image || item.fileType == FileType.video;
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        if (media && _canPrevious)
          PopupMenuItem(value: 'previous', child: Text('ev_previous'.tr)),
        if (media && _canNext)
          PopupMenuItem(value: 'next', child: Text('ev_next'.tr)),
        PopupMenuItem(
            value: 'download', child: Text(Intl.smb_action_download.tr)),
        if (widget.config.smbConnectionId != null)
          PopupMenuItem(value: 'location', child: Text('ev_open_location'.tr)),
      ],
    ).then((value) {
      switch (value) {
        case 'previous':
          _previous();
        case 'next':
          _next();
        case 'download':
          _transfer(open: false);
        case 'location':
          _openSmbLocation();
      }
    });
  }

  Widget _capsuleAction({
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.surface.withOpacity(0.88),
        shape: const StadiumBorder(),
        child: IconButton(
          onPressed: onPressed,
          icon: Icon(icon, size: 20),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }

  Widget _mediaViewport() {
    final indexes = _mediaIndexes;
    if (!indexes.contains(_currentIndex)) return _content();
    return Stack(
      children: [
        PageView.builder(
          key: ValueKey(widget.config.id),
          controller: _pageController,
          itemCount: indexes.length,
          onPageChanged: (value) => _selectIndex(indexes[value]),
          itemBuilder: (context, index) => _content(),
        ),
        if (indexes.length > 1) ...[
          Positioned(
            left: 12,
            top: 0,
            bottom: 0,
            child: Center(
              child: _capsuleAction(
                icon: Icons.chevron_left_rounded,
                tooltip: 'ev_previous'.tr,
                onPressed: _canPrevious ? _previous : null,
              ),
            ),
          ),
          Positioned(
            right: 12,
            top: 0,
            bottom: 0,
            child: Center(
              child: _capsuleAction(
                icon: Icons.chevron_right_rounded,
                tooltip: 'ev_next'.tr,
                onPressed: _canNext ? _next : null,
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final metadata = [
      if (item.size != null) FileUtils.formatBytes(item.size!),
      if (item.dateModified != null)
        FileUtils.getReformatTime(item.dateModified, ''),
    ].join(' · ');
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): _previous,
        const SingleActivator(LogicalKeyboardKey.arrowRight): _next,
      },
      child: Focus(
        autofocus: true,
        child: GestureDetector(
          onSecondaryTapDown: (details) =>
              _showContextMenu(details.globalPosition),
          onHorizontalDragEnd: (details) {
            if (details.primaryVelocity == null) return;
            if (details.primaryVelocity! < -240) _next();
            if (details.primaryVelocity! > 240) _previous();
          },
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                  child: Row(children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(item.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                          if (metadata.isNotEmpty)
                            Text(metadata,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodySmall),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _capsuleAction(
                      icon: Icons.download_outlined,
                      tooltip: Intl.smb_action_download.tr,
                      onPressed: _download == null
                          ? () => _transfer(open: false)
                          : null,
                    ),
                    if (widget.config.smbConnectionId != null) ...[
                      const SizedBox(width: 6),
                      _capsuleAction(
                        icon: Icons.open_in_new_rounded,
                        tooltip: 'service_smb'.tr,
                        onPressed: _openSmbLocation,
                      ),
                    ],
                  ]),
                ),
                if (_download != null)
                  LinearProgressIndicator(value: _progress),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: SelectableText(_message!, maxLines: 3),
                  ),
                const Divider(height: 1),
                Expanded(child: _mediaViewport()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
