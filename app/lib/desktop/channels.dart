import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

typedef Answer = Future<Object?> Function(MethodCall call);

/// Answers here, in Dart, the channels that on Android are Kotlin's.
class DesktopBinding extends WidgetsFlutterBinding {
  DesktopBinding(this._answers);

  final Map<String, Answer> _answers;

  @override
  BinaryMessenger createBinaryMessenger() => _Messenger(super.createBinaryMessenger(), _answers);
}

class _Messenger implements BinaryMessenger {
  _Messenger(this._engine, this._answers);
  final BinaryMessenger _engine;
  final Map<String, Answer> _answers;
  static const _codec = StandardMethodCodec();

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    final answer = _answers[channel];
    return answer == null ? _engine.send(channel, message) : _reply(answer, message);
  }

  static Future<ByteData?> _reply(Answer answer, ByteData? message) async {
    try {
      return _codec.encodeSuccessEnvelope(await answer(_codec.decodeMethodCall(message)));
    } on MissingPluginException {
      return null;
    } catch (e) {
      return _codec.encodeErrorEnvelope(code: 'failed', message: '$e');
    }
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) => _engine.setMessageHandler(channel, handler);

  @override
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(String channel, ByteData? data, PlatformMessageResponseCallback? callback) =>
      // ignore: deprecated_member_use
      _engine.handlePlatformMessage(channel, data, callback);
}
