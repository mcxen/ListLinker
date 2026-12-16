import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:list_linker/entity/app_version_resp.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/net/dio_utils.dart';
import 'package:list_linker/router.dart';
import 'package:list_linker/screen/file_list/file_list_navigator.dart';
import 'package:list_linker/screen/everything/everything_screen.dart';
import 'package:list_linker/generated/images.dart';
import 'package:list_linker/screen/local_storage_browser_screen.dart';
import 'package:list_linker/screen/recents_screen.dart';
import 'package:list_linker/screen/settings_screen.dart';
import 'package:list_linker/screen/service_manager_screen.dart';
import 'package:list_linker/screen/smb/smb_workspace_screen.dart';
import 'package:list_linker/util/constant.dart';
import 'package:list_linker/util/global.dart';
import 'package:list_linker/util/haptics_helper.dart';
import 'package:list_linker/widget/bottom_navigation_bar.dart';
import 'package:list_linker/widget/update_dialog.dart';
import 'package:flustars/flustars.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'favorite_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

enum _HomeDestination {
  cloud,
  local,
  smb,
  everything,
  recents,
  favorites,
  services,
  settings
}

class _HomeScreenState extends State<HomeScreen> {
  static const double _desktopNavigationBreakpoint = 760;
  static const double _desktopPanelRadius = 12;
  static const double _desktopPanelGap = 8;
  static const double _desktopMenuExpandedWidth = 212;
  static const double _desktopMenuCollapsedWidth = 64;
  static const Duration _desktopMenuAnimationDuration = Duration(
    milliseconds: 240,
  );
  static const _mobileDestinations = [
    _HomeDestination.cloud,
    _HomeDestination.services,
    _HomeDestination.settings,
  ];

  static const _offlineDestinations = [
    _HomeDestination.local,
    _HomeDestination.services,
    _HomeDestination.settings,
  ];

  _HomeDestination _currentDestination = _HomeDestination.cloud;
  bool? _desktopMenuCollapsed;
  final _workspaceKey = GlobalKey();
  late final bool _offlineMode;

  @override
  void initState() {
    super.initState();
    final args = Get.arguments;
    _offlineMode = args is Map && args['offline'] == true;
    if (_offlineMode) {
      _currentDestination = _HomeDestination.local;
    } else {
      _httpCheckAppVersion();
    }
    _maybeShowWhatsNew();
  }

  void _onDestinationSelected(
    _HomeDestination destination, {
    bool emitHaptic = true,
  }) {
    if (emitHaptic) HapticsHelper.selection();
    if (destination == _currentDestination) {
      if (destination == _HomeDestination.cloud) {
        Get.until(
          (route) => route.isFirst,
          id: AlistRouter.fileListRouterStackId,
        );
      } else {
        final primary = PrimaryScrollController.maybeOf(context);
        if (primary != null && primary.hasClients) {
          primary.animateTo(
            0,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      }
      return;
    }
    setState(() => _currentDestination = destination);
  }

  Future<void> _maybeShowWhatsNew() async {
    PackageInfo packageInfo;
    try {
      packageInfo = await PackageInfo.fromPlatform();
    } catch (_) {
      return;
    }
    final version = packageInfo.version;
    final lastSeen = SpUtil.getString(AlistConstant.lastSeenVersion) ?? '';
    if (lastSeen == version) return;
    // Fresh install: remember version without dialog.
    if (lastSeen.isEmpty) {
      await SpUtil.putString(AlistConstant.lastSeenVersion, version);
      return;
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: Text(Intl.appName.tr),
          content: Text(
            'v$version\n\n${'ev_whatsNew'.tr}',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(Intl.downloadManager_downloadTipDialog_iKnow.tr),
            ),
          ],
        );
      },
    );
    await SpUtil.putString(AlistConstant.lastSeenVersion, version);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final divided =
            DisplayFeatureSubScreen.avoidBounds(MediaQuery.of(context)).any(
                (bounds) =>
                    bounds.height >= constraints.maxHeight ||
                    bounds.width >= constraints.maxWidth);
        final useDesktopNavigation =
            !divided && constraints.maxWidth >= _desktopNavigationBreakpoint;
        final effectiveDestination = useDesktopNavigation ||
                _bottomDestinations.contains(_currentDestination)
            ? _currentDestination
            : _HomeDestination.cloud;
        final pages = <Widget>[
          _offlineMode
              ? const SizedBox.shrink()
              : FileListNavigator(
                  isInFileListStack:
                      effectiveDestination == _HomeDestination.cloud,
                ),
          const LocalStorageBrowserScreen(embedded: true),
          const SmbWorkspaceScreen(),
          const EverythingScreen(),
          const RecentsScreen(),
          const FavoriteScreen(),
          const ServiceManagerScreen(),
          const SettingsScreen(),
        ];
        final destinationTitle = switch (effectiveDestination) {
          _HomeDestination.cloud => Intl.screenName_home.tr,
          _HomeDestination.local => Intl.screenName_localFiles.tr,
          _HomeDestination.smb => Intl.screenName_smb.tr,
          _HomeDestination.everything => 'Everything',
          _HomeDestination.recents => Intl.screenName_recents.tr,
          _HomeDestination.favorites => Intl.screenName_favorite.tr,
          _HomeDestination.services => 'service_manager'.tr,
          _HomeDestination.settings => Intl.screenName_settings.tr,
        };
        final content = Title(
          title: '$destinationTitle · ${Intl.appName.tr}',
          color: Theme.of(context).colorScheme.surface,
          child: IndexedStack(
            key: _workspaceKey,
            index: effectiveDestination.index,
            children: [
              for (var index = 0; index < pages.length; index++)
                TickerMode(
                  enabled: index == effectiveDestination.index,
                  child: pages[index],
                ),
            ],
          ),
        );

