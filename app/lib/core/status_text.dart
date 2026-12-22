import 'package:get/get.dart';

import 'memory/memory_source.dart';

/// Translated, one-line state of the game.
String statusLabel(CoreStatus status) => switch (status.state) {
      CoreState.playing => 'status_playing'.tr,
      CoreState.paused => 'status_paused'.tr,
      _ => 'status_contentless'.tr,
    };
