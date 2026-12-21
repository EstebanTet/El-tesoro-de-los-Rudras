import 'dart:async';

import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../profiles/profile_engine.dart';

/// Decides when the panel has been left open with no game: once a game has
/// run, [delay] in a row without one (the emulator closed, or RetroArch quit
/// or went back to its menu) means the player is done. Until a game has run
/// it never fires, so a panel opened by hand (DEV tools) stays up.
class PanelIdleRule {
  PanelIdleRule({this.delay = const Duration(seconds: 60)});

  final Duration delay;
  bool _armed = false;
  DateTime? _idleSince;

  /// Returns true once when the panel should close.
  bool update({required bool hasGame, required DateTime now}) {
    if (hasGame) {
      _armed = true;
      _idleSince = null;
      return false;
    }
    if (!_armed) return false;
    final since = _idleSince ??= now;
    if (now.difference(since) < delay) return false;
    _armed = false;
    _idleSince = null;
    return true;
  }
}

/// Closes the bottom screen through the native side when [PanelIdleRule]
/// says the game is over.
class PanelIdleWatch extends GetxService {
  PanelIdleWatch(this.engine, this.channel);

  final ProfileEngine engine;
  final MethodChannel channel;
  final rule = PanelIdleRule();
  Timer? _timer;

  @override
  void onInit() {
    super.onInit();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _check());
  }

  void _check() {
    final hasGame = engine.connected && engine.status.value.hasContent;
    if (rule.update(hasGame: hasGame, now: DateTime.now())) {
      channel.invokeMethod('hideSelf');
    }
  }

  @override
  void onClose() {
    _timer?.cancel();
    super.onClose();
  }
}
