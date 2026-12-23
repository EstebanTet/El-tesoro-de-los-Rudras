import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/settings_service.dart';
import '../core/retroachievements/ra_client.dart';
import '../core/retroachievements/ra_login_channel.dart';
import '../core/retroachievements/ra_models.dart';
import '../library/library_controller.dart';
import 'ra_emulator_login_controller.dart';

/// Settings screen: ROM folder, screens, controls, picture and achievements.
class SettingsController extends GetxController with WidgetsBindingObserver {
  SettingsController({RaLoginChannel? raLoginChannel})
      : _raLoginChannel = raLoginChannel ?? const RaLoginChannel();

  final RaLoginChannel _raLoginChannel;

  final settings = Get.find<SettingsService>();
  final display = Get.find<DisplayBridge>();

  late final raUserCtrl = TextEditingController(text: config.raUser ?? '');
  late final raKeyCtrl = TextEditingController(text: config.raApiKey ?? '');

  /// Index of the section shown on the right (left menu selection).
  final section = 0.obs;

  /// Phone held upright: the chosen section is open over the section list.
  final sectionOpen = false.obs;

  final raProfile = Rxn<RaProfile>();
  final raError = RxnString();
  final raChecking = false.obs;
  final raKeyVisible = false.obs;

  /* Optional: only the built-in emulator needs it, to get the token that lets it unlock
     achievements. It lives in this field alone, is cleared after the attempt and is never
     stored or logged. */
  final raPasswordCtrl = TextEditingController();
  final raPasswordVisible = false.obs;

  /// The login of the built-in emulator (user and password), which RetroAchievements requires
  /// before it lets an achievement be unlocked. The user is the account's, locked.
  late final emulatorLogin = RaEmulatorLoginController(
    channel: _raLoginChannel,
    fixedUser: () => config.raUser,
  );

  /// Translation key of the last emulator login error.
  final raEmulatorError = RxnString();

  /// Version of this app, for About.
  final version = RxnString();

  AppConfig get config => settings.config.value;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    display.appVersion().then((v) => version.value = v);
    verifyRetroAchievements();
    refreshEmulatorLogin();
  }

  Future<void> pickRomFolder() async {
    if (Get.isRegistered<LibraryController>()) await Get.find<LibraryController>().pickFolder();
  }

  void setAutoShowBottom(bool v) =>
      settings.update(config.copyWith(autoShowBottom: v));

  void setPhoneLayout(PhoneLayout v) =>
      settings.update(config.copyWith(phoneLayout: v));

  /// Moves the panel to the other display; a panel already shown is shown
  /// again there.
  Future<void> setPanelDisplay(int id) async {
    await settings.update(config.copyWith(panelDisplayId: id));
    if (display.bottomShowing.value) {
      await display.hide();
      await display.show(config);
    }
  }

  Future<void> refreshEmulatorLogin() async {
    await emulatorLogin.refresh();
  }

  /// Saves the RetroAchievements account and checks it with the API; with a
  /// password, also signs the built-in emulator in.
  Future<void> saveRetroAchievements() async {
    await settings.update(
        config.withRetroAchievements(raUserCtrl.text, raKeyCtrl.text));
    await verifyRetroAchievements();
    if (raProfile.value != null) {
      await _dropEmulatorLoginOfOtherUser();
      await _signInEmulator();
    }
    if (Get.isRegistered<LibraryController>()) {
      Get.find<LibraryController>().hashGame();
    }
  }

  /* The emulator and the account must be the same user: a token of another user name is dropped. */
  Future<void> _dropEmulatorLoginOfOtherUser() async {
    final emulator = await _raLoginChannel.status();
    final user = raUserCtrl.text.trim();
    if (emulator.loggedIn && emulator.user?.toLowerCase() != user.toLowerCase()) {
      await _raLoginChannel.logout();
    }
    await refreshEmulatorLogin();
  }

  Future<void> _signInEmulator() async {
    final password = raPasswordCtrl.text;
    final user = raUserCtrl.text.trim();
    raEmulatorError.value = null;
    if (password.isEmpty || user.isEmpty) return;
    try {
      final result = await _raLoginChannel.login(user, password);
      raEmulatorError.value = result.ok ? null : result.error;
    } finally {
      raPasswordCtrl.clear();
      await refreshEmulatorLogin();
    }
  }

  Future<void> verifyRetroAchievements() async {
    raProfile.value = null;
    raError.value = null;
    final c = config;
    if (!c.hasRetroAchievements) return;
    raChecking.value = true;
    try {
      raProfile.value = await RaClient(user: c.raUser!, apiKey: c.raApiKey!).profile();
    } on RaException catch (e) {
      raError.value = e.error.key;
    } finally {
      raChecking.value = false;
    }
  }

  Future<void> clearRetroAchievements() async {
    raUserCtrl.clear();
    raKeyCtrl.clear();
    raPasswordCtrl.clear();
    raProfile.value = null;
    raError.value = null;
    raEmulatorError.value = null;
    await settings.update(config.withRetroAchievements(null, null));
    await _raLoginChannel.logout();
    await refreshEmulatorLogin();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Coming back from the overlay settings screen.
    if (state == AppLifecycleState.resumed) {
      display.refresh();
    }
  }

  void setPanelSize(double percent) =>
      settings.update(config.copyWith(panelSize: percent.round()));

  void setPollHz(double hz) =>
      settings.update(config.copyWith(pollHz: hz.round()));

  /// [tag] of a language, or [likeTheGame].
  void setLocale(String tag) => settings.update(
      tag == likeTheGame ? config.copyWith(followGame: true) : config.copyWith(followGame: false, localeTag: tag));
  static const likeTheGame = 'game';
  void setLightTheme(bool light) => settings.update(config.copyWith(lightTheme: light));


  void setShaderBottom(bool v) => settings.update(config.copyWith(shaderBottom: v));

  /// Picks the preset and turns shaders on, since choosing one means wanting it. Null forgets the choice.
  void setShaderId(String? id) => settings.update(id == null
      ? config.copyWith(clearShaderId: true, shaderEnabled: false)
      : config.copyWith(shaderId: id, shaderEnabled: true));

  /// A phone with one screen (the on-screen controls and the upright
  /// layout apply there). An empty display list (tests) is not a phone.
  bool get onPhone =>
      display.displays.isNotEmpty && display.displays.every((d) => d.isDefault);

  void setFastForwardSound(FastForwardSound v) =>
      settings.update(config.copyWith(fastForwardSound: v));

  void setDisplayMode(DisplayMode m) =>
      settings.update(config.copyWith(displayMode: m));

  Future<void> toggleBottom() async {
    if (display.bottomShowing.value) {
      await display.hide();
    } else {
      await display.show(config);
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    emulatorLogin.dispose();
    raUserCtrl.dispose();
    raKeyCtrl.dispose();
    raPasswordCtrl.dispose();
    super.onClose();
  }
}
