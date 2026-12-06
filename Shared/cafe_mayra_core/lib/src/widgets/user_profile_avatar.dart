import 'package:flutter/material.dart';
import '../models/app_user.dart';

/// Circular account avatar showing a user's stored custom photo with automatic
/// fallback to user initials.
class UserProfileAvatar extends StatelessWidget {
  const UserProfileAvatar({
    super.key,
    required this.name,
    this.photoUrl = '',
    this.radius = 20,
    this.backgroundColor = const Color(0xFFF3ECE1),
    this.foregroundColor = const Color(0xFF423126),
    this.fallbackText,
    this.borderColor,
  });

  final String name;
  final String photoUrl;
  final double radius;
  final Color backgroundColor;
  final Color foregroundColor;
  final String? fallbackText;
  final Color? borderColor;

  String _resolveInitials() {
    if (fallbackText != null && fallbackText!.trim().isNotEmpty) {
      return fallbackText!.trim();
    }
    final parts =
        name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'U';
    if (parts.length == 1) {
      return parts.first.substring(0, 1).toUpperCase();
    }
    return '${parts.first[0]}${parts[1][0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    final rawUrl = photoUrl.trim();
    final effectiveUrl =
        AppUser.isLegacyRandomUserUrl(rawUrl) ? '' : rawUrl;
    final initials = _resolveInitials();

    final fallback = CircleAvatar(
      radius: radius,
      backgroundColor: backgroundColor,
      child: Text(
        initials,
        style: TextStyle(
          color: foregroundColor,
          fontSize: (radius * 0.65).clamp(10.0, 22.0),
          fontWeight: FontWeight.w800,
        ),
      ),
    );

    Widget avatar = effectiveUrl.isEmpty
        ? fallback
        : SizedBox(
            width: size,
            height: size,
            child: ClipOval(
              child: Image.network(
                effectiveUrl,
                width: size,
                height: size,
                fit: BoxFit.cover,
                cacheWidth: (size * 2).round().clamp(64, 240),
                filterQuality: FilterQuality.low,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              ),
            ),
          );

    if (borderColor != null) {
      avatar = Container(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: borderColor!, width: 1.4),
        ),
        child: avatar,
      );
    }

    return avatar;
  }
}
