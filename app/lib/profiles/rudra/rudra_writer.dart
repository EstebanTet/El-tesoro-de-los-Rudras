import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../bottom/bottom_window_focus.dart';
import '../../ui/app_theme.dart';

/// Writes a mantra with the device's keyboard: the game itself makes it, out of sight (write_mantra.h).
class RudraWriter extends StatefulWidget {
  const RudraWriter({super.key, required this.channel, required this.latin, this.focus = const BottomWindowFocus()});

  final MethodChannel channel;
  final BottomWindowFocus focus;

  /// Letters from A to Z; the Japanese game has kana.
  final bool latin;

  @override
  State<RudraWriter> createState() => _RudraWriterState();
}

class _RudraWriterState extends State<RudraWriter> {
  final _text = TextEditingController();
  late final _node = FocusNode()..addListener(_window);
  bool _busy = false;
  (String, bool)? _answer;

  /// The panel's window only takes the keyboard while there is something to write.
  void _window() => widget.focus.set(focusable: _node.hasFocus);

  @override
  void dispose() {
    if (_node.hasFocus) widget.focus.set(focusable: false);
    _node.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    final word = _text.text.trim();
    if (word.isEmpty || _busy) return;
    _node.unfocus();
    setState(() {
      _busy = true;
      _answer = null;
    });
    var answer = 0;
    try {
      answer = await widget.channel.invokeMethod<int>('writeMantra', {'word': word}) ?? 0;
    } on PlatformException {
      // As if it could not be done now.
    } on MissingPluginException {
      // The same.
    }
    if (!mounted) return;
    if (answer == 1) _text.clear();
    setState(() {
      _busy = false;
      _answer = (
        switch (answer) {
          1 => 'rudra_write_done',
          2 => 'rudra_write_already',
          3 => 'rudra_write_full',
          4 => 'rudra_write_bad',
          _ => 'rudra_write_not_now',
        }
            .trParams({'n': word}),
        answer == 1
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(
          child: TextField(
            controller: _text,
            focusNode: _node,
            enabled: !_busy,
            autocorrect: false,
            enableSuggestions: !widget.latin,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            style: t.titleMedium,
            inputFormatters: [
              if (widget.latin) ...[
                FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
                TextInputFormatter.withFunction((_, now) => now.copyWith(text: now.text.toUpperCase())),
              ],
              LengthLimitingTextInputFormatter(widget.latin ? 12 : 6),
            ],
            decoration: InputDecoration(isDense: true, hintText: 'rudra_write_hint'.tr, hintStyle: t.bodyLarge?.copyWith(color: Snes.muted)),
            onSubmitted: (_) => _write(),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton(
          onPressed: _busy ? null : _write,
          child: _busy
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Snes.yellow))
              : Text('rudra_write'.tr),
        ),
      ]),
      if (_answer case (final said, final good))
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(said, style: t.bodyMedium?.copyWith(color: good ? Snes.yellow : Snes.muted)),
        ),
    ]);
  }
}
