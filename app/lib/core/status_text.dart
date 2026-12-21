import 'package:get/get.dart';

import 'memory/memory_source.dart';

/// Translated, one-line connection state shared by both screens.
String connectionLabel({required String? version, required CoreStatus status}) {
  if (version == null) return 'status_disconnected'.tr;
  return switch (status.state) {
    CoreState.contentless => 'status_contentless'.tr,
    CoreState.playing => 'status_playing'.tr,
    CoreState.paused => 'status_paused'.tr,
    CoreState.unknown => 'status_connected'.tr,
  };
}
