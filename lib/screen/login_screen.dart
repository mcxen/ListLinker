import 'dart:io';
import 'dart:math' as math;

import 'package:list_linker/database/alist_database_controller.dart';
import 'package:list_linker/database/table/server.dart';
import 'package:list_linker/entity/login_resp_entity.dart';
import 'package:list_linker/entity/my_info_resp.dart';
import 'package:list_linker/generated/images.dart';
import 'package:list_linker/l10n/intl_keys.dart';
import 'package:list_linker/net/dio_utils.dart';
import 'package:list_linker/router.dart';
import 'package:list_linker/util/app_http_overrides.dart';
import 'package:list_linker/util/constant.dart';
import 'package:list_linker/util/focus_node_utils.dart';
import 'package:list_linker/util/global.dart';
import 'package:list_linker/util/haptics_helper.dart';
import 'package:list_linker/util/keyboard_utils.dart';
import 'package:list_linker/util/named_router.dart';
import 'package:list_linker/util/string_utils.dart';
import 'package:list_linker/util/user_controller.dart';
import 'package:list_linker/util/widget_utils.dart';
import 'package:list_linker/widget/alist_scaffold.dart';
import 'package:dio/dio.dart';
import 'package:floor/floor.dart';
import 'package:flustars/flustars.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:get/get.dart';

typedef LoginSuccessCallback = Function();
typedef LoginFailureCallback = Function(int code, String msg, String address);

const _bottomBarTypes1 = ["http://", "https://", "www.", "m."];
const _bottomBarTypes2 = ["www.", "m.", ".com", ".cn"];

class LoginScreen extends StatelessWidget {
  final loginScreenController = Get.put(LoginScreenController());

  LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return AlistScaffold(
      appbarTitle: Text(Intl.screenName_login.tr),
      body: Stack(
        children: [
          GestureDetector(
            onTap: () {
              Get.focusScope?.unfocus();
            },
            behavior: HitTestBehavior.translucent,
            child: SingleChildScrollView(
              padding: WidgetUtils.listViewPadding(context),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: LoginScreenContainer(),
            ),
          ),
          Obx(() => Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: buildServerUrlBottomBar(
                  context,
                  loginScreenController.bottomBarTypes,
                  loginScreenController.keyboardHeight.value > 0 &&
                      loginScreenController.addressTextFieldIsFocused.value,
                ),
              )),
        ],
      ),
    );
  }

  Widget buildServerUrlBottomBar(
      BuildContext context, List<String> bottomBarTypes, bool visible) {
    if (!visible) {
      return const SizedBox();
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      color: Theme.of(context).colorScheme.surfaceVariant,
      child: Row(
        children: [
          for (var value1 in bottomBarTypes)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ElevatedButton(
                  style: ButtonStyle(
                      padding: MaterialStateProperty.all(EdgeInsets.zero),
                      minimumSize:
                          MaterialStateProperty.all(const Size(0, 30))),
                  onPressed: () =>
                      loginScreenController.appendServerUrlText(value1),
                  child: Text(value1),
                ),
              ),
            )
        ],
      ),
    );
  }
}

class LoginScreenContainer extends StatelessWidget {
  LoginScreenContainer({super.key});

  final loginScreenController = Get.find<LoginScreenController>();

