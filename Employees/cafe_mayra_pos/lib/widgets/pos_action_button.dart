import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

/// Unified quiet icon action button used across Employees POS dialogs, forms,
/// inline rows, and input clear buttons so close/remove/edit icons share one
/// consistent geometry, border, and hover treatment.
class PosIconActionButton extends StatelessWidget {
  const PosIconActionButton._({
    required this.icon,
    required this.onPressed,
    required this.size,
    required this.iconSize,
    required this.radius,
    required this.backgroundColor,
    required this.hoverColor,
    required this.borderColor,
    required this.iconColor,
    this.tooltip,
  });

  factory PosIconActionButton.close({
    required VoidCallback? onPressed,
    String tooltip = 'Tutup',
    double size = 34,
  }) {
    return PosIconActionButton._(
      icon: Icons.close_rounded,
      onPressed: onPressed,
      size: size,
      iconSize: 18,
      radius: 10,
      backgroundColor: PosColors.softCream,
      hoverColor: PosColors.border.withValues(alpha: 0.7),
      borderColor: PosColors.border,
      iconColor: PosColors.espresso,
      tooltip: tooltip,
    );
  }

  factory PosIconActionButton.remove({
    required VoidCallback? onPressed,
    String tooltip = 'Hapus',
    IconData icon = Icons.delete_outline_rounded,
    double size = 32,
  }) {
    return PosIconActionButton._(
      icon: icon,
      onPressed: onPressed,
      size: size,
      iconSize: 16,
      radius: 9,
      backgroundColor: PosColors.danger.withValues(alpha: 0.06),
      hoverColor: PosColors.danger.withValues(alpha: 0.14),
      borderColor: PosColors.danger.withValues(alpha: 0.18),
      iconColor: PosColors.danger,
      tooltip: tooltip,
    );
  }

  factory PosIconActionButton.clear({
    required VoidCallback? onPressed,
    String tooltip = 'Hapus pilihan',
    double size = 22,
  }) {
    return PosIconActionButton._(
      icon: Icons.close_rounded,
      onPressed: onPressed,
      size: size,
      iconSize: 13,
      radius: 999,
      backgroundColor: PosColors.softCream,
      hoverColor: PosColors.border,
      borderColor: PosColors.border,
      iconColor: PosColors.mutedText,
      tooltip: tooltip,
    );
  }

  factory PosIconActionButton.neutral({
    required IconData icon,
    required VoidCallback? onPressed,
    String? tooltip,
    double size = 32,
    double iconSize = 16,
    Color iconColor = PosColors.espresso,
  }) {
    return PosIconActionButton._(
      icon: icon,
      onPressed: onPressed,
      size: size,
      iconSize: iconSize,
      radius: 9,
      backgroundColor: PosColors.softCream,
      hoverColor: PosColors.border.withValues(alpha: 0.7),
      borderColor: PosColors.border,
      iconColor: iconColor,
      tooltip: tooltip,
    );
  }

  final IconData icon;
  final VoidCallback? onPressed;
  final double size;
  final double iconSize;
  final double radius;
  final Color backgroundColor;
  final Color hoverColor;
  final Color borderColor;
  final Color iconColor;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    final button = Material(
      color: enabled
          ? backgroundColor
          : PosColors.softCream.withValues(alpha: 0.6),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: enabled
              ? borderColor
              : PosColors.border.withValues(alpha: 0.6),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onPressed,
        hoverColor: hoverColor,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(
            child: Icon(
              icon,
              size: iconSize,
              color: enabled
                  ? iconColor
                  : PosColors.mutedText.withValues(alpha: 0.5),
            ),
          ),
        ),
      ),
    );
    if (tooltip == null || tooltip!.isEmpty) return button;
    return Tooltip(message: tooltip!, child: button);
  }
}
