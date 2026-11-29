import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

/// Global [MaterialScrollBehavior] providing mouse/trackpad drag support
/// and clean desktop scroll physics without duplicate scrollbar issues.
class SmoothScrollBehavior extends MaterialScrollBehavior {
  const SmoothScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.unknown,
      };

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }
}

/// A [ScrollController] whose [ScrollPosition] eases discrete mouse-wheel
/// ticks instead of jumping abruptly, while passing fine trackpad deltas
/// through natively.
class SmoothScrollController extends ScrollController {
  SmoothScrollController({
    super.initialScrollOffset,
    super.keepScrollOffset,
    super.debugLabel,
  });

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return _SmoothScrollPosition(
      physics: physics,
      context: context,
      initialPixels: initialScrollOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

class _SmoothScrollPosition extends ScrollPositionWithSingleContext {
  _SmoothScrollPosition({
    required super.physics,
    required super.context,
    super.initialPixels,
    super.keepScrollOffset,
    super.oldPosition,
    super.debugLabel,
  });

  double? _targetPixels;
  int _lastWheelMs = 0;

  @override
  void applyUserOffset(double delta) {
    _targetPixels = null;
    super.applyUserOffset(delta);
  }

  @override
  void pointerScroll(double delta) {
    if (delta == 0.0) {
      super.pointerScroll(delta);
      return;
    }
    if (!hasPixels || !hasContentDimensions) return;

    // Pass fine high-frequency trackpad sub-pixel events natively.
    if (delta.abs() < 20) {
      _targetPixels = null;
      super.pointerScroll(delta);
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final base = (_targetPixels != null && (nowMs - _lastWheelMs) < 140)
        ? _targetPixels!
        : pixels;
    _lastWheelMs = nowMs;

    final next = (base + delta).clamp(minScrollExtent, maxScrollExtent);
    if ((next - pixels).abs() < 0.5 && _targetPixels == null) return;
    _targetPixels = next;

    animateTo(
      next,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
    ).whenComplete(() {
      if (hasPixels && (pixels - next).abs() < 0.5) {
        _targetPixels = null;
      }
    });
  }
}
