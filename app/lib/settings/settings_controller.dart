import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../core/app_config.dart';
import '../core/display_bridge.dart';
import '../core/memory/memory_source.dart';
import '../core/memory/retroarch_udp_source.dart';
import '../core/settings_service.dart';
import '../core/retroachievements/ra_client.dart';
import '../core/retroachievements/ra_login_channel.dart';
import '../core/retroachievements/ra_models.dart';
import '../library/library_bridge.dart';
import '../library/library_controller.dart';
import 'ra_emulator_login_controller.dart';

/// Settings screen: library folder, RetroArch launch options, connection
/// probe (1 Hz), bottom screen toggle and DEV options. The real polling happens in the bottom engine.
class SettingsController extends GetxController with WidgetsBindingObserver {
  SettingsController({RaLoginChannel? raLoginChannel})
      : _raLoginChannel = raLoginChannel ?? const RaLoginChannel();

  final RaLoginChannel _raLoginChannel;

  final settings = Get.find<SettingsService>();
  final display = Get.find<DisplayBridge>();

  late final hostCtrl = TextEditingController(text: config.host);
  late final portCtrl = TextEditingController(text: '${config.port}');
  late final hexStartCtrl =
      TextEditingController(text: config.hexStart.toRadixString(16).toUpperCase());
  late final hexLengthCtrl = TextEditingController(text: '${config.hexLength}');

  final _library = const LibraryBridge();
  late final corePathCtrl = TextEditingController(text: config.corePath ?? '');
  final retroArchInstalls = <RetroArchInstall>[].obs;

  late final raUserCtrl = TextEditingController(text: config.raUser ?? '');
  late final raKeyCtrl = TextEditingController(text: config.raApiKey ?? '');

  /// Index of the section shown on the right (left menu selection).
  final section = 0.obs;

  /// Phone held upright: the chosen section is open over the section list.
  final sectionOpen = false.obs;

  /// Game name typed in "Request a game".
  final requestCtrl = TextEditingController();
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

  final version = RxnString();
  final status = CoreStatus.unknown.obs;
  final formError = RxnString();

  MemorySource? _probe;
  Timer? _timer;

  AppConfig get config => settings.config.value;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _startProbe();
    _loadRetroArch();
    verifyRetroAchievements();
    refreshEmulatorLogin();
  }

  Future<void> _loadRetroArch() async =>
      retroArchInstalls.assignAll(await _library.retroArchPackages());

  Future<void> pickRomFolder() async {
    final picked = await _library.pickFolder();
    if (picked == null) return;
    await settings.update(
        config.withRomFolder(uri: picked.uri, path: picked.path, label: picked.label));
    if (Get.isRegistered<LibraryController>()) {
      await Get.find<LibraryController>().scan();
    }
  }

  void setRetroArchPackage(String pkg) =>
      settings.update(config.copyWith(retroarchPackage: pkg));

  void setCore(String core) => settings.update(config.copyWith(core: core));

  Future<void> saveCorePath() async {
    final p = corePathCtrl.text.trim();
    await settings.update(
        p.isEmpty ? config.withoutCorePath() : config.copyWith(corePath: p));
  }

  void setDownloadCovers(bool v) =>
      settings.update(config.copyWith(downloadCovers: v));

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
      Get.find<LibraryController>().hashLibrary();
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
    // Coming back from RetroArch / the overlay settings screen.
    if (state == AppLifecycleState.resumed) {
      display.refresh();
      _loadRetroArch();
    }
  }

  void _startProbe() {
    _timer?.cancel();
    _probe?.dispose();
    _probe = RetroArchUdpSource(host: config.host, port: config.port);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _poll());
    _poll();
  }

  Future<void> _poll() async {
    final p = _probe!;
    final v = await p.version();
    version.value = v;
    status.value = v == null ? CoreStatus.unknown : await p.status();
  }

  Future<void> saveConnection() async {
    final host = hostCtrl.text.trim();
    final port = int.tryParse(portCtrl.text.trim());
    if (host.isEmpty) {
      formError.value = 'invalid_host';
      return;
    }
    if (port == null || port < 1 || port > 65535) {
      formError.value = 'invalid_port';
      return;
    }
    formError.value = null;
    await settings.update(config.copyWith(host: host, port: port));
    _startProbe();
  }

  Future<void> saveHexRange() async {
    final start = int.tryParse(
        hexStartCtrl.text.trim().replaceFirst(RegExp(r'^(0x|\$)'), ''),
        radix: 16);
    final length = int.tryParse(hexLengthCtrl.text.trim());
    if (start == null || start < 0 || start > 0xFFFFFF) {
      formError.value = 'invalid_address';
      return;
    }
    if (length == null || length < 16 || length > AppConfig.maxHexLength) {
      formError.value = 'invalid_length';
      return;
    }
    formError.value = null;
    await settings.update(config.copyWith(hexStart: start, hexLength: length));
  }

  void setPollHz(double hz) =>
      settings.update(config.copyWith(pollHz: hz.round()));

  void setLocale(String tag) => settings.update(config.copyWith(localeTag: tag));
  void setLightTheme(bool light) => settings.update(config.copyWith(lightTheme: light));

  void setDevMode(bool v) => settings.update(config.copyWith(devMode: v));

  void setShowEmuStats(bool v) => settings.update(config.copyWith(showEmuStats: v));
  void setTouchDiagonals(bool v) => settings.update(config.copyWith(touchDiagonals: v));

  void setShaderEnabled(bool v) => settings.update(config.copyWith(shaderEnabled: v));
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

  void setEmulator(Emulator e) => settings.update(config.copyWith(emulator: e));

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
    _timer?.cancel();
    _probe?.dispose();
    hostCtrl.dispose();
    emulatorLogin.dispose();
    portCtrl.dispose();
    hexStartCtrl.dispose();
    hexLengthCtrl.dispose();
    corePathCtrl.dispose();
    raUserCtrl.dispose();
    raKeyCtrl.dispose();
    raPasswordCtrl.dispose();
    requestCtrl.dispose();
    super.onClose();
  }
}