  @override
  Widget build(BuildContext context) {
    final usernameDecoration = LoginInputDecoration(
      hintText: "guest",
      labelText: Intl.loginScreen_label_username.tr,
    );
    final passwordDecoration = LoginInputDecoration(
      hintText: "password",
      labelText: Intl.loginScreen_label_password.tr,
    );
    final addressDecoration = LoginInputDecoration(
      hintText: "http://example.com:5244",
      labelText: Intl.loginScreen_label_serverUrl.tr,
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final availableWidth =
            constraints.maxWidth.isFinite ? constraints.maxWidth : 560.0;
        final formWidth = math.min(560.0, math.max(0.0, availableWidth - 40));

        return Center(
          child: SizedBox(
            width: formWidth,
            child: Padding(
              padding: const EdgeInsets.only(top: 32, bottom: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(child: Image.asset(Images.logo)),
                  LoginTextField(
                    padding: const EdgeInsets.only(top: 30),
                    icon: Image.asset(Images.loginScreenServerUrl),
                    decoration: addressDecoration,
                    controller: loginScreenController.addressController,
                    focusNode: loginScreenController.addressFocusNode,
                    keyboardType: TextInputType.url,
                    textInputAction: TextInputAction.next,
                  ),
                  LoginTextField(
                    padding: const EdgeInsets.only(top: 20),
                    icon: Image.asset(Images.loginScreenAccount),
                    decoration: usernameDecoration,
                    controller: loginScreenController.usernameController,
                    textInputAction: TextInputAction.next,
                  ),
                  LoginTextField(
                    padding: const EdgeInsets.only(top: 20),
                    obscureText: true,
                    icon: Image.asset(Images.loginScreenPassword),
                    decoration: passwordDecoration,
                    controller: loginScreenController.passwordController,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      HapticsHelper.light();
                      loginScreenController.twofaController.text = "";
                      KeyboardUtil.hideKeyboard(context);
                      loginScreenController.onLoginButtonClick(context);
                    },
                  ),
                  Obx(() => buildSSLErrorIgnoreCheckbox(context)),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () {
                      // clear the last 2fa code typed.
                      HapticsHelper.light();
                      loginScreenController.twofaController.text = "";
                      KeyboardUtil.hideKeyboard(context);
                      loginScreenController.onLoginButtonClick(context);
                    },
                    child: Center(
                      child: Text(Intl.loginScreen_button_login.tr),
                    ),
                  ),
                  const SizedBox(height: 15),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Theme.of(context).colorScheme.secondary,
                    ),
                    onPressed: () {
                      HapticsHelper.light();
                      final address =
                          loginScreenController.addressController.text.trim();
                      if (address.isEmpty) {
                        loginScreenController._tryEntryDefaultServer(context);
                      } else {
                        loginScreenController._enterVisitorMode(address);
                      }
                    },
                    child: Center(
                      child: Text(Intl.loginScreen_button_guestMode.tr),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () => Get.toNamed(NamedRouter.everything),
                    icon: const Icon(Icons.manage_search_rounded),
                    label: const Text('Everything'),
                  ),
                  if (Platform.isMacOS ||
                      Platform.isWindows ||
                      Platform.isLinux) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: loginScreenController.enterLocalWorkspace,
                      icon: const Icon(Icons.folder_open_rounded),
                      label: Text(Intl.loginScreen_button_localWorkspace.tr),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Row buildSSLErrorIgnoreCheckbox(BuildContext context) {
    return Row(
      children: [
        Checkbox(
          value: loginScreenController.ignoreSSLError.value,
          onChanged: (checked) {
            loginScreenController.setIgnoreSSLError(checked ?? false);
          },
        ),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            loginScreenController
                .setIgnoreSSLError(!loginScreenController.ignoreSSLError.value);
          },
          child: Text(Intl.loginScreen_checkbox_ignoreSSLError.tr),
        ),
      ],
    );
  }
}

class LoginInputDecoration extends InputDecoration {
  LoginInputDecoration({required String hintText, required String labelText})
      : super(
          hintText: hintText,
          border: const OutlineInputBorder(),
          isCollapsed: true,
          label: Text(labelText),
          isDense: true,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 11, vertical: 12),
        );
}

class LoginScreenController extends GetxController with WidgetsBindingObserver {
  final UserController userController = Get.find();
  final AlistDatabaseController _databaseController = Get.find();
  final FocusNode addressFocusNode = FocusNode();
  final addressController = TextEditingController();
  final usernameController = TextEditingController();
  final passwordController = TextEditingController();
  final twofaController = TextEditingController();
  final CancelToken _cancelToken = CancelToken();
  var keyboardHeight = 0.0.obs;
  var bottomBarTypes = _bottomBarTypes1.obs;
  var addressTextFieldIsFocused = false.obs;

  var ignoreSSLError = false.obs;

  void setIgnoreSSLError(bool value) {
    HapticsHelper.soft();
    ignoreSSLError.value = value;
    setAppIgnoreSSLErrors(value);
    SpUtil.putBool(AlistConstant.ignoreSSLError, value);
  }

  @override
  void onInit() {
    super.onInit();
    addressController.addListener(() {
      var text = addressController.text.trim();
      bottomBarTypes.value = text.isEmpty ? _bottomBarTypes1 : _bottomBarTypes2;
    });
    ignoreSSLError.value =
        SpUtil.getBool(AlistConstant.ignoreSSLError) ?? false;

    addressController.text = userController.user().serverUrl;
    String username = userController.user().username;
    if ("guest" != username) {
      usernameController.text = username;
    }
    passwordController.text = userController.user().password ?? "";
    bool isAgreePrivacyPolicy =
        SpUtil.getBool(AlistConstant.isAgreePrivacyPolicy) ?? false;
    if (!isAgreePrivacyPolicy) {
      Future.delayed(const Duration(microseconds: 200))
          .then((value) => _showAgreementDialog());
    }
    WidgetsBinding.instance.addObserver(this);
    addressFocusNode.addListener(() {
      addressTextFieldIsFocused.value = addressFocusNode.hasFocus;
    });
  }