        return Scaffold(
          backgroundColor: useDesktopNavigation
              ? Theme.of(context).colorScheme.surfaceContainerLow
              : null,
          body: useDesktopNavigation
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(_desktopPanelGap),
                    child: Row(
                      children: [
                        _buildDesktopMenu(context, constraints.maxWidth),
                        const SizedBox(width: _desktopPanelGap),
                        Expanded(child: _DesktopPanel(child: content)),
                      ],
                    ),
                  ),
                )
              : divided && effectiveDestination != _HomeDestination.everything
                  ? DisplayFeatureSubScreen(child: content)
                  : content,
          bottomNavigationBar:
              useDesktopNavigation ? null : _buildBottomNavigationBar(),
        );
      },
    );
  }

  Widget _buildDesktopMenu(BuildContext context, double width) {
    final scheme = Theme.of(context).colorScheme;
    final collapsed = _desktopMenuCollapsed ?? width < 1040;
    final destinations =
        _offlineMode ? _offlineDestinations : _HomeDestination.values;
    final animationDuration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _desktopMenuAnimationDuration;

    return AnimatedContainer(
      duration: animationDuration,
      curve: Curves.easeInOutCubic,
      width: collapsed ? _desktopMenuCollapsedWidth : _desktopMenuExpandedWidth,
      child: Material(
        color: Colors.transparent,
        clipBehavior: Clip.antiAlias,
        child: LayoutBuilder(builder: (context, bounds) {
          final compact = bounds.maxWidth < 172;
          Widget entry(_HomeDestination destination) {
            final item = _buildRailDestination(destination);
            final selected = destination == _currentDestination;
            final label = (item.label as Text).data!;
            void action() => _onDestinationSelected(destination);
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
              child: Tooltip(
                message: compact ? label : '',
                child: Semantics(
                  selected: selected,
                  button: true,
                  child: Material(
                    color: selected
                        ? scheme.secondaryContainer
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: action,
                      child: SizedBox(
                          height: 44,
                          child: Row(
                            mainAxisAlignment: compact
                                ? MainAxisAlignment.center
                                : MainAxisAlignment.start,
                            children: [
                              if (!compact) const SizedBox(width: 14),
                              IconTheme(
                                data: IconThemeData(
                                    size: 21,
                                    color: selected
                                        ? scheme.onSecondaryContainer
                                        : scheme.onSurfaceVariant),
                                child: selected ? item.selectedIcon : item.icon,
                              ),
                              if (!compact) ...[
                                const SizedBox(width: 14),
                                Expanded(
                                    child: Text(label,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            fontWeight: selected
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                            color: selected
                                                ? scheme.onSecondaryContainer
                                                : scheme.onSurface))),
                              ],
                            ],
                          )),
                    ),
                  ),
                ),
              ),
            );
          }

          return Column(children: [
            SizedBox(
                height: 64,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (!compact) ...[
                      const SizedBox(width: 12),
                      Image.asset(Images.logo, width: 28, height: 28),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(Intl.appName.tr,
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              style: Theme.of(context)
                                  .textTheme
                                  .titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700))),
                    ],
                    IconButton(
                      tooltip: collapsed
                          ? Intl.navigation_expand.tr
                          : Intl.navigation_collapse.tr,
                      onPressed: () =>
                          setState(() => _desktopMenuCollapsed = !collapsed),
                      icon: const Icon(Icons.view_sidebar_outlined, size: 20),
                    ),
                  ],
                )),
            Expanded(
                child: ListView(
              primary: false,
              padding: EdgeInsets.zero,
              children: [
                for (final destination in destinations)
                  if (destination != _HomeDestination.settings &&
                      destination != _HomeDestination.services) ...[
                    if (destination == _HomeDestination.recents)
                      const Divider(height: 24, indent: 12, endIndent: 12),
                    entry(destination),
                  ],
              ],
            )),
            const Divider(height: 12, indent: 12, endIndent: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: ServiceManagerPanel(compact: collapsed),
            ),
            entry(_HomeDestination.settings),
          ]);
        }),
      ),
    );
  }

  NavigationRailDestination _buildRailDestination(
    _HomeDestination destination,
  ) {
    return switch (destination) {
      _HomeDestination.cloud => NavigationRailDestination(
          icon: const Icon(Icons.cloud_outlined),
          selectedIcon: const Icon(Icons.cloud_rounded),
          label: Text(Intl.screenName_home.tr),
        ),
      _HomeDestination.local => NavigationRailDestination(
          icon: const Icon(Icons.folder_outlined),
          selectedIcon: const Icon(Icons.folder_rounded),
          label: Text(Intl.screenName_localFiles.tr),
        ),
      _HomeDestination.smb => NavigationRailDestination(
          icon: const Icon(Icons.dns_outlined),
          selectedIcon: const Icon(Icons.dns_rounded),
          label: Text(Intl.screenName_smb.tr),
        ),
      _HomeDestination.everything => const NavigationRailDestination(
          icon: Icon(Icons.manage_search_rounded),
          selectedIcon: Icon(Icons.manage_search_rounded),
          label: Text('Everything'),
        ),
      _HomeDestination.recents => NavigationRailDestination(
          icon: const Icon(Icons.history_outlined),
          selectedIcon: const Icon(Icons.history_rounded),
          label: Text(Intl.screenName_recents.tr),
        ),
      _HomeDestination.favorites => NavigationRailDestination(
          icon: const Icon(Icons.star_outline_rounded),
          selectedIcon: const Icon(Icons.star_rounded),
          label: Text(Intl.screenName_favorite.tr),
        ),
      _HomeDestination.services => NavigationRailDestination(
          icon: const Icon(Icons.hub_outlined),
          selectedIcon: const Icon(Icons.hub_rounded),
          label: Text('service_manager'.tr),
        ),
      _HomeDestination.settings => NavigationRailDestination(
          icon: const Icon(Icons.settings_outlined),
          selectedIcon: const Icon(Icons.settings_rounded),
          label: Text(Intl.screenName_settings.tr),
        ),
    };
  }

  List<_HomeDestination> get _bottomDestinations =>
      _offlineMode ? _offlineDestinations : _mobileDestinations;

  Widget _buildBottomNavigationBar() {
    final effectiveDestination =
        _bottomDestinations.contains(_currentDestination)
            ? _currentDestination
            : _HomeDestination.cloud;
    return AlistBottomNavigationBar(
      items: _bottomDestinations.map((destination) {
        final item = _buildRailDestination(destination);
        return BottomNavigationBarItem(
          icon: item.icon,
          activeIcon: item.selectedIcon,
          label: destination == _HomeDestination.everything
              ? Intl.fileSearchScreen_searchHint.tr
              : (item.label as Text).data!,
        );
      }).toList(),
      currentIndex: _bottomDestinations.indexOf(effectiveDestination),
      type: BottomNavigationBarType.fixed,
      onTap: (index) => _onDestinationSelected(_bottomDestinations[index]),
      onLongPress: (int idx) {
        HapticsHelper.medium();
        LogUtil.d("onDoubleTap: $idx");
        final destination = _bottomDestinations[idx];
        if (destination == _HomeDestination.cloud &&
            _currentDestination == _HomeDestination.cloud) {
          Get.until(
            (route) => route.isFirst,
            id: AlistRouter.fileListRouterStackId,
          );
        } else {
          _onDestinationSelected(destination, emitHaptic: false);
        }
      },
    );
  }

  Future<void> _httpCheckAppVersion() async {
    PackageInfo packageInfo;
    try {
      packageInfo = await PackageInfo.fromPlatform();
    } catch (_) {
      return;
    }
    String version = packageInfo.version;
    String url =
        "https://${Global.configServerHost}/app/version.json?version=$version";
    DioUtils.instance.requestForString(
      Method.get,
      url,
      onSuccess: (string) async {
        if (string == null || string.isEmpty) return;
        Map<String, dynamic> json = jsonDecode(string);
        var appVersionResp = AppVersionResp.fromJson(json);
        String respVersion;
        if (Platform.isIOS) {
          respVersion = appVersionResp.ios.version;
        } else {
          respVersion = appVersionResp.android.version;
        }
        if (_version2Int(respVersion) > _version2Int(version)) {
          _showUpdateDialog(appVersionResp);
        }
      },
    );
  }

  int _version2Int(String version) {
    var versionInt = 0;
    var arr = version.split(".");
    for (int i = 0; i < arr.length; i++) {
      versionInt += int.parse(arr[i]) * pow(100, arr.length - i - 1).toInt();
    }
    return versionInt;
  }

  void _showUpdateDialog(AppVersionResp appVersion) {
    String version =
        Platform.isIOS ? appVersion.ios.version : appVersion.android.version;
    String? ignoreVersion = SpUtil.getString(AlistConstant.ignoreAppVersion);
    if (version == ignoreVersion) {
      return;
    }
    SmartDialog.show(
      clickMaskDismiss: false,
      builder: (_) => UpdateDialog(appVersion: appVersion),
    );
  }
}

class _DesktopPanel extends StatelessWidget {
  const _DesktopPanel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(
          _HomeScreenState._desktopPanelRadius,
        ),
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.5)),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}
