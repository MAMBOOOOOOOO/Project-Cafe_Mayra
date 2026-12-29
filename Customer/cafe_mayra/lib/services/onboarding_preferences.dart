import 'package:shared_preferences/shared_preferences.dart';

/// Mengelola status tampilan Onboarding aplikasi Customer dengan aturan:
/// - **Web (`isWeb == true`)**: Onboarding ditampilkan hanya jika pengguna
///   **belum pernah login** di browser tersebut (`!isCurrentlyLoggedIn && !webHasEverLoggedIn`).
///   Begitu pengguna pernah login sekali saja di Web, onboarding tidak akan
///   ditampilkan lagi meskipun nantinya keluar akun (logout).
/// - **Aplikasi Terpasang (`isWeb == false`, Android/iOS/Desktop)**: Onboarding
///   ditampilkan **setiap install baru** (`!nativeInstallOnboardingDone`), dan
///   disimpan lokal setelah selesai/dilewati. Pada `AndroidManifest.xml`,
///   `android:allowBackup="false"` memastikan uninstall + install ulang mereset
///   status ini secara bersih.
class OnboardingPreferences {
  OnboardingPreferences(this._prefs);

  final SharedPreferences _prefs;

  static const String webEverLoggedInKey = 'cafe_mayra_web_has_ever_logged_in';
  static const String nativeOnboardingDoneKey =
      'cafe_mayra_native_install_onboarding_done';

  static Future<OnboardingPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    return OnboardingPreferences(prefs);
  }

  bool get webHasEverLoggedIn => _prefs.getBool(webEverLoggedInKey) ?? false;

  bool get nativeInstallOnboardingDone =>
      _prefs.getBool(nativeOnboardingDoneKey) ?? false;

  /// Menentukan apakah layar Onboarding harus ditampilkan saat ini.
  bool shouldShowOnboarding({
    required bool isWeb,
    required bool isCurrentlyLoggedIn,
    bool sessionDismissed = false,
  }) {
    if (sessionDismissed) return false;
    if (isWeb) {
      if (isCurrentlyLoggedIn || webHasEverLoggedIn) return false;
      return true;
    }
    return !nativeInstallOnboardingDone;
  }

  /// Mencatat bahwa pengguna sudah pernah login pada perangkat/browser ini.
  Future<void> recordUserLoggedIn() async {
    if (!webHasEverLoggedIn) {
      await _prefs.setBool(webEverLoggedInKey, true);
    }
  }

  /// Mencatat bahwa pengguna menyelesaikan atau melewati onboarding.
  /// Pada aplikasi native (`isWeb == false`), status ini disimpan permanen
  /// untuk instalasi saat ini.
  Future<void> markOnboardingCompleted({required bool isWeb}) async {
    if (!isWeb && !nativeInstallOnboardingDone) {
      await _prefs.setBool(nativeOnboardingDoneKey, true);
    }
  }
}
