import 'package:flutter/foundation.dart';

class AlistConstant {
  /// App运行在Release环境时，inProduction为true；当App运行在Debug和Profile环境时，inProduction为false
  static const bool inProduction = kReleaseMode;

  static bool isDriverTest = false;
  static bool isUnitTest = false;

  static const String appName = "ListLinker";
  static const String data = 'data';
  static const String message = 'message';
  static const String code = 'code';
  static const String noAuth = 'noAuth';

  static const String serverUrl = 'address';
  static const String baseUrl = 'baseUrl';
  static const String basePath = 'basePath';
  static const String username = 'username';
  static const String password = 'password';
  static const String token = 'token';
  static const String guest = 'guest';
  static const String useDemoServer = 'useDemoServer';
  static const String isAgreePrivacyPolicy = 'isAgreePrivacyPolicy';
  static const String ignoreSSLError = "ignoreSSLError";
  static const String ignoreAppVersion = "ignoreAppVersion";
  static const String isFirstTimeDownload = "isFirstTimeDownload";
  static const String isFirstTimeSaveToLocal = "isFirstTimeSaveToLocal";
  static const String maxRunningTaskCount = "maxRunningTaskCount";
  static const String fileNameMaxLines = 'fileNameMaxLines';
  static const String fileSortWayIndex = 'fileSortWayIndex';
  static const String fileSortWayUp = 'fileSortWayUp';
  static const String videoPlayerName = 'videoPlayerName';
  static const String videoPlayerRouter = 'videoPlayerRouter';
  static const String playerType = 'playerType';

  static const String locale = 'locale';

  /// One-time flag: slidable swipe hint already shown on file list.
  static const String slidableHintShown = 'slidableHintShown';
  static const String recentsSlidableHintShown = 'recentsSlidableHintShown';
  static const String favoritesSlidableHintShown = 'favoritesSlidableHintShown';
  static const String downloadsSlidableHintShown = 'downloadsSlidableHintShown';
  static const String accountsSlidableHintShown = 'accountsSlidableHintShown';

  /// Last app version for which the in-app changelog was shown.
  static const String lastSeenVersion = 'lastSeenVersion';

  /// Saved SMB connection list (JSON).
  static const String smbConnections = 'smbConnections';

  /// Saved Everything HTTP server list & search history (JSON).
  static const String everythingConnections = 'everythingConnections';
  static const String everythingSearchHistory = 'everythingSearchHistory';

  /// Desktop file workspace preferences.
  static const String desktopFileLocations = 'desktopFileLocations';
  static const String desktopFileDualPane = 'desktopFileDualPane';
  static const String desktopFileGridView = 'desktopFileGridView';
  static const String desktopFileShowInfo = 'desktopFileShowInfo';
}
