import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../bottom/bottom_window_focus.dart';
import '../core/retroachievements/ra_login_channel.dart';
import '../core/retroachievements/ra_login_status.dart';

/// Login of the built-in emulator (user and password). The password lives
/// only in [passwordCtrl], is cleared as soon as the attempt ends, and is
/// never stored or logged.
class RaEmulatorLoginController {
  RaEmulatorLoginController({
    RaLoginChannel? channel,
    this.onUserChanged,
    this.windowFocus,
    this.fixedUser,
  }) : _channel = channel ?? const RaLoginChannel() {
    userFocus.addListener(_syncWindowFocus);
    passwordFocus.addListener(_syncWindowFocus);
  }

  final RaLoginChannel _channel;

  /// Set where the form sits in the bottom-screen window, which only takes the keyboard while a field has focus.
  final BottomWindowFocus? windowFocus;

  /// The account's user name when it is already known: the form shows it, locked, because the
  /// emulator must sign in as the same user.
  final String? Function()? fixedUser;

  bool get userLocked => (fixedUser?.call() ?? '').isNotEmpty;

  /// Called with the user name after a successful login.
  final void Function(String user)? onUserChanged;

  final userFocus = FocusNode();
  final passwordFocus = FocusNode();
  final userCtrl = TextEditingController();
  final passwordCtrl = TextEditingController();

  final status = RaLoginStatus.loggedOut.obs;

  /// True once [status] holds an answer of the platform: until then "signed out" is a guess.
  final checked = false.obs;
  final busy = false.obs;
  final passwordVisible = false.obs;

  /// Translation key of the last login error.
  final error = RxnString();

  /// The form left the screen: the window must stop taking the game's buttons.
  void releaseWindowFocus() => windowFocus?.set(focusable: false);

  void _syncWindowFocus() => windowFocus?.set(focusable: userFocus.hasFocus || passwordFocus.hasFocus);

  Future<void> refresh() async {
    final fixed = fixedUser?.call();
    if (fixed != null && fixed.isNotEmpty) userCtrl.text = fixed;
    status.value = await _channel.status();
    checked.value = true;
  }

  /// Known to be signed out (not just not asked yet).
  bool get loginPending => checked.value && !status.value.loggedIn;

  Future<void> login() async {
    if (busy.value) return;
    final user = userCtrl.text.trim();
    final password = passwordCtrl.text;
    if (user.isEmpty || password.isEmpty) {
      error.value = 'ra_login_bad_credentials';
      return;
    }
    busy.value = true;
    error.value = null;
    try {
      final result = await _channel.login(user, password);
      if (result.ok) {
        FocusManager.instance.primaryFocus?.unfocus();
        await refresh();
        onUserChanged?.call(status.value.user ?? user);
      } else {
        error.value = result.error;
      }
    } finally {
      passwordCtrl.clear();
      busy.value = false;
    }
  }

  Future<void> logout() async {
    await _channel.logout();
    error.value = null;
    await refresh();
  }

  void dispose() {
    userFocus.removeListener(_syncWindowFocus);
    passwordFocus.removeListener(_syncWindowFocus);
    windowFocus?.set(focusable: false);
    userFocus.dispose();
    passwordFocus.dispose();
    userCtrl.dispose();
    passwordCtrl.dispose();
  }
}
