import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'app_config.dart';

/// Info about one Android display, from DisplayManager.
class DisplayInfo {
  const DisplayInfo({
    required this.id,
    required this.name,
    required this.width,
    required this.height,
    required this.refreshRate,
    required this.isDefault,
    required this.isPresentation,
  });

  final int id;
  final String name;
  final int width;
  final int height;
  final double refreshRate;
  final bool isDefault;
  final bool isPresentation;

  factory DisplayInfo.fromMap(Map m) => DisplayInfo(
        id: (m['id'] as num).toInt(),
        name: m['name'] as String? ?? '',
        width: (m['width'] as num?)?.toInt() ?? 0,
        height: (m['height'] as num?)?.toInt() ?? 0,
        refreshRate: (m['refreshRate'] as num?)?.toDouble() ?? 0,
        isDefault: m['isDefault'] as bool? ?? false,
        isPresentation: m['isPresentation'] as bool? ?? false,
      );
}

/// Top engine side of the native bottom-screen controller
/// (`BottomScreenController.kt`).
class DisplayBridge extends GetxService {
  static const channel = MethodChannel('com.sebappz.dsnes/display');

  final bottomShowing = false.obs;
  final lastError = RxnString();
  final displays = <DisplayInfo>[].obs;
  final canDrawOverlays = false.obs;

  @override
  void onInit() {
    super.onInit();
    channel.setMethodCallHandler((call) async {
      if (call.method == 'onBottomStateChanged') {
        final args = (call.arguments as Map?) ?? const {};
        bottomShowing.value = args['showing'] as bool? ?? false;
        lastError.value = args['error'] as String?;
      }
      return null;
    });
    refresh();
  }

  Future<void> refresh() async {
    try {
      final list = await channel.invokeListMethod<Map>('getDisplays') ?? [];
      displays.assignAll(list.map(DisplayInfo.fromMap));
      canDrawOverlays.value =
          await channel.invokeMethod<bool>('canDrawOverlays') ?? false;
      bottomShowing.value =
          await channel.invokeMethod<bool>('isBottomShowing') ?? false;
    } on MissingPluginException {
      // Not on Android (tests): leave defaults.
    }
  }

  /// Version of this app; null outside Android (tests).
  Future<String?> appVersion() async {
    try {
      return await channel.invokeMethod<String>('appVersion');
    } on MissingPluginException {
      return null;
    }
  }

  bool get hasSecondaryDisplay => displays.any((d) => !d.isDefault);

  Future<void> show(AppConfig config) async {
    lastError.value = null;
    await setPanelDisplay(config.panelDisplayId);
    try {
      await channel.invokeMethod('showBottom', {
        'mode': config.displayMode.name,
        'config': config.encode(),
        // The foreground-service notification is native UI: send its text
        // already translated.
        'notificationTitle': 'notif_title'.tr,
        'notificationText': 'notif_text'.tr,
        'notificationHide': 'notif_hide'.tr,
      });
    } on PlatformException catch (e) {
      lastError.value = e.code;
    }
  }

  Future<void> hide() async {
    try {
      await channel.invokeMethod('hideBottom');
    } on PlatformException catch (e) {
      lastError.value = e.code;
    }
  }

  /// Pushes new settings (including the language) to the bottom engine.
  Future<void> sendConfig(AppConfig config) async {
    try {
      await channel.invokeMethod('sendConfig', {'config': config.encode()});
    } on MissingPluginException {
      // tests
    }
  }

  /// Tells Android code which display gets the panel and which the game.
  /// [AppConfig.autoPanelDisplay] lets Android code pick.
  Future<void> setPanelDisplay(int id) async {
    try {
      await channel.invokeMethod('setPanelDisplay', {'id': id});
    } on MissingPluginException {
      // tests
    }
  }

  Future<void> requestOverlayPermission() async {
    await channel.invokeMethod('requestOverlayPermission');
  }
}
