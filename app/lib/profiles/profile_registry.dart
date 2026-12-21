import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/memory/memory_source.dart';
import 'aladdin/aladdin_panel.dart';
import 'btdd/btdd_panel.dart';
import 'castlevania4/cv4_panel.dart';
import 'dkc1/dkc1_panel.dart';
import 'dkc2/dkc2_panel.dart';
import 'dkc3/dkc3_panel.dart';
import 'game_profile.dart';
import 'issd/issd_panel.dart';
import 'mmpr_movie/mmpr_panel.dart';
import 'rudra/rudra_panel.dart';
import 'smk/smk_panel.dart';
import 'smrpg/smrpg_panel.dart';
import 'super_metroid/sm_panel.dart';

/// Builds the bottom-screen widget of a profile from its decoded values.
typedef ProfileWidgetBuilder = Widget Function(
    GameProfile profile, Map<String, int?> values);

/// Every profile the app knows: JSON data + Dart widget, joined by id.
class ProfileRegistry {
  ProfileRegistry._(this.profiles);

  /// Order matters: the first profile whose detection matches wins.
  static const _assets = <String>[
    'assets/profiles/dkc2.json',
    'assets/profiles/dkc3.json',
    'assets/profiles/dkc1.json',
    'assets/profiles/issd.json',
    'assets/profiles/super_metroid.json',
    'assets/profiles/smk.json',
    'assets/profiles/smrpg.json',
    'assets/profiles/castlevania4.json',
    'assets/profiles/btdd.json',
    'assets/profiles/aladdin.json',
    'assets/profiles/mmpr_movie.json',
    'assets/profiles/rudra.json',
  ];

  static final Map<String, ProfileWidgetBuilder> _widgets = {
    'dkc1': (p, v) => Dkc1Panel(profile: p, values: v),
    'dkc2': (p, v) => Dkc2Panel(profile: p, values: v),
    'dkc3': (p, v) => Dkc3Panel(profile: p, values: v),
    'issd': (p, v) => IssdPanel(profile: p, values: v),
    'super_metroid': (p, v) => SmPanel(profile: p, values: v),
    'smk': (p, v) => SmkPanel(profile: p, values: v),
    'smrpg': (p, v) => SmrpgPanel(profile: p, values: v),
    'castlevania4': (p, v) => Cv4Panel(profile: p, values: v),
    'btdd': (p, v) => BtddPanel(profile: p, values: v),
    'aladdin': (p, v) => AladdinPanel(profile: p, values: v),
    'mmpr_movie': (p, v) => MmprPanel(profile: p, values: v),
    'rudra': (p, v) => RudraPanel(profile: p, values: v),
  };

  final List<GameProfile> profiles;

  static Future<ProfileRegistry> load([AssetBundle? bundle]) async {
    final b = bundle ?? rootBundle;
    final list = <GameProfile>[];
    for (final path in _assets) {
      final json = jsonDecode(await b.loadString(path)) as Map<String, dynamic>;
      list.add(GameProfile.fromJson(json));
    }
    return ProfileRegistry._(list);
  }

  GameProfile? match(CoreStatus status) {
    for (final p in profiles) {
      if (p.detection.matches(status)) return p;
    }
    return null;
  }

  static Widget? buildWidget(GameProfile p, Map<String, int?> values) =>
      _widgets[p.id]?.call(p, values);
}
