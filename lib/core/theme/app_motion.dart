import 'package:flutter/widgets.dart';

/// Overload motion tokens (shared with Drivio).
///
/// Principles (see docs/DESIGN.md Â§5):
/// - **Ease-out for anything entering or responding.** The motion starts
///   fast â€” so the UI feels like it reacted instantly â€” then settles.
/// - **Springs for anything the finger touches.** Press, release and
///   selection use critically-damped springs, so an interrupted animation
///   reverses from its current velocity instead of snapping.
/// - **Short.** Responses 120â€“200ms, transitions 250â€“350ms. Nothing that a
///   user triggers many times a minute is allowed to make them wait.
/// - **Once.** Entrance choreography runs on first appearance only;
///   returning to a screen never replays it.
/// - **Optional.** Everything honours the OS "remove animations" setting
///   via [AppMotion.reduced].
abstract final class AppMotion {
  // -- Curves ---------------------------------------------------------------

  /// Material 3 "emphasized decelerate": a strong ease-out. The default
  /// for elements arriving on screen.
  static const Curve enter = Cubic(0.05, 0.7, 0.1, 1.0);

  /// Material 3 "emphasized accelerate", for elements leaving. Exits are
  /// quicker than entrances so the next thing isn't kept waiting.
  static const Curve exit = Cubic(0.3, 0.0, 0.8, 0.15);

  /// Material 3 "standard": on-screen movement between two resting states
  /// (a selection indicator sliding, a bar growing).
  static const Curve standard = Cubic(0.2, 0.0, 0.0, 1.0);

  // -- Durations ------------------------------------------------------------

  /// Press feedback, toggles.
  static const Duration press = Duration(milliseconds: 120);

  /// Small state changes: badges, colours, a number rolling over.
  static const Duration quick = Duration(milliseconds: 200);

  /// Indicators and segmented thumbs moving between positions.
  static const Duration move = Duration(milliseconds: 320);

  /// Content entering a screen.
  static const Duration enterDuration = Duration(milliseconds: 420);

  /// Delay between consecutive items in an entrance sequence. Small enough
  /// that a full dashboard is settled in well under half a second.
  static const Duration stagger = Duration(milliseconds: 45);

  /// Charts drawing in.
  static const Duration chart = Duration(milliseconds: 650);

  // -- Springs --------------------------------------------------------------

  /// Press-down: fast and fully damped â€” no wobble on a button.
  static final SpringDescription pressSpring =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 160),
      );

  /// Release / selection: a whisper of overshoot so it feels physical
  /// without ever looking playful.
  static final SpringDescription settleSpring =
      SpringDescription.withDurationAndBounce(
        duration: const Duration(milliseconds: 380),
        bounce: 0.12,
      );

  // -- Distances ------------------------------------------------------------

  /// How far content travels when it enters. Kept small: motion should
  /// hint at direction, not draw attention to itself.
  static const double enterOffset = 14;

  /// Scale applied while a surface is pressed.
  static const double pressedScale = 0.97;

  /// True when the user has asked the OS to reduce motion.
  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}
