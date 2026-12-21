import 'package:flutter/services.dart';

/// Asks the native side to let the bottom-screen window take input focus.
///
/// That window is never focusable, so the game's buttons keep going to the game; a text field
/// there gets no keyboard until the window is made focusable, and it is made unfocusable again
/// when the typing ends.
class BottomWindowFocus {
  const BottomWindowFocus([this._channel = const MethodChannel('com.sebappz.dsnes/bottom')]);

  final MethodChannel _channel;

  /// Makes the window focusable (or not) and, when it is, asks again for the keyboard: the
  /// field asked for it before the window could receive it.
  Future<void> set({required bool focusable}) async {
    try {
      await _channel.invokeMethod<void>('setFocusable', focusable);
      if (focusable) await SystemChannels.textInput.invokeMethod<void>('TextInput.show');
    } on MissingPluginException {
      // Settings run on the main engine, which has no such window.
    } on PlatformException {
      // The window is gone; nothing to change.
    }
  }
}