  @override
  void didChangeMetrics() {
    super.didChangeMetrics();
    WidgetsBinding.instance.addPostFrameCallback((timeStamp) {
      if (Get.context != null) {
        keyboardHeight.value = MediaQuery.of(Get.context!).viewInsets.bottom;
      }
    });
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  static int currentTimeMillis() {
    return DateTime.now().millisecondsSinceEpoch;
  }

  Future<void> _login(String address,
      {bool ignoreDavCheck = false,
      required LoginSuccessCallback onSuccess,
      required LoginFailureCallback onFailure}) async {
    if (address.isEmpty) {
      SmartDialog.showToast(Intl.loginScreen_tips_serverUrlError.tr);
      return;
    }

    if (!address.endsWith("/")) {
      address = "$address/";
    }

    if (!ignoreDavCheck && address.endsWith("/dav/")) {
      _showDavTipsDialog(isLogin: true);
      return;
    }

    var username = usernameController.text.trim();
    var password = passwordController.text.trim();
    var twofaCode = twofaController.text.trim();
    if (username.isEmpty && password.isEmpty) {
      _enterVisitorMode(address);
      return;
    }

    if (!_checkServerUrl(address)) {
      SmartDialog.showToast(Intl.loginScreen_tips_serverUrlError.tr);
      return;
    }
    if (!address.startsWith("http://") && !address.startsWith("https://")) {
      address = "http://$address";
    }
    if (username.isEmpty || password.isEmpty) {
      SmartDialog.showToast(Intl.loginScreen_tips_usernameOrPasswordEmpty.tr);
      return;
    }

    try {
      Uri.parse(address);
    } catch (e) {
      SmartDialog.showToast(Intl.loginScreen_tips_serverUrlError.tr);
      return;
    }

    SmartDialog.showLoading();
    var baseUrl = "${address}api/";
    DioUtils.instance.configAgain(baseUrl, ignoreSSLError.value);
    DioUtils.instance.requestNetwork<LoginRespEntity>(
      Method.post,
      "auth/login",
      params: {
        'username': username,
        'password': password,
        'otp_code': twofaCode,
      },
      options:
          Options(followRedirects: false, headers: {AlistConstant.noAuth: 1}),
      cancelToken: _cancelToken,
      onSuccess: (data) {
        var user = User(
          baseUrl: baseUrl,
          serverUrl: address,
          username: username,
          password: password,
          token: data!.token,
          guest: false,
        );
        userController.login(user);
        SpUtil.putBool(AlistConstant.ignoreSSLError, ignoreSSLError.value);
        _insertUser2Database(user);
        onSuccess();
      },
      onError: (code, message) => onFailure(code, message, address),
    );
  }

  @transaction
  void _insertUser2Database(User user) async {
    var original = await _databaseController.serverDao
        .findServer(user.serverUrl, user.username);
    if (original != null) {
      await _databaseController.serverDao.deleteServer(original);
    }

    await _databaseController.serverDao.insertServer(
      Server(
        name: user.username,
        serverUrl: user.serverUrl,
        guest: user.guest,
        userId: user.username,
        password: user.password ?? "",
        token: user.token ?? "",
        ignoreSSLError: ignoreSSLError.value,
        createTime: currentTimeMillis(),
        updateTime: currentTimeMillis(),
      ),
    );
  }

  bool _checkServerUrl(String serverUrl) {
    if (serverUrl.isEmpty) {
      return false;
    }
    if (serverUrl.contains(" ")) {
      return false;
    }
    return true;
  }

  _enterVisitorMode(String address,
      {bool useDemoServer = false, bool ignoreDavCheck = false}) {
    if (!address.endsWith("/")) {
      address = "$address/";
    }
    if (!_checkServerUrl(address)) {
      SmartDialog.showToast(Intl.loginScreen_tips_serverUrlError.tr);
      return;
    }
    if (!address.startsWith("http://") && !address.startsWith("https://")) {
      address = "http://$address";
    }
    if (!ignoreDavCheck && address.endsWith("/dav/")) {
      _showDavTipsDialog(isLogin: false);
      return;
    }

    var baseUrl = "${address}api/";
    DioUtils.instance.configAgain(baseUrl, ignoreSSLError.value);
    SmartDialog.showLoading(
        msg: "checking...", backDismiss: false, clickMaskDismiss: false);
    DioUtils.instance.requestNetwork<MyInfoResp>(Method.get, "me",
        options:
            Options(followRedirects: false, headers: {AlistConstant.noAuth: 1}),
        onSuccess: (data) {
      if (data?.disabled == true) {
        SmartDialog.showToast(Intl.loginScreen_tips_guestAccountDisabled.tr);
      } else {
        _doAfterEnterVisitorMode(
          baseUrl,
          address,
          data?.username,
          data?.basePath,
          useDemoServer: useDemoServer,
        );
      }
      SmartDialog.dismiss();
    }, onError: (code, message) {
      if (code == 301) {
        var baseUrl = message.substringBeforeLast("api/me")!;
        addressController.text = baseUrl;
        _enterVisitorMode(baseUrl, useDemoServer: useDemoServer);
        return;
      }
      SmartDialog.showToast(message);
      SmartDialog.dismiss();
    });
  }

  void _doAfterEnterVisitorMode(
      String baseUrl, String address, String? username, String? basePath,
      {bool useDemoServer = false}) {
    SpUtil.putBool(AlistConstant.ignoreSSLError, ignoreSSLError.value);
    var user = User(
      baseUrl: baseUrl,
      serverUrl: address,
      username: username ?? "guest",
      password: null,
      token: null,
      guest: true,
      basePath: basePath,
      useDemoServer: useDemoServer,
    );
    userController.login(user);
    if (!useDemoServer) {
      _insertUser2Database(user);
    }
    _goHomeScreen();
  }

  void _tryEntryDefaultServer(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    SmartDialog.show(builder: (_) {
      return AlertDialog(
        title: Text(Intl.guestModeDialog_title.tr),
        content: Text(Intl.guestModeDialog_content.tr),
        actions: [
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
            },
            child: Text(
              Intl.guestModeDialog_btn_cancel.tr,
              style: TextStyle(color: Theme.of(context).colorScheme.secondary),
            ),
          ),
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
              Future.delayed(Duration.zero).then(
                (value) => _enterVisitorMode(Global.demoServerBaseUrl,
                    useDemoServer: true),
              );
            },
            child: Text(Intl.guestModeDialog_btn_ok.tr),
          ),
        ],
      );
    });
  }

  onLoginButtonClick(BuildContext context,
      {bool ignoreDavCheck = false, String? address}) {
    address ??= addressController.text.trim();
    _login(
      address,
      ignoreDavCheck: ignoreDavCheck,
      onSuccess: () {
        SmartDialog.dismiss();
        _goHomeScreen();
      },
      onFailure: (code, message, address) {
        SmartDialog.dismiss();
        if (!context.mounted) {
          return;
        }

        if (code == 301) {
          // redirect
          addressController.text = message;
          onLoginButtonClick(context);
          return;
        }
        if (code == 402) {
          // need 2FA code
          if (twofaController.text.isNotEmpty) {
            twofaController.clear();
            SmartDialog.showToast(message);
          }
          FocusManager.instance.primaryFocus?.unfocus();
          _showType2FACodeDialog(context);
          return;
        }
        if (code == 404) {
          SmartDialog.showToast(Intl.loginScreen_tips_serverUrlError.tr);
          return;
        }
        SmartDialog.showToast(message);
      },
    );
  }

  Future<void> _goHomeScreen() async {
    try {
      Get.until((route) => route.isFirst,
          id: AlistRouter.fileListRouterStackId);
    } catch (e) {
      // ignored
    }
    await Get.offAllNamed(NamedRouter.home);
  }

  Future<void> enterLocalWorkspace() async {
    await Get.offAllNamed(
      NamedRouter.home,
      arguments: const {'offline': true},
    );
  }

  // Used to request network access when entering the app for the first time
  // just for IOS
  void _testNetwork() async {
    await Future.delayed(const Duration(seconds: 1));
    DioUtils.instance.requestNetwork(Method.get, "/").catchError((e) {});
  }

  _showAgreementDialog() {
    FocusManager.instance.primaryFocus?.unfocus();
    SmartDialog.show(
      clickMaskDismiss: false,
      backDismiss: false,
      builder: (context) {
        return AlertDialog(
          title: Text(Intl.privacyDialog_title.tr),
          content: RichText(
              text: TextSpan(children: [
            TextSpan(
                text: Intl.privacyDialog_content_part1.tr,
                style: Theme.of(context).textTheme.bodyMedium),
            TextSpan(
                text: Intl.privacyDialog_link.tr,
                style: Theme.of(context)
                    .textTheme
                    .bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.primary),
                recognizer: TapGestureRecognizer()
                  ..onTap = () async {
                    SmartDialog.dismiss();
                    await _goPrivacyPolicyPage();
                    _showAgreementDialog();
                  }),
            TextSpan(
                text: Intl.privacyDialog_content_part2.tr,
                style: Theme.of(context).textTheme.bodyMedium),
          ])),
          actions: [
            TextButton(
                onPressed: () {
                  SmartDialog.dismiss();
                  exit(0);
                },
                child: Text(Intl.privacyDialog_btn_cancel.tr)),
            TextButton(
              onPressed: () {
                SmartDialog.dismiss();
                _testNetwork();
                SpUtil.putBool(AlistConstant.isAgreePrivacyPolicy, true);
              },
              child: Text(Intl.privacyDialog_btn_ok.tr),
            )
          ],
        );
      },
    );
  }

  Future<void> _goPrivacyPolicyPage() async {
    String local = "en_US";
    if (Get.locale?.toString().startsWith("zh_") == true) {
      local = "zh";
    }

    final url =
        "https://${Global.configServerHost}/listlinker_h5/privacyPolicy?lang=$local";
    await Get.toNamed(
      NamedRouter.web,
      arguments: {"url": url},
    );
  }

  void _showType2FACodeDialog(BuildContext context) {
    FocusManager.instance.primaryFocus?.unfocus();
    FocusNode focusNode = FocusNode().autoFocus();
    SmartDialog.show(
        clickMaskDismiss: false,
        builder: (_) {
          return AlertDialog(
            title: Text(Intl.twofaCodeDialog_title.tr),
            content: TextField(
              controller: twofaController,
              focusNode: focusNode,
              autofocus: true,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) {
                SmartDialog.dismiss();
                _onConfirm(context);
              },
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isCollapsed: true,
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 11, vertical: 12),
              ),
            ),
            actions: [
              TextButton(
                  onPressed: () {
                    twofaController.text = "";
                    SmartDialog.dismiss();
                  },
                  child: Text(
                    Intl.twofaCodeDialog_btn_cancel.tr,
                    style: TextStyle(
                        color: Theme.of(context).colorScheme.secondary),
                  )),
              TextButton(
                  onPressed: () {
                    SmartDialog.dismiss();
                    _onConfirm(context);
                  },
                  child: Text(
                    Intl.twofaCodeDialog_btn_ok.tr,
                  ))
            ],
          );
        });
  }

  void _onConfirm(BuildContext context) {
    var twofaCode = twofaController.text.trim();
    if (twofaCode.isEmpty) {
      SmartDialog.showToast(Intl.twofaCodeDialog_tips_codeEmpty.tr);
      return;
    }

    KeyboardUtil.hideKeyboard(context);
    onLoginButtonClick(context);
  }

  appendServerUrlText(String text) {
    var offset = addressController.selection.baseOffset;
    var originalText = addressController.text;
    addressController.text =
        "${originalText.substring(0, offset)}$text${originalText.substring(offset)}";
    addressController.selection =
        TextSelection.fromPosition(TextPosition(offset: offset + text.length));
  }

  void _showDavTipsDialog({bool isLogin = false}) {
    FocusManager.instance.primaryFocus?.unfocus();
    SmartDialog.show(builder: (context) {
      return AlertDialog(
        title: Text(Intl.davTipsDialog_title.tr),
        content: Text(Intl.davTipsDialog_content.tr),
        actions: [
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
            },
            child: Text(
              Intl.davTipsDialog_btn_cancel.tr,
            ),
          ),
          TextButton(
            onPressed: () {
              SmartDialog.dismiss();
              if (isLogin) {
                onLoginButtonClick(context, ignoreDavCheck: true);
              } else {
                var address = addressController.text.trim();
                _enterVisitorMode(address, ignoreDavCheck: true);
              }
            },
            child: Text(
              Intl.davTipsDialog_btn_ok.tr,
            ),
          ),
        ],
      );
    });
  }
}

class LoginTextField extends StatelessWidget {
  const LoginTextField({
    super.key,
    required this.icon,
    required this.decoration,
    required this.controller,
    required this.padding,
    this.obscureText = false,
    this.keyboardType,
    this.focusNode,
    this.textInputAction,
    this.onSubmitted,
  });

  final InputDecoration decoration;
  final TextEditingController controller;
  final Widget icon;
  final EdgeInsetsGeometry padding;
  final bool obscureText;
  final TextInputType? keyboardType;
  final FocusNode? focusNode;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: icon,
          ),
          Expanded(
            child: TextField(
              decoration: decoration,
              controller: controller,
              obscureText: obscureText,
              focusNode: focusNode,
              keyboardType: keyboardType,
              textInputAction: textInputAction,
              onSubmitted: onSubmitted,
            ),
          )
        ],
      ),
    );
  }
}
