import 'package:flutter/widgets.dart';

import '../probe/probe_controller.dart';

/// Turns a dialog or page by the display orientation, so what the settings
/// sheet opens reads upright with the phone sideways, like the sheet. The
/// screen's size and insets are turned along, so dialogs size themselves for
/// the turned screen and pages keep clear of the system bars.
class DisplayTurned extends StatelessWidget {
  const DisplayTurned({
    super.key,
    required this.controller,
    required this.child,
  });

  final ProbeController controller;
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: controller.stateTick,
    builder: (BuildContext context, _, Widget? child) {
      final int turns = controller.screenTurns;
      final MediaQueryData media = MediaQuery.of(context);
      return RotatedBox(
        quarterTurns: turns,
        child: MediaQuery(
          data: media.copyWith(
            size: turns.isOdd ? media.size.flipped : media.size,
            padding: _turn(media.padding, turns),
            viewPadding: _turn(media.viewPadding, turns),
            viewInsets: _turn(media.viewInsets, turns),
          ),
          child: child!,
        ),
      );
    },
    child: child,
  );

  /// Insets as seen from a child turned [turns] quarters clockwise: after
  /// one turn its top lies on the screen's right, its left on the top.
  static EdgeInsets _turn(EdgeInsets e, int turns) {
    for (int i = 0; i < turns % 4; i++) {
      e = EdgeInsets.fromLTRB(e.top, e.right, e.bottom, e.left);
    }
    return e;
  }
}
