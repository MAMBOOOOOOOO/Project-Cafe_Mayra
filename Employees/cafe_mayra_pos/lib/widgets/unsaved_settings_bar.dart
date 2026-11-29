import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

/// Animated floating bottom notification bar prompting the user to save pending
/// configuration changes, sliding smoothly upward from the bottom edge.
class UnsavedSettingsBar extends StatelessWidget {
  const UnsavedSettingsBar({
    super.key,
    required this.visible,
    required this.saving,
    required this.onSave,
    this.onReset,
    this.message = 'Ada perubahan pengaturan yang belum disimpan',
    this.saveLabel = 'Simpan pengaturan ini',
  });

  final bool visible;
  final bool saving;
  final VoidCallback onSave;
  final VoidCallback? onReset;
  final String message;
  final String saveLabel;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 16,
      right: 16,
      bottom: 18,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: IgnorePointer(
            ignoring: !visible,
            child: AnimatedSlide(
              offset: visible ? Offset.zero : const Offset(0, 1.35),
              duration: const Duration(milliseconds: 280),
              curve: Curves.easeOutCubic,
              child: AnimatedOpacity(
                opacity: visible ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: Material(
                  elevation: 10,
                  shadowColor: Colors.black.withValues(alpha: 0.28),
                  color: PosColors.espresso,
                  borderRadius: BorderRadius.circular(16),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(7),
                              decoration: BoxDecoration(
                                color: PosColors.caramel.withValues(alpha: 0.22),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.notifications_active_outlined,
                                color: PosColors.caramel,
                                size: 18,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(
                                message,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (onReset != null)
                              TextButton(
                                onPressed: saving ? null : onReset,
                                style: TextButton.styleFrom(
                                  foregroundColor: Colors.white70,
                                ),
                                child: const Text('Batal'),
                              ),
                            const SizedBox(width: 4),
                            FilledButton.icon(
                              onPressed: saving ? null : onSave,
                              style: FilledButton.styleFrom(
                                backgroundColor: PosColors.caramel,
                                foregroundColor: Colors.white,
                              ),
                              icon: saving
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.save_rounded, size: 18),
                              label: Text(
                                saving ? 'Menyimpan...' : saveLabel,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
