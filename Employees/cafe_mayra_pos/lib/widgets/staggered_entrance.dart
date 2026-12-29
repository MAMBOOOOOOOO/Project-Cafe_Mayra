import 'package:flutter/material.dart';

/// Controls whether descendant [StaggeredFadeSlideIn] widgets should run their
/// entrance animation. Once a menu has been loaded (or after the initial mount
/// window expires), [isActive] returns `false` so revisited menus, scrolled
/// items, and filter updates never re-animate.
class StaggeredEntranceScope extends InheritedWidget {
  const StaggeredEntranceScope({
    super.key,
    required this.enabled,
    required this.startedAt,
    required super.child,
  });

  final bool enabled;
  final DateTime startedAt;

  bool get isActive =>
      enabled && DateTime.now().difference(startedAt).inMilliseconds < 500;

  static StaggeredEntranceScope? maybeOf(BuildContext context) {
    return context
        .getElementForInheritedWidgetOfExactType<StaggeredEntranceScope>()
        ?.widget as StaggeredEntranceScope?;
  }

  @override
  bool updateShouldNotify(covariant StaggeredEntranceScope oldWidget) =>
      enabled != oldWidget.enabled || startedAt != oldWidget.startedAt;
}

/// Lightweight GPU-composited fade-in + slide-down entrance animation that
/// cascades top-to-bottom by [order] without creating any `Timer`s.
///
/// Automatically respects [StaggeredEntranceScope] so menus that have already
/// been loaded (and items built later during scrolling) render immediately
/// without re-animating.
class StaggeredFadeSlideIn extends StatefulWidget {
  const StaggeredFadeSlideIn({
    super.key,
    required this.child,
    this.order = 0,
    this.stepDelay = const Duration(milliseconds: 55),
    this.duration = const Duration(milliseconds: 300),
    this.slideOffsetY = -22.0,
    this.maxOrder = 24,
    this.enabled = true,
  });

  final Widget child;
  final int order;
  final Duration stepDelay;
  final Duration duration;
  final double slideOffsetY;
  final int maxOrder;
  final bool enabled;

  @override
  State<StaggeredFadeSlideIn> createState() => _StaggeredFadeSlideInState();
}

class _StaggeredFadeSlideInState extends State<StaggeredFadeSlideIn>
    with SingleTickerProviderStateMixin {
  bool _initialized = false;
  AnimationController? _controller;
  Animation<double>? _curved;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final scope = StaggeredEntranceScope.maybeOf(context);
    final shouldAnimate = widget.enabled && (scope == null || scope.isActive);
    if (!shouldAnimate) return;

    final clampedOrder = widget.order.clamp(0, widget.maxOrder);
    final delayMs = clampedOrder * widget.stepDelay.inMilliseconds;
    final durationMs = widget.duration.inMilliseconds.clamp(1, 2000);
    final totalMs = delayMs + durationMs;
    final begin = (delayMs / totalMs).clamp(0.0, 0.90);

    _controller = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: totalMs),
    );
    _curved = CurvedAnimation(
      parent: _controller!,
      curve: Interval(begin, 1.0, curve: Curves.easeOutCubic),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _controller?.forward(from: 0);
      }
    });
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anim = _curved;
    if (anim == null) {
      return widget.child;
    }
    return AnimatedBuilder(
      animation: anim,
      child: widget.child,
      builder: (context, child) {
        final t = anim.value;
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, widget.slideOffsetY * (1.0 - t)),
            child: child,
          ),
        );
      },
    );
  }
}
