import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../bottom/bottom_window_focus.dart';
import '../../ui/app_theme.dart';

/// What comes of writing a mantra: the game itself makes it, out of sight (write_mantra.h, in this order).
enum RudraWritten {
  notNow('rudra_write_not_now'),
  done('rudra_write_done'),
  already('rudra_write_already'),
  full('rudra_write_full'),
  bad('rudra_write_bad');

  const RudraWritten(this.key);
  final String key;

  static Future<RudraWritten> write(MethodChannel channel, String word) async {
    try {
      return values.elementAtOrNull(await channel.invokeMethod<int>('writeMantra', {'word': word}) ?? 0) ?? notNow;
    } on PlatformException {
      return notNow;
    } on MissingPluginException {
      return notNow;
    }
  }
}

/// A box for letters of the game, with the device's keyboard.
class RudraLetters extends StatefulWidget {
  const RudraLetters({
    super.key,
    required this.text,
    required this.latin,
    this.hint = 'rudra_write_hint',
    this.enabled = true,
    this.autofocus = false,
    this.onChanged,
    this.onDone,
    this.style,
    this.focus = const BottomWindowFocus(),
  });

  final TextEditingController text;
  final BottomWindowFocus focus;

  /// Letters from A to Z; the Japanese game has kana.
  final bool latin;
  final String hint;
  final bool enabled, autofocus;
  final ValueChanged<String>? onChanged;
  final VoidCallback? onDone;
  final TextStyle? style;

  @override
  State<RudraLetters> createState() => _RudraLettersState();
}

class _RudraLettersState extends State<RudraLetters> {
  late final _node = FocusNode()..addListener(_window);

  /// The panel's window only takes the keyboard while there is something to write.
  void _window() => widget.focus.set(focusable: _node.hasFocus);

  @override
  void initState() {
    super.initState();
    if (widget.autofocus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _node.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    if (_node.hasFocus) widget.focus.set(focusable: false);
    _node.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return TextField(
      controller: widget.text,
      focusNode: _node,
      enabled: widget.enabled,
      autocorrect: false,
      enableSuggestions: !widget.latin,
      textCapitalization: TextCapitalization.characters,
      textInputAction: TextInputAction.done,
      style: widget.style ?? t.titleMedium,
      inputFormatters: [
        if (widget.latin) ...[
          FilteringTextInputFormatter.allow(RegExp('[a-zA-Z]')),
          TextInputFormatter.withFunction((_, now) => now.copyWith(text: now.text.toUpperCase())),
        ],
        LengthLimitingTextInputFormatter(widget.latin ? 12 : 6),
      ],
      decoration: InputDecoration(isDense: true, hintText: widget.hint.tr, hintStyle: t.bodyLarge?.copyWith(color: Snes.muted)),
      onChanged: widget.onChanged,
      onSubmitted: (_) => widget.onDone?.call(),
    );
  }
}

/// Writes a mantra as it is. With kana it is not made of pieces (see RudraMaker).
class RudraWriter extends StatefulWidget {
  const RudraWriter({super.key, required this.channel});

  final MethodChannel channel;

  @override
  State<RudraWriter> createState() => _RudraWriterState();
}

class _RudraWriterState extends State<RudraWriter> {
  final _text = TextEditingController();
  bool _busy = false;
  (RudraWritten, String)? _answer;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _write() async {
    final word = _text.text.trim();
    if (word.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _answer = null;
    });
    final answer = await RudraWritten.write(widget.channel, word);
    if (!mounted) return;
    if (answer == RudraWritten.done) _text.clear();
    setState(() {
      _busy = false;
      _answer = (answer, word);
    });
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: RudraLetters(text: _text, latin: false, enabled: !_busy, onDone: _write)),
          const SizedBox(width: 10),
          RudraWriteButton(busy: _busy, onPressed: _write),
        ]),
        if (_answer case (final answer, final word)) RudraAnswer(answer, word),
      ]);
}

class RudraWriteButton extends StatelessWidget {
  const RudraWriteButton({super.key, required this.busy, this.onPressed, this.label = 'rudra_write'});
  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
        // Still there while the game writes, or a gamepad would lose it.
        onPressed: busy ? () {} : onPressed,
        child: busy
            ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.5, color: Snes.yellow))
            : Text(label.tr),
      );
}

class RudraAnswer extends StatelessWidget {
  const RudraAnswer(this.answer, this.word, {super.key});
  final RudraWritten answer;
  final String word;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(answer.key.trParams({'n': word}),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: answer == RudraWritten.done ? Snes.yellow : Snes.muted)),
      );
}
