import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

/// Lightweight hover-highlighting wrapper for table and list data rows.
class HoverDataRow extends StatefulWidget {
  const HoverDataRow({
    super.key,
    required this.child,
    this.baseColor = Colors.white,
    this.hoverColor,
    this.border,
    this.borderRadius,
  });

  final Widget child;
  final Color baseColor;
  final Color? hoverColor;
  final BoxBorder? border;
  final BorderRadiusGeometry? borderRadius;

  @override
  State<HoverDataRow> createState() => _HoverDataRowState();
}

class _HoverDataRowState extends State<HoverDataRow> {
  bool _hovered = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveHoverColor = widget.hoverColor ??
        Color.alphaBlend(
          PosColors.caramel.withValues(alpha: 0.08),
          widget.baseColor,
        );

    return MouseRegion(
      onEnter: (_) => _setHovered(true),
      onExit: (_) => _setHovered(false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        decoration: BoxDecoration(
          color: _hovered ? effectiveHoverColor : widget.baseColor,
          border: widget.border,
          borderRadius: widget.borderRadius,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: widget.child,
        ),
      ),
    );
  }
}
