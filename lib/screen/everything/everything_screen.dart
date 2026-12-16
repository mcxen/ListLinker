import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/util/everything/everything_connection_config.dart';
import 'package:list_linker/util/everything/everything_item.dart';
import 'package:list_linker/util/everything/everything_service.dart';
import 'package:list_linker/util/file_utils.dart';
import 'package:list_linker/util/number_utils.dart';
import 'package:list_linker/widget/app_ui.dart';
import 'package:list_linker/widget/platform_controls.dart';
import 'package:path/path.dart' as path;

import 'everything_preview.dart';
import 'server_dialog.dart';

class EverythingScreen extends StatefulWidget {
  const EverythingScreen({super.key});

  @override
  State<EverythingScreen> createState() => _EverythingScreenState();
}

class _EverythingScreenState extends State<EverythingScreen> {
  final _service = Get.find<EverythingService>();
  EverythingConnectionConfig? _selected;

  Future<void> _edit([EverythingConnectionConfig? config]) async {
    final saved = await showDialog<EverythingConnectionConfig>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ServerDialog(config: config),
    );
    if (mounted && saved != null) setState(() => _selected = saved);
  }

  Future<void> _delete(EverythingConnectionConfig config) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('ev_remove'.trParams({'name': config.title})),
        content: Text(config.baseUri.toString()),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(Intl.smb_cancel.tr)),
          TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(Intl.smb_delete.tr)),
        ],
      ),
    );
    if (confirmed == true) _service.remove(config.id);
  }

  @override
  Widget build(BuildContext context) {
    return Obx(() {
      final servers = _service.connections.toList();
      final active =
          servers.firstWhereOrNull((entry) => entry.id == _selected?.id);
      if (active != null) {
        return EverythingSearch(
          key: ObjectKey(active),
          config: active,
          onBack: () => setState(() => _selected = null),
          onEdit: () => _edit(active),
        );
      }
      return DisplayFeatureSubScreen(
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Everything'),
            actions: [
              if (servers.isNotEmpty)
                IconButton(
                    onPressed: _edit,
                    tooltip: 'ev_add'.tr,
                    icon: const Icon(Icons.add_rounded)),
            ],
          ),
          body: SafeArea(
            child: servers.isEmpty
                ? AppEmptyState(
                    icon: Icons.manage_search_rounded,
                    title: 'Everything',
                    body: 'ev_intro'.tr,
                    primaryAction:
                        AppPrimaryButton(label: 'ev_add'.tr, onPressed: _edit),
                  )
                : Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        itemCount: servers.length,
                        separatorBuilder: (_, __) => const Divider(indent: 64),
                        itemBuilder: (context, index) {
                          final config = servers[index];
                          return ListTile(
                            leading: const AppIconBadge(
                                icon: Icons.dns_outlined,
                                size: 40,
                                iconSize: 22),
                            title: Text(config.title),
                            subtitle: Text(config.baseUri.toString()),
                            onTap: () {
                              if (config.username.isNotEmpty &&
                                  config.password.isEmpty) {
                                _edit(config);
                              } else {
                                setState(() => _selected = config);
                              }
                            },
                            trailing: PopupMenuButton<bool>(
                              onSelected: (edit) =>
                                  edit ? _edit(config) : _delete(config),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                    value: true, child: Text(Intl.smb_edit.tr)),
                                PopupMenuItem(
                                    value: false,
                                    child: Text(Intl.smb_delete.tr)),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
          ),
        ),
      );
    });
  }
}

class EverythingSearch extends StatefulWidget {
  const EverythingSearch(
      {super.key,
      required this.config,
      required this.onBack,
      required this.onEdit});
  final EverythingConnectionConfig config;
  final VoidCallback onBack;
  final VoidCallback onEdit;

  @override
  State<EverythingSearch> createState() => _EverythingSearchState();
}

