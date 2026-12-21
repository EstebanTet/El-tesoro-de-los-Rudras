import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'controls_mapping.dart';
import 'controls_service.dart';

/// SNES Y on a focused game: show its details.
class ShowDetailsIntent extends Intent {
  const ShowDetailsIntent();
}

/// SNES SELECT on the library: toggle "compatible only".
class ToggleFilterIntent extends Intent {
  const ToggleFilterIntent();
}

/// SNES B: back (closes a sheet, dialog or page).
class GoBackIntent extends Intent {
  const GoBackIntent();
}

/// SNES START: open Settings.
class OpenSettingsIntent extends Intent {
  const OpenSettingsIntent();
}

/// Gamepad navigation for the whole top-screen app, following the user's
/// mapping: D-pad moves the focus, A opens, B goes back, Y shows details,
/// SELECT filters, START opens Settings. Placed above the Navigator, so it
/// overrides Flutter's default `gameButtonA = activate`. Off on the controls
/// screen, where keys are being assigned or tested.
class ControlsShortcuts extends StatelessWidget {
  const ControlsShortcuts({super.key, required this.child});

  final Widget child;

  static Map<ShortcutActivator, Intent> shortcutsFor(ControlsMapping m) {
    const intents = <SnesButton, Intent>{
      SnesButton.up: DirectionalFocusIntent(TraversalDirection.up),
      SnesButton.down: DirectionalFocusIntent(TraversalDirection.down),
      SnesButton.left: DirectionalFocusIntent(TraversalDirection.left),
      SnesButton.right: DirectionalFocusIntent(TraversalDirection.right),
      SnesButton.a: ActivateIntent(),
      SnesButton.b: GoBackIntent(),
      SnesButton.y: ShowDetailsIntent(),
      SnesButton.select: ToggleFilterIntent(),
      SnesButton.start: OpenSettingsIntent(),
    };
    return {
      for (final e in intents.entries)
        if (m.keys[e.key] != null)
          if (LogicalKeyboardKey.findKeyByKeyId(m.keys[e.key]!) case final key?)
            SingleActivator(key): e.value,
    };
  }

  @override
  Widget build(BuildContext context) {
    final controls = Get.find<ControlsService>();
    return Actions(
      actions: {
        GoBackIntent: CallbackAction<GoBackIntent>(onInvoke: (_) {
          Get.key.currentState?.maybePop();
          return null;
        }),
        OpenSettingsIntent: CallbackAction<OpenSettingsIntent>(onInvoke: (_) {
          if (Get.currentRoute != '/settings') Get.toNamed('/settings');
          return null;
        }),
      },
      child: Obx(() => Shortcuts(
            shortcuts: shortcutsFor(controls.mapping.value),
            // On the controls screen a key only assigns or tests a button:
            // swallow it here, below every Shortcuts (ours and Flutter's
            // defaults), so A, B or START do not also act on the app.
            child: Focus(
              canRequestFocus: false,
              skipTraversal: true,
              onKeyEvent: (_, _) =>
                  controls.testing.value ? KeyEventResult.handled : KeyEventResult.ignored,
              child: child,
            ),
          )),
    );
  }
}
