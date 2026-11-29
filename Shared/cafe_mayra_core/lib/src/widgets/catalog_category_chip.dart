import 'package:flutter/material.dart';

/// Styled category filter pill with circular icon badge and zero checkmark overlap.
class CatalogCategoryChip extends StatelessWidget {
  const CatalogCategoryChip({
    super.key,
    required this.label,
    required this.selected,
    required this.accentColor,
    required this.onTap,
    this.icon,
    this.badgeCount,
  });

  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;
  final IconData? icon;
  final int? badgeCount;

  static const _espresso = Color(0xFF2E211D);
  static const _border = Color(0xFFE4DDD5);

  @override
  Widget build(BuildContext context) {
    final useSolidSelected = icon == null && selected;
    final bgColor = useSolidSelected
        ? _espresso
        : selected
            ? accentColor.withValues(alpha: 0.16)
            : Colors.white;
    final borderColor = useSolidSelected
        ? _espresso
        : selected
            ? accentColor
            : _border;

    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: borderColor, width: selected ? 1.4 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            icon != null ? 6 : 14,
            5,
            14,
            5,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected
                        ? accentColor
                        : accentColor.withValues(alpha: 0.14),
                  ),
                  child: Icon(
                    icon,
                    size: 14,
                    color: selected ? Colors.white : accentColor,
                  ),
                ),
                const SizedBox(width: 7),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                  color: useSolidSelected ? Colors.white : _espresso,
                ),
              ),
              if (badgeCount != null && badgeCount! > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1.5,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Compact pill displaying a menu item's category with its custom icon & color.
class CatalogCategoryBadge extends StatelessWidget {
  const CatalogCategoryBadge({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    this.backgroundColor,
    this.fontSize = 11,
  });

  final String label;
  final IconData icon;
  final Color color;
  final Color? backgroundColor;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor ?? color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: fontSize + 2, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: fontSize,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
