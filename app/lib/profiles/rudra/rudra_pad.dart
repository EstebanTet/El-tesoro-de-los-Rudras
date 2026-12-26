import 'package:flutter/widgets.dart';

/// How a gamepad moves the panel, where it has one (the Linux app). Each part of the panel
/// that can do something puts it here while it is on sight.
class RudraPad {
  /// To the tab on the left (-1) or on the right (1).
  void Function(int by)? turn;

  /// Out of the inner page on sight; false when there was none.
  bool Function()? back;

  /// The map has taken the directions: they move its pointer.
  void Function(Offset by)? steer;

  /// Larger (1) or smaller (-1).
  void Function(int by)? zoom;
}
