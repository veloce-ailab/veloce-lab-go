import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Tactile press-feedback wrapper combining spring scale-down, subtle opacity
/// response, InkWell ripple, and optional light haptic feedback.
class TapScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final double scaleDown;
  final double pressedOpacity;
  final Duration duration;
  final bool enableHaptic;
  final Color? splashColor;
  final Color? highlightColor;

  const TapScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.borderRadius,
    this.scaleDown = 0.94,
    this.pressedOpacity = 0.85,
    this.duration = const Duration(milliseconds: 100),
    this.enableHaptic = true,
    this.splashColor,
    this.highlightColor,
  });

  @override
  State<TapScale> createState() => _TapScaleState();
}

class _TapScaleState extends State<TapScale> {
  bool _pressed = false;

  bool get _enabled => widget.onTap != null || widget.onLongPress != null;

  void _setPressed(bool value) {
    if (!_enabled) return;
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.borderRadius ?? BorderRadius.circular(14);
    return AnimatedScale(
      scale: _pressed && _enabled ? widget.scaleDown : 1.0,
      duration: widget.duration,
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: _pressed && _enabled ? widget.pressedOpacity : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: Material(
          color: Colors.transparent,
          borderRadius: radius,
          child: InkWell(
            borderRadius: radius,
            splashColor: widget.splashColor ??
                Colors.white.withValues(alpha: 0.12),
            highlightColor: widget.highlightColor ??
                Colors.white.withValues(alpha: 0.06),
            onHighlightChanged: _setPressed,
            onTap: widget.onTap == null
                ? null
                : () {
                    if (widget.enableHaptic) {
                      HapticFeedback.selectionClick();
                    }
                    widget.onTap!();
                  },
            onLongPress: widget.onLongPress == null
                ? null
                : () {
                    if (widget.enableHaptic) {
                      HapticFeedback.mediumImpact();
                    }
                    widget.onLongPress!();
                  },
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

/// Lightweight pointer-listener wrapper that adds spring press-scale animation
/// around existing Material buttons (FilledButton, OutlinedButton, IconButton,
/// PopupMenuButton) without interfering with their internal handlers.
class PressScaleWrapper extends StatefulWidget {
  final Widget child;
  final double scaleDown;
  final Duration duration;
  final bool enabled;

  const PressScaleWrapper({
    super.key,
    required this.child,
    this.scaleDown = 0.94,
    this.duration = const Duration(milliseconds: 95),
    this.enabled = true,
  });

  @override
  State<PressScaleWrapper> createState() => _PressScaleWrapperState();
}

class _PressScaleWrapperState extends State<PressScaleWrapper> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (!widget.enabled) {
      if (_pressed) setState(() => _pressed = false);
      return;
    }
    if (_pressed != value && mounted) {
      setState(() => _pressed = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && widget.enabled ? widget.scaleDown : 1.0,
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
