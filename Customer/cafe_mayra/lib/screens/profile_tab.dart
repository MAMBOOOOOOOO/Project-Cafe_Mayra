import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({
    super.key,
    required this.user,
    required this.settings,
    required this.authService,
  });

  final AppUser user;
  final CafeSettings settings;
  final AuthService authService;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
        const Text(
          'Profil Pelanggan',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: CustomerColors.espresso,
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                UserProfileAvatar(
                  name: user.nama,
                  photoUrl: user.effectivePhotoUrl,
                  radius: 28,
                  backgroundColor: CustomerColors.espresso,
                  foregroundColor: Colors.white,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.nama,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.isGuest ? 'Mode Tamu (Guest)' : user.email,
                        style: const TextStyle(
                          fontSize: 13,
                          color: CustomerColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Informasi Kafe',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Text(settings.namaKafe,
                    style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(settings.alamat,
                    style: const TextStyle(color: CustomerColors.mutedText)),
                Text('Telp: ${settings.telepon}',
                    style: const TextStyle(color: CustomerColors.mutedText)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => authService.signOut(),
          style: OutlinedButton.styleFrom(
            foregroundColor: CustomerColors.danger,
            side: const BorderSide(color: CustomerColors.danger),
            minimumSize: const Size(0, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Keluar'),
        ),
      ],
        ),
      ),
    );
  }
}
