import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../ui/app_theme.dart';

/// Songs of the game by their number in its sound driver. $1D and $2E are
/// left out (nothing in the game asks for the first; the second is silence),
/// and so are those from $41 on, which are sound effects.
final List<int> rudraSongs = [
  for (var id = 0x01; id <= 0x40; id++) if (id != 0x1D && id != 0x2E) id,
];

/// What the emulator is playing.
class RudraStage {
  const RudraStage({this.song = -1, this.progress = -1, this.atTitle = false});

  factory RudraStage.fromList(List<Object?>? v) => v == null || v.length < 3
      ? const RudraStage()
      : RudraStage(song: v[0] as int, progress: v[1] as int, atTitle: v[2] == 1);

  final int song;
  final int progress;
  final bool atTitle;
}

/// Soundtrack player: the running game plays its own songs (nativePlaySong).
class RudraMusic extends StatefulWidget {
  const RudraMusic({super.key, this.channel = const MethodChannel('com.sebappz.dsnes/emu')});

  final MethodChannel channel;

  @override
  State<RudraMusic> createState() => _RudraMusicState();
}

class _RudraMusicState extends State<RudraMusic> {
  Timer? _timer;
  RudraStage _stage = const RudraStage();
  bool _noGame = false;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final stage = RudraStage.fromList(await widget.channel.invokeListMethod<Object?>('stage'));
      if (mounted) setState(() => _stage = stage);
    } on MissingPluginException {
      _timer?.cancel();  // not in the built-in emulator's app (tests)
    } on PlatformException {
      // Asked again in half a second.
    }
  }

  Future<void> _play(int song) async {
    try {
      final ok = await widget.channel.invokeMethod<bool>('playSong', {'song': song}) ?? false;
      if (mounted) setState(() => _noGame = !ok);
    } on PlatformException {
      if (mounted) setState(() => _noGame = true);
    } on MissingPluginException {
      if (mounted) setState(() => _noGame = true);
    }
    await _refresh();
  }

  void _step(int delta) {
    final at = rudraSongs.indexOf(_stage.song);
    _play(rudraSongs[at < 0 ? 0 : (at + delta) % rudraSongs.length]);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final playing = rudraSongs.indexOf(_stage.song);
    final String now;
    if (_noGame) {
      now = 'rudra_music_none'.tr;
    } else if (_stage.progress >= 0) {
      now = 'rudra_music_preparing'.trParams({'n': '${_stage.progress}'});
    } else if (playing >= 0) {
      now = 'rudra_song'.trParams({'n': '${playing + 1}'});
    } else {
      now = 'rudra_music_hint'.tr;
    }
    return Column(children: [
      Container(
        padding: const EdgeInsets.fromLTRB(14, 8, 6, 8),
        decoration: Snes.panel(color: Snes.surface),
        child: Row(children: [
          Expanded(child: Text(now, style: playing >= 0 ? t.titleMedium : t.bodyMedium)),
          IconButton(onPressed: () => _step(-1), icon: const Icon(Icons.skip_previous_rounded)),
          IconButton(
            onPressed: playing >= 0 ? () => _play(-1) : null,
            tooltip: 'rudra_music_stop'.tr,
            icon: const Icon(Icons.stop_rounded),
          ),
          IconButton(onPressed: () => _step(1), icon: const Icon(Icons.skip_next_rounded)),
        ]),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: GridView.builder(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 170, mainAxisExtent: 46, crossAxisSpacing: 8, mainAxisSpacing: 8),
          itemCount: rudraSongs.length,
          itemBuilder: (context, i) {
            final on = i == playing;
            return Material(
              color: on ? Snes.gold : Snes.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Snes.radius),
                side: BorderSide(color: Snes.edge),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(Snes.radius),
                onTap: () => _play(rudraSongs[i]),
                child: Center(
                  child: Text('rudra_song'.trParams({'n': '${i + 1}'}),
                      style: t.titleSmall?.copyWith(color: on ? Colors.black : null)),
                ),
              ),
            );
          },
        ),
      ),
    ]);
  }
}