class _EverythingSearchState extends State<EverythingSearch> {
  static const _rowHeight = 72.0;
  static const _maxAutomaticPages = 10;
  final _service = Get.find<EverythingService>();
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final _history = <_SearchViewState>[];
  final _items = <EverythingItem>[];
  var _options = const EverythingSearchOptions();
  EverythingItem? _selected;
  CancelToken? _request;
  Timer? _delay;
  String? _error;
  int? _total;
  bool _more = false;
  String? _highlightPath;
  int _revision = 0;
  int _nextOffset = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _cancelPending();
    _focus.dispose();
    _scroll.dispose();
    _input.dispose();
    super.dispose();
  }

  void _cancelPending() {
    _revision++;
    _delay?.cancel();
    _request?.cancel();
    _request = null;
  }

  void _scrollAfterLayout(double offset) {
    final revision = _revision;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || revision != _revision || !_scroll.hasClients) return;
      final position = _scroll.position;
      _scroll.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
    });
  }

  Future<void> _load({
    bool append = false,
    bool remember = false,
    String? locate,
  }) async {
    _cancelPending();
    final token = CancelToken();
    setState(() {
      _request = token;
      _error = null;
      if (!append) {
        _items.clear();
        _total = null;
        _more = false;
        _nextOffset = 0;
        _selected = null;
        _highlightPath = locate;
        if (_scroll.hasClients) _scroll.jumpTo(0);
        _options = _options.copyWith(query: _input.text.trim());
      }
    });
    try {
      for (var page = 0; page < _maxAutomaticPages; page++) {
        final offset = _nextOffset;
        final result = await _service.client.search(
            widget.config, _options.copyWith(offset: offset),
            cancelToken: token);
        if (!mounted || token.isCancelled) return;
        if (remember && page == 0) _service.remember(_options.query);
        final target = _highlightPath;
        final index = target == null
            ? -1
            : result.items.indexWhere((item) =>
                !item.isFolder && path.windows.equals(item.fullPath, target));
        setState(() {
          _total = result.totalResults;
          _items.addAll(result.items);
          _more = result.hasMore;
          _nextOffset = result.nextOffset;
          if (index >= 0) {
            _selected = result.items[index];
            _highlightPath = null;
          }
        });
        if (index >= 0) {
          _scrollAfterLayout((offset + index) * _rowHeight);
        }
        if (!_more || _highlightPath == null) break;
      }
    } catch (error) {
      if (mounted && !token.isCancelled) {
        setState(() => _error = everythingError(error));
      }
    } finally {
      if (mounted && token == _request) setState(() => _request = null);
    }
  }

  void _changed(String text) {
    _cancelPending();
    _delay = Timer(const Duration(milliseconds: 320), _load);
  }

  void _back() {
    _cancelPending();
    _focus.unfocus();
    if (_history.isEmpty) return widget.onBack();
    final previous = _history.removeLast();
    setState(() {
      _options = previous.options;
      _items
        ..clear()
        ..addAll(previous.items);
      _total = previous.total;
      _more = previous.more;
      _nextOffset = previous.nextOffset;
      _selected = previous.selected;
      _error = previous.error;
      _highlightPath = previous.highlightPath;
      _input.text = previous.options.query;
    });
    _scrollAfterLayout(previous.scrollOffset);
  }

  _SearchViewState _captureState() => _SearchViewState(
        options: _options,
        items: List.of(_items),
        total: _total,
        more: _more,
        nextOffset: _nextOffset,
        selected: _selected,
        error: _error,
        highlightPath: _highlightPath,
        scrollOffset: _scroll.hasClients ? _scroll.offset : 0,
      );

  void _openLocation(EverythingItem item, bool split) {
    final folder = _options.parentFolder;
    if (!item.isFolder &&
        (item.path.isEmpty ||
            (folder != null && path.windows.equals(folder, item.path)))) {
      _preview(item, split);
      return;
    }
    _focus.unfocus();
    _history.add(_captureState());
    _input.clear();
    _options = EverythingSearchOptions(
      parentFolder: item.isFolder ? item.fullPath : item.path,
    );
    _load(locate: item.isFolder ? null : item.fullPath);
  }

  void _preview(EverythingItem item, bool split) {
    _focus.unfocus();
    if (_highlightPath != null) {
      _cancelPending();
      setState(() => _highlightPath = null);
    }
    if (split) {
      setState(() => _selected = item);
      return;
    }
    final previewItems = _items.isEmpty ? [item] : _items;
    final title = ValueNotifier(item.name);
    Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(
              title: ValueListenableBuilder<String>(
                valueListenable: title,
                builder: (_, value, __) => Text(value),
              ),
            ),
            body: SafeArea(
              child: EverythingPreview(
                config: widget.config,
                item: item,
                items: previewItems,
                onIndexChanged: (next) => title.value = next.name,
              ),
            ),
          ),
        ));
  }

  void _showResultMenu(Offset position, EverythingItem item, bool split) {
    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: [
        PopupMenuItem(
            value: 'preview', child: Text(Intl.fileManager_preview.tr)),
        PopupMenuItem(value: 'location', child: Text('ev_open_location'.tr)),
        PopupMenuItem(value: 'copy', child: Text('ev_copy_path'.tr)),
      ],
    ).then((value) {
      switch (value) {
        case 'preview':
          _preview(item, split);
        case 'location':
          _openLocation(item, split);
        case 'copy':
          Clipboard.setData(ClipboardData(text: item.fullPath));
      }
    });
  }

  String _sortLabel(EverythingSortField sort) => switch (sort) {
        EverythingSortField.name => Intl.fileManager_sortName.tr,
        EverythingSortField.path => Intl.fileManager_location.tr,
        EverythingSortField.size => Intl.fileManager_sortSize.tr,
        EverythingSortField.dateModified => Intl.fileManager_sortModified.tr,
      };

  Widget _filters() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(children: [
        for (final filter in EverythingFileFilter.values)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: ChoiceChip(
              label: Text(filter == EverythingFileFilter.folder
                  ? Intl.fileManager_folder.tr
                  : 'ev_${filter.name}'.tr),
              selected: _options.filter == filter,
              showCheckmark: false,
              onSelected: (_) {
                _options = _options.copyWith(filter: filter);
                _load();
              },
            ),
          ),
      ]),
    );
  }

  Widget _optionsMenu() {
    final flags = {
      'ev_case': _options.matchCase,
      'ev_word': _options.wholeWord,
      'ev_path': _options.matchPath,
    };
    return PopupMenuButton<String>(
      tooltip: 'ev_options'.tr,
      icon: Icon(Icons.tune_rounded,
          color: flags.containsValue(true)
              ? Theme.of(context).colorScheme.primary
              : null),
      itemBuilder: (_) => [
        for (final entry in flags.entries)
          CheckedPopupMenuItem(
              value: entry.key,
              checked: entry.value,
              child: Text(entry.key.tr)),
      ],
      onSelected: (key) {
        _options = _options.copyWith(
          matchCase: key == 'ev_case' ? !_options.matchCase : null,
          wholeWord: key == 'ev_word' ? !_options.wholeWord : null,
          matchPath: key == 'ev_path' ? !_options.matchPath : null,
        );
        _load();
      },
    );
  }

  Widget _results(bool split) {
    if (_error == null && _total == 0) {
      return Center(
          child: Text(
              _highlightPath == null ? 'ev_noResults'.tr : 'ev_missing'.tr));
    }
    return CustomScrollView(
      controller: _scroll,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverFixedExtentList.builder(
          key: ValueKey(_options.parentFolder),
          itemExtent: _rowHeight,
          itemCount: _items.length,
          itemBuilder: (context, index) => _row(_items[index], split),
        ),
        if (_request == null && _error != null)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(children: [
                Text(_error!),
                TextButton(
                    onPressed: () => _load(
                        append: _items.isNotEmpty, locate: _highlightPath),
                    child: Text(Intl.smb_retry.tr)),
              ]),
            ),
          )
        else if (_request == null && _more && _highlightPath == null)
          SliverToBoxAdapter(
            child: Center(
                child: TextButton(
              onPressed: () => _load(append: true),
              child: Text('ev_more'.tr),
            )),
          ),
      ],
    );
  }

  Widget _row(EverythingItem item, bool split) {
    final tile = ListTile(
      selected: item == _selected,
      selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
      leading: Image.asset(FileUtils.getFileIcon(item.isFolder, item.name),
          width: 32),
      title: Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(item.path, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: item.isFolder
          ? const Icon(Icons.chevron_right_rounded)
          : Row(mainAxisSize: MainAxisSize.min, children: [
              if (item.size != null && split)
                Text(FileUtils.formatBytes(item.size!) ?? '—',
                    style: Theme.of(context).textTheme.bodySmall),
              IconButton(
                tooltip: Intl.fileManager_preview.tr,
                onPressed: () => _preview(item, split),
                icon: const Icon(Icons.visibility_outlined, size: 20),
              ),
            ]),
      onTap: () => _openLocation(item, split),
      onLongPress: item.isFolder ? null : () => _preview(item, split),
    );
    if (item.isFolder) {
      return GestureDetector(
        onSecondaryTapDown: (details) =>
            _showResultMenu(details.globalPosition, item, split),
        child: tile,
      );
    }
    return GestureDetector(
      supportedDevices: const {
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad
      },
      onDoubleTap: () => _preview(item, split),
      onSecondaryTapDown: (details) =>
          _showResultMenu(details.globalPosition, item, split),
      child: tile,
    );
  }

  Widget _browser(bool split) {
    return Scaffold(
      appBar: AppBar(
        leading: BackButton(onPressed: _back),
        title: Text(_options.parentFolder ?? widget.config.title,
            overflow: TextOverflow.ellipsis),
        actions: [
          Obx(() => _service.history.isEmpty
              ? const SizedBox.shrink()
              : PopupMenuButton<String>(
                  icon: const Icon(Icons.history_rounded),
                  tooltip: Intl.screenName_recents.tr,
                  itemBuilder: (_) => [
                    for (final query in _service.history)
                      PopupMenuItem(
                          value: query,
                          child: Text(query,
                              maxLines: 1, overflow: TextOverflow.ellipsis)),
                    const PopupMenuDivider(),
                    PopupMenuItem(value: '', child: Text('ev_clear'.tr)),
                  ],
                  onSelected: (query) {
                    if (query.isEmpty) return _service.clearHistory();
                    _input.text = query;
                    _load(remember: true);
                  },
                )),
          IconButton(
              onPressed: widget.onEdit,
              tooltip: Intl.smb_edit.tr,
              icon: const Icon(Icons.edit_outlined)),
        ],
      ),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            child: Row(children: [
              Expanded(
                  child: AppSearchField(
                controller: _input,
                focusNode: _focus,
                hint: Intl.fileSearchScreen_searchHint.tr,
                onChanged: _changed,
                onSubmitted: (_) => _load(remember: true),
              )),
              _optionsMenu(),
            ]),
          ),
          _filters(),
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Row(children: [
              Expanded(
                  child: Text(
                      _total == null
                          ? ''
                          : 'ev_results'
                              .trParams({'count': _total!.humanizedCount()}),
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis)),
              PopupMenuButton<EverythingSortField>(
                initialValue: _options.sortBy,
                itemBuilder: (_) => [
                  for (final sort in EverythingSortField.values)
                    PopupMenuItem(value: sort, child: Text(_sortLabel(sort))),
                ],
                onSelected: (sort) {
                  _options = _options.copyWith(sortBy: sort);
                  _load();
                },
                child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(_sortLabel(_options.sortBy))),
              ),
              IconButton(
                tooltip: 'ev_order'.tr,
                icon: Icon(_options.ascending
                    ? Icons.arrow_upward_rounded
                    : Icons.arrow_downward_rounded),
                onPressed: () {
                  _options = _options.copyWith(ascending: !_options.ascending);
                  _load();
                },
              ),
              IconButton(
                  onPressed: _load,
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: Intl.fileManager_refresh.tr),
            ]),
          ),
          if (_request != null)
            const LinearProgressIndicator(minHeight: 2)
          else
            const Divider(height: 2),
          if (_highlightPath != null &&
              _request == null &&
              _error == null &&
              _items.isNotEmpty)
            if (_more)
              TextButton(
                onPressed: () => _load(append: true),
                child: Text('ev_continueLocating'.tr),
              )
            else
              Text('ev_missing'.tr),
          Expanded(child: _results(split)),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final active = TickerMode.valuesOf(context).enabled;
    return PopScope(
      canPop: !active,
      onPopInvokedWithResult: (popped, _) {
        if (active && !popped) _back();
      },
      child: CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyF, control: true):
              _focus.requestFocus,
          const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
              _focus.requestFocus,
        },
        child: LayoutBuilder(builder: (context, constraints) {
          final media = MediaQuery.of(context);
          final panes = DisplayFeatureSubScreen.subScreensInBounds(
            Offset.zero & media.size,
            DisplayFeatureSubScreen.avoidBounds(media),
          ).toList();
          final divided =
              panes.length == 2 && constraints.maxWidth == media.size.width;
          final vertical = divided && panes.first.width == media.size.width;
          final split = divided || constraints.maxWidth >= 780;
          return Flex(
              direction: vertical ? Axis.vertical : Axis.horizontal,
              children: [
                if (divided)
                  SizedBox.fromSize(
                      size: panes.first.size, child: _browser(true))
                else
                  Expanded(flex: 6, child: _browser(split)),
                if (split) ...[
                  if (divided)
                    SizedBox(
                        width: vertical
                            ? null
                            : panes.last.left - panes.first.right,
                        height: vertical
                            ? panes.last.top - panes.first.bottom
                            : null)
                  else
                    const VerticalDivider(width: 1),
                  Expanded(
                      flex: 5,
                      child: SafeArea(
                        child: _selected == null
                            ? Center(child: Text('ev_select'.tr))
                            : EverythingPreview(
                                key: ValueKey(widget.config.id),
                                config: widget.config,
                                item: _selected!,
                                items: _items,
                                onIndexChanged: (next) =>
                                    setState(() => _selected = next),
                              ),
                      )),
                ],
              ]);
        }),
      ),
    );
  }
}

class _SearchViewState {
  const _SearchViewState({
    required this.options,
    required this.items,
    required this.total,
    required this.more,
    required this.nextOffset,
    required this.selected,
    required this.error,
    required this.highlightPath,
    required this.scrollOffset,
  });

  final EverythingSearchOptions options;
  final List<EverythingItem> items;
  final int? total;
  final bool more;
  final int nextOffset;
  final EverythingItem? selected;
  final String? error;
  final String? highlightPath;
  final double scrollOffset;
}
