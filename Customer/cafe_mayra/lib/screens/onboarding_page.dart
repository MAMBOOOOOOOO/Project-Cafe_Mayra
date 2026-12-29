import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/customer_theme.dart';

class _OnboardingStepSpec {
  const _OnboardingStepSpec({
    required this.eyebrow,
    required this.title,
    required this.description,
    required this.mascotAsset,
    required this.accentColor,
  });

  final String eyebrow;
  final String title;
  final String description;
  final String mascotAsset;
  final Color accentColor;
}

/// Layar Onboarding interaktif Cafe Mayra dengan transisi **Fade-Out & Fade-In**
/// (tanpa geser slide kaku), 4 pose ilustrasi maskot **Mayra Fox** yang berbeda,
/// serta elemen animasi berlapis (doodle garis putus-putus, bintang sangrai,
/// kartu fitur melayang, garis pindai QRIS, dan tracker progres Barista).
class CustomerOnboardingPage extends StatefulWidget {
  const CustomerOnboardingPage({
    super.key,
    required this.onCompleted,
    this.onOpenLogin,
  });

  final VoidCallback onCompleted;
  final VoidCallback? onOpenLogin;

  static const String mascotWelcomeAsset = 'assets/mascot/mayra_fox_mascot.jpg';
  static const String mascotBrewAsset =
      'assets/mascot/mayra_fox_custom_brew.jpg';
  static const String mascotPayAsset = 'assets/mascot/mayra_fox_qris_pay.jpg';
  static const String mascotReadyAsset =
      'assets/mascot/mayra_fox_order_ready.jpg';

  @override
  State<CustomerOnboardingPage> createState() => _CustomerOnboardingPageState();
}

class _CustomerOnboardingPageState extends State<CustomerOnboardingPage>
    with TickerProviderStateMixin {
  static const List<_OnboardingStepSpec> _steps = [
    _OnboardingStepSpec(
      eyebrow: 'Selamat datang di Cafe Mayra',
      title: 'Racik kopi sesuai seleramu dari cabang terdekat',
      description:
          'Pilih outlet terdekat yang sedang buka, lalu sesuaikan ukuran cup, suhu, takaran gula, hingga topping favoritmu.',
      mascotAsset: CustomerOnboardingPage.mascotWelcomeAsset,
      accentColor: CustomerColors.caramel,
    ),
    _OnboardingStepSpec(
      eyebrow: 'Kustomisasi penuh',
      title: 'Atur ukuran cup, suhu, dan takaran gula sesukamu',
      description:
          'Nikmati harga promo per ukuran mulai dari Regular, Medium, hingga Large lengkap dengan pilihan topping ekstra.',
      mascotAsset: CustomerOnboardingPage.mascotBrewAsset,
      accentColor: CustomerColors.caramel,
    ),
    _OnboardingStepSpec(
      eyebrow: 'Pembayaran fleksibel',
      title: 'Bayar langsung via QRIS atau di kasir',
      description:
          'Gunakan QRIS dinamis langsung dari aplikasi untuk konfirmasi otomatis beserta struk PDF digital, atau bayar di counter.',
      mascotAsset: CustomerOnboardingPage.mascotPayAsset,
      accentColor: CustomerColors.sage,
    ),
    _OnboardingStepSpec(
      eyebrow: 'Terhubung ke Barista',
      title: 'Pantau progres racikan secara real-time',
      description:
          'Pesanan otomatis masuk ke antrean Barista. Lacak statusnya mulai dari menunggu, sedang diracik, hingga siap diambil.',
      mascotAsset: CustomerOnboardingPage.mascotReadyAsset,
      accentColor: CustomerColors.espresso,
    ),
  ];

  int _currentIndex = 0;
  bool _isTransitioning = false;

  /// Mengatur animasi masuk berlapis (fade + spring pop + gambar garis doodle)
  /// setiap kali step berganti, serta fade-out halus sebelum berpindah step.
  late final AnimationController _stageController;

  /// Mengatur gerakan mengambang halus (floating chips, kilau bintang,
  /// garis scan QRIS, dan uap kopi) secara kontinu di aplikasi nyata, namun
  /// tetap diam pada mode `flutter test` agar `pumpAndSettle` tidak timeout.
  late final AnimationController _ambientController;

  bool get _isFlutterTestBinding =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    _stageController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
      reverseDuration: const Duration(milliseconds: 170),
    )..forward();

    _ambientController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3400),
      value: 0.32,
    );
    if (!_isFlutterTestBinding) {
      _ambientController.repeat();
    }
  }

  @override
  void dispose() {
    _stageController.dispose();
    _ambientController.dispose();
    super.dispose();
  }

  Future<void> _transitionToStep(int targetIndex) async {
    final clamped = targetIndex.clamp(0, _steps.length - 1);
    if (_isTransitioning || clamped == _currentIndex) return;
    _isTransitioning = true;
    try {
      // Fade-out panggung saat ini
      await _stageController.reverse();
      if (!mounted) return;
      setState(() => _currentIndex = clamped);
      // Fade-in + koreografi elemen berlapis panggung berikutnya
      await _stageController.forward(from: 0.0);
    } finally {
      _isTransitioning = false;
    }
  }

  void _handleNext() {
    if (_currentIndex < _steps.length - 1) {
      _transitionToStep(_currentIndex + 1);
    } else {
      widget.onCompleted();
    }
  }

  void _handlePrevious() {
    if (_currentIndex > 0) {
      _transitionToStep(_currentIndex - 1);
    }
  }

  @override
  Widget build(BuildContext context) {
    final step = _steps[_currentIndex];
    final isLast = _currentIndex == _steps.length - 1;

    return Scaffold(
      backgroundColor: CustomerColors.cream,
      body: Focus(
        autofocus: true,
        onKeyEvent: (_, event) {
          if (event is KeyDownEvent) {
            if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
              _handleNext();
              return KeyEventResult.handled;
            }
            if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
              _handlePrevious();
              return KeyEventResult.handled;
            }
          }
          return KeyEventResult.ignored;
        },
        child: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onHorizontalDragEnd: (details) {
            final vx = details.primaryVelocity ?? 0;
            if (vx < -220 && _currentIndex < _steps.length - 1) {
              _transitionToStep(_currentIndex + 1);
            } else if (vx > 220 && _currentIndex > 0) {
              _transitionToStep(_currentIndex - 1);
            }
          },
          child: SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final isWide =
                    constraints.maxWidth >= 860 && constraints.maxHeight >= 520;
                if (isWide) {
                  return _buildWideDesktopStage(
                    step: step,
                    isLast: isLast,
                    constraints: constraints,
                  );
                }
                return _buildMobilePortraitStage(
                  step: step,
                  isLast: isLast,
                  constraints: constraints,
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBrandHeader({required bool isLast}) {
    return Row(
      children: [
        const CafeMayraLogo.customer(size: 34),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'Cafe Mayra',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 16.5,
              fontWeight: FontWeight.w700,
              color: CustomerColors.espresso,
              letterSpacing: -0.2,
            ),
          ),
        ),
        if (!isLast)
          TextButton(
            key: const ValueKey('onboarding_skip_btn'),
            onPressed: widget.onCompleted,
            style: TextButton.styleFrom(
              foregroundColor: CustomerColors.mutedText,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            child: const Text(
              'Lewati',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildWideDesktopStage({
    required _OnboardingStepSpec step,
    required bool isLast,
    required BoxConstraints constraints,
  }) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1040),
          child: Container(
            decoration: BoxDecoration(
              color: CustomerColors.cream,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: CustomerColors.border),
            ),
            padding: const EdgeInsets.fromLTRB(28, 24, 36, 24),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left: Animated Multi-Layered Fox Mascot & Floating App UI Stage
                  Expanded(
                    flex: 12,
                    child: SizedBox(
                      height: 460,
                      child: _AnimatedFoxFeatureStage(
                        stepIndex: _currentIndex,
                        step: step,
                        stageAnimation: _stageController,
                        ambientAnimation: _ambientController,
                        compact: false,
                      ),
                    ),
                  ),
                  const SizedBox(width: 36),

                  // Right: Fade-In / Fade-Out Typography + Reference-Style Controls
                  Expanded(
                    flex: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildBrandHeader(isLast: isLast),
                        const Spacer(),
                        const SizedBox(height: 20),
                        _buildAnimatedCopyBlock(step: step, isWide: true),
                        const Spacer(),
                        const SizedBox(height: 24),
                        _buildBottomControlsBar(isLast: isLast, isWide: true),
                        const SizedBox(height: 18),
                        Center(child: _buildPaginationDots()),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMobilePortraitStage({
    required _OnboardingStepSpec step,
    required bool isLast,
    required BoxConstraints constraints,
  }) {
    final isShort = constraints.maxHeight < 690;
    final stageHeight = isShort
        ? (constraints.maxHeight * 0.44).clamp(220.0, 290.0)
        : (constraints.maxHeight * 0.48).clamp(280.0, 380.0);

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 12, 22, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildBrandHeader(isLast: isLast),
              Expanded(
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(vertical: isShort ? 6 : 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        height: stageHeight,
                        width: double.infinity,
                        child: _AnimatedFoxFeatureStage(
                          stepIndex: _currentIndex,
                          step: step,
                          stageAnimation: _stageController,
                          ambientAnimation: _ambientController,
                          compact: true,
                        ),
                      ),
                      SizedBox(height: isShort ? 12 : 20),
                      _buildAnimatedCopyBlock(
                        step: step,
                        isWide: false,
                        isShort: isShort,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              _buildBottomControlsBar(isLast: isLast, isWide: false),
              SizedBox(height: isShort ? 10 : 14),
              Center(child: _buildPaginationDots()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAnimatedCopyBlock({
    required _OnboardingStepSpec step,
    required bool isWide,
    bool isShort = false,
  }) {
    return AnimatedBuilder(
      animation: _stageController,
      builder: (context, _) {
        final eyebrowFade = CurvedAnimation(
          parent: _stageController,
          curve: const Interval(0.10, 0.55, curve: Curves.easeOutCubic),
        ).value;
        final titleCurve = CurvedAnimation(
          parent: _stageController,
          curve: const Interval(0.18, 0.72, curve: Curves.easeOutCubic),
        ).value;
        final descCurve = CurvedAnimation(
          parent: _stageController,
          curve: const Interval(0.30, 0.88, curve: Curves.easeOutCubic),
        ).value;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: eyebrowFade,
              child: Transform.translate(
                offset: Offset(0, (1 - eyebrowFade) * 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CafeMayraFoxMascot(size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        step.eyebrow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: CustomerColors.caramel,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SizedBox(height: isShort ? 8 : 12),
            Opacity(
              opacity: titleCurve,
              child: Transform.translate(
                offset: Offset(0, (1 - titleCurve) * 14),
                child: Text(
                  step.title,
                  style: TextStyle(
                    fontSize: isWide ? 28 : (isShort ? 21.5 : 24.5),
                    height: 1.22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: CustomerColors.espresso,
                  ),
                ),
              ),
            ),
            SizedBox(height: isShort ? 8 : 10),
            Opacity(
              opacity: descCurve,
              child: Transform.translate(
                offset: Offset(0, (1 - descCurve) * 14),
                child: Text(
                  step.description,
                  style: TextStyle(
                    fontSize: isWide ? 14.5 : 13.5,
                    height: 1.5,
                    fontWeight: FontWeight.w400,
                    color: CustomerColors.mutedText,
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBackCircleButton({double size = 48}) {
    return Material(
      color: CustomerColors.surface,
      shape: const CircleBorder(
        side: BorderSide(color: CustomerColors.border),
      ),
      child: InkWell(
        key: const ValueKey('onboarding_prev_btn'),
        onTap: _handlePrevious,
        customBorder: const CircleBorder(),
        child: Tooltip(
          message: 'Sebelumnya',
          child: SizedBox(
            width: size,
            height: size,
            child: const Icon(
              Icons.arrow_back_rounded,
              color: CustomerColors.espresso,
              size: 20,
            ),
          ),
        ),
      ),
    );
  }

  /// Bar navigasi bawah:
  /// - Step 1..3: tombol bulat `←` (mulai step 2) di kiri + tombol bulat `→` dengan cincin progres di kanan.
  /// - Step terakhir: tombol bulat `←` di kiri + tombol kapsul `Mulai Pesan` (+ `Masuk / Daftar`).
  Widget _buildBottomControlsBar({
    required bool isLast,
    required bool isWide,
  }) {
    if (!isLast) {
      final progress = (_currentIndex + 1) / _steps.length;
      return Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          if (_currentIndex > 0)
            _buildBackCircleButton(size: 48)
          else
            const SizedBox(width: 48, height: 48),
          _AnimatedCircularNextButton(
            key: const ValueKey('onboarding_next_btn'),
            progress: progress,
            onTap: _handleNext,
          ),
        ],
      );
    }

    if (isWide) {
      return Row(
        children: [
          _buildBackCircleButton(size: 50),
          const SizedBox(width: 12),
          if (widget.onOpenLogin != null) ...[
            Expanded(
              child: OutlinedButton(
                key: const ValueKey('onboarding_login_btn'),
                onPressed: widget.onOpenLogin,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 50),
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Masuk / Daftar',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            flex: 2,
            child: FilledButton(
              key: const ValueKey('onboarding_finish_btn'),
              onPressed: widget.onCompleted,
              style: FilledButton.styleFrom(
                backgroundColor: CustomerColors.espresso,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 50),
                shape: const StadiumBorder(),
              ),
              child: const Text(
                'Mulai Pesan',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _buildBackCircleButton(size: 50),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton(
                key: const ValueKey('onboarding_finish_btn'),
                onPressed: widget.onCompleted,
                style: FilledButton.styleFrom(
                  backgroundColor: CustomerColors.espresso,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 50),
                  shape: const StadiumBorder(),
                ),
                child: const Text(
                  'Mulai Pesan',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
        if (widget.onOpenLogin != null) ...[
          const SizedBox(height: 8),
          TextButton(
            key: const ValueKey('onboarding_login_btn'),
            onPressed: widget.onOpenLogin,
            style: TextButton.styleFrom(
              foregroundColor: CustomerColors.espresso,
              minimumSize: const Size(0, 40),
            ),
            child: const Text(
              'Sudah punya akun? Masuk atau Daftar',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPaginationDots() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(_steps.length, (idx) {
        final active = idx == _currentIndex;
        return GestureDetector(
          onTap: () => _transitionToStep(idx),
          behavior: HitTestBehavior.opaque,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              width: active ? 20 : 7,
              height: 7,
              decoration: BoxDecoration(
                color: active ? CustomerColors.caramel : CustomerColors.dot,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        );
      }),
    );
  }
}

/// Tombol bulat `→` dengan cincin progres melingkar yang bergerak halus.
class _AnimatedCircularNextButton extends StatelessWidget {
  const _AnimatedCircularNextButton({
    super.key,
    required this.progress,
    required this.onTap,
  });

  final double progress;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.25, end: progress),
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
      builder: (context, animatedProgress, child) {
        return SizedBox(
          width: 60,
          height: 60,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 60,
                height: 60,
                child: CustomPaint(
                  painter: _CircularStepRingPainter(
                    progress: animatedProgress,
                    trackColor: CustomerColors.border,
                    progressColor: CustomerColors.caramel,
                  ),
                ),
              ),
              child!,
            ],
          ),
        );
      },
      child: Material(
        color: CustomerColors.espresso,
        shape: const CircleBorder(),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: const SizedBox(
            width: 48,
            height: 48,
            child: Icon(
              Icons.arrow_forward_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

class _CircularStepRingPainter extends CustomPainter {
  const _CircularStepRingPainter({
    required this.progress,
    required this.trackColor,
    required this.progressColor,
  });

  final double progress;
  final Color trackColor;
  final Color progressColor;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 4) / 2;
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2
      ..color = trackColor;
    canvas.drawCircle(center, radius, trackPaint);

    final arcPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..color = progressColor;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      arcPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _CircularStepRingPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor;
}

/// Panggung visual penuh animasi berlapis untuk setiap step:
/// Layer 1: Lingkaran halo latte lembut + doodle garis putus-putus, bintang
///          sangrai, dan biji kopi yang digambar bertahap.
/// Layer 2: Ilustrasi pose unik Mayra Fox (fade + zoom-in + ayunan lembut).
/// Layer 3..5: Kartu & chip fitur nyata aplikasi yang muncul *staggered* dengan
///             animasi spring-pop dan mengambang halus.
class _AnimatedFoxFeatureStage extends StatelessWidget {
  const _AnimatedFoxFeatureStage({
    required this.stepIndex,
    required this.step,
    required this.stageAnimation,
    required this.ambientAnimation,
    required this.compact,
  });

  final int stepIndex;
  final _OnboardingStepSpec step;
  final Animation<double> stageAnimation;
  final Animation<double> ambientAnimation;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([stageAnimation, ambientAnimation]),
      builder: (context, _) {
        final t = stageAnimation.value;
        final phase = ambientAnimation.value * 2 * math.pi;

        final haloProgress = CurvedAnimation(
          parent: stageAnimation,
          curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
        ).value;
        final foxProgress = CurvedAnimation(
          parent: stageAnimation,
          curve: const Interval(0.08, 0.68, curve: Curves.easeOutBack),
        ).value;
        final doodleProgress = CurvedAnimation(
          parent: stageAnimation,
          curve: const Interval(0.15, 0.85, curve: Curves.easeOutCubic),
        ).value;
        final chip1Progress = CurvedAnimation(
          parent: stageAnimation,
          curve: const Interval(0.26, 0.82, curve: Curves.easeOutBack),
        ).value;
        final chip2Progress = CurvedAnimation(
          parent: stageAnimation,
          curve: const Interval(0.38, 0.92, curve: Curves.easeOutBack),
        ).value;
        final cardProgress = CurvedAnimation(
          parent: stageAnimation,
          curve: const Interval(0.46, 1.0, curve: Curves.easeOutCubic),
        ).value;

        final bob1 = math.sin(phase) * 4.0;
        final bob2 = math.cos(phase + 1.1) * 4.5;
        final foxBob = math.sin(phase * 0.5) * 2.5;

        return LayoutBuilder(
          builder: (context, box) {
            final maxH = box.maxHeight;
            final foxSize = compact
                ? (maxH * 0.72).clamp(168.0, 256.0)
                : (maxH * 0.74).clamp(240.0, 336.0);
            final haloSize = foxSize * 0.92;

            return Opacity(
              opacity: t.clamp(0.0, 1.0),
              child: Stack(
                alignment: Alignment.center,
                clipBehavior: Clip.none,
                children: [
                  // Layer 1A: Warm Organic Halo Behind Mascot
                  Transform.scale(
                    scale: 0.78 + (0.22 * haloProgress),
                    child: Container(
                      width: haloSize,
                      height: haloSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: CustomerColors.softLatte.withValues(alpha: 0.85),
                        border: Border.all(
                          color: CustomerColors.border,
                          width: 1.2,
                        ),
                      ),
                    ),
                  ),

                  // Layer 1B: Editorial Hand-Drawn Doodles (dashed arcs, roast stars, beans, squiggles)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: CustomPaint(
                        painter: _EditorialDoodlePainter(
                          stepIndex: stepIndex,
                          drawProgress: doodleProgress,
                          ambientPhase: phase,
                          accentColor: step.accentColor,
                        ),
                      ),
                    ),
                  ),

                  // Layer 2: Unique Pose Mayra Fox Mascot (blended seamlessly on warm cream)
                  Transform.translate(
                    offset: Offset(0, -10 + (1 - foxProgress) * 18 + foxBob),
                    child: Transform.scale(
                      scale: (0.86 + 0.14 * foxProgress).clamp(0.6, 1.15),
                      child: Container(
                        width: foxSize,
                        height: foxSize,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: CustomerColors.cream,
                          border: Border.all(
                            color: CustomerColors.border,
                            width: 1.5,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: CustomerColors.espresso
                                  .withValues(alpha: 0.06),
                              blurRadius: 20,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Image.asset(
                          step.mascotAsset,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Center(
                            child: CafeMayraFoxMascot(
                              size: foxSize * 0.78,
                              showMedallion: false,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Layer 3..5: Step-Specific Animated App Feature Overlays
                  ..._buildStepFloatingElements(
                    stepIndex: stepIndex,
                    chip1Progress: chip1Progress,
                    chip2Progress: chip2Progress,
                    cardProgress: cardProgress,
                    bob1: bob1,
                    bob2: bob2,
                    phase: phase,
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  List<Widget> _buildStepFloatingElements({
    required int stepIndex,
    required double chip1Progress,
    required double chip2Progress,
    required double cardProgress,
    required double bob1,
    required double bob2,
    required double phase,
  }) {
    switch (stepIndex) {
      case 0:
        return [
          // Top-left floating branch open pill
          Positioned(
            top: compact ? 6 : 16,
            left: compact ? 0 : 12,
            child: _popFloatWrapper(
              progress: chip1Progress,
              dyOffset: bob1,
              child: _FloatingFeaturePill(
                leadingDotColor: CustomerColors.sage,
                icon: Icons.storefront_outlined,
                label: 'Cabang Bekasi • Buka',
                accentColor: CustomerColors.sage,
              ),
            ),
          ),
          // Top-right service mode pill
          Positioned(
            top: compact ? 38 : 44,
            right: compact ? 0 : 10,
            child: _popFloatWrapper(
              progress: chip2Progress,
              dyOffset: bob2,
              child: const _FloatingFeaturePill(
                icon: Icons.takeout_dining_outlined,
                label: 'Dine-In & Takeaway',
                accentColor: CustomerColors.caramel,
              ),
            ),
          ),
          // Bottom-center Iced Americano preview card
          Positioned(
            bottom: 0,
            left: compact ? 4 : 24,
            right: compact ? 4 : 24,
            child: _slideUpWrapper(
              progress: cardProgress,
              child: _FloatingMenuPreviewCard(
                outletText: 'Outlet Terdekat • Siap Meracik',
                title: 'Iced Americano',
                subtitle: 'Regular • Ice • Less Sugar',
                badgeText: 'Rp 19.000',
                icon: Icons.local_cafe_outlined,
                accentColor: CustomerColors.caramel,
              ),
            ),
          ),
        ];

      case 1:
        return [
          // Top-left per-size discount badge
          Positioned(
            top: compact ? 6 : 16,
            left: compact ? 0 : 10,
            child: _popFloatWrapper(
              progress: chip1Progress,
              dyOffset: bob1,
              child: const _FloatingPromoSizeBadge(
                sizeName: 'Regular',
                priceText: 'Rp 16.150',
                discountText: '-15%',
              ),
            ),
          ),
          // Top-right temperature toggle badge
          Positioned(
            top: compact ? 14 : 26,
            right: compact ? 0 : 12,
            child: _popFloatWrapper(
              progress: chip2Progress,
              dyOffset: bob2,
              child: const _FloatingFeaturePill(
                icon: Icons.ac_unit_rounded,
                label: 'Ice / Hot',
                accentColor: CustomerColors.espresso,
              ),
            ),
          ),
          // Bottom-center live customization summary strip
          Positioned(
            bottom: 0,
            left: compact ? 4 : 24,
            right: compact ? 4 : 24,
            child: _slideUpWrapper(
              progress: cardProgress,
              child: const _FloatingCustomChipsCard(),
            ),
          ),
        ];

      case 2:
        final scanNorm = (math.sin(phase) + 1) / 2;
        return [
          // Top-left animated QRIS scanner badge
          Positioned(
            top: compact ? 6 : 16,
            left: compact ? 0 : 14,
            child: _popFloatWrapper(
              progress: chip1Progress,
              dyOffset: bob1,
              child: _FloatingQrisScanBadge(scanPosition: scanNorm),
            ),
          ),
          // Top-right GoPay-green Lunas pill
          Positioned(
            top: compact ? 22 : 34,
            right: compact ? 0 : 12,
            child: _popFloatWrapper(
              progress: chip2Progress,
              dyOffset: bob2,
              child: const _FloatingFeaturePill(
                icon: Icons.verified_rounded,
                label: 'Transaksi Berhasil',
                accentColor: Color(0xFF00880F),
                tintedBackground: Color(0xFFE8F7EA),
              ),
            ),
          ),
          // Bottom-center receipt & payment method card
          Positioned(
            bottom: 0,
            left: compact ? 4 : 24,
            right: compact ? 4 : 24,
            child: _slideUpWrapper(
              progress: cardProgress,
              child: const _FloatingMenuPreviewCard(
                outletText: 'Bukti Pembayaran Otomatis',
                title: 'QRIS Dinamis & Kasir',
                subtitle: 'Konfirmasi instan • Unduh Struk PDF',
                badgeText: 'Lunas',
                icon: Icons.receipt_long_outlined,
                accentColor: CustomerColors.sage,
              ),
            ),
          ),
        ];

      default:
        return [
          // Top-left live queue notification pill
          Positioned(
            top: compact ? 8 : 18,
            left: compact ? 0 : 12,
            child: _popFloatWrapper(
              progress: chip1Progress,
              dyOffset: bob1,
              child: const _FloatingFeaturePill(
                leadingDotColor: CustomerColors.caramel,
                icon: Icons.notifications_active_outlined,
                label: 'Antrean Barista Live',
                accentColor: CustomerColors.espresso,
              ),
            ),
          ),
          // Top-right profile & history pill
          Positioned(
            top: compact ? 38 : 44,
            right: compact ? 0 : 12,
            child: _popFloatWrapper(
              progress: chip2Progress,
              dyOffset: bob2,
              child: const _FloatingFeaturePill(
                icon: Icons.history_rounded,
                label: 'Riwayat Pesanan',
                accentColor: CustomerColors.caramel,
              ),
            ),
          ),
          // Bottom-center animated 3-step Barista progress tracker
          Positioned(
            bottom: 0,
            left: compact ? 4 : 20,
            right: compact ? 4 : 20,
            child: _slideUpWrapper(
              progress: cardProgress,
              child: _FloatingBaristaTrackerCard(progress: cardProgress),
            ),
          ),
        ];
    }
  }

  Widget _popFloatWrapper({
    required double progress,
    required double dyOffset,
    required Widget child,
  }) {
    final safeOpacity = progress.clamp(0.0, 1.0);
    final safeScale = (0.72 + 0.28 * progress).clamp(0.5, 1.15);
    return Opacity(
      opacity: safeOpacity,
      child: Transform.translate(
        offset: Offset(0, dyOffset + (1 - safeOpacity) * 10),
        child: Transform.scale(
          scale: safeScale,
          child: child,
        ),
      ),
    );
  }

  Widget _slideUpWrapper({
    required double progress,
    required Widget child,
  }) {
    final safe = progress.clamp(0.0, 1.0);
    return Opacity(
      opacity: safe,
      child: Transform.translate(
        offset: Offset(0, (1 - safe) * 18),
        child: child,
      ),
    );
  }
}

class _FloatingFeaturePill extends StatelessWidget {
  const _FloatingFeaturePill({
    required this.icon,
    required this.label,
    required this.accentColor,
    this.leadingDotColor,
    this.tintedBackground,
  });

  final IconData icon;
  final String label;
  final Color accentColor;
  final Color? leadingDotColor;
  final Color? tintedBackground;

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 210),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: tintedBackground ?? CustomerColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: CustomerColors.border),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (leadingDotColor != null) ...[
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: leadingDotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
          ],
          Icon(icon, size: 14, color: accentColor),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: tintedBackground != null
                    ? accentColor
                    : CustomerColors.espresso,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingPromoSizeBadge extends StatelessWidget {
  const _FloatingPromoSizeBadge({
    required this.sizeName,
    required this.priceText,
    required this.discountText,
  });

  final String sizeName;
  final String priceText;
  final String discountText;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CustomerColors.caramel, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                sizeName,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: CustomerColors.mutedText,
                ),
              ),
              Text(
                priceText,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: CustomerColors.espresso,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: CustomerColors.danger.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              discountText,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: CustomerColors.danger,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingCustomChipsCard extends StatelessWidget {
  const _FloatingCustomChipsCard();

  @override
  Widget build(BuildContext context) {
    const tags = [
      ('Regular / Medium / Large', Icons.straighten_rounded),
      ('Less Sugar', Icons.water_drop_outlined),
      ('Extra Shot', Icons.bolt_rounded),
    ];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CustomerColors.border),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in tags)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: CustomerColors.activePill,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: CustomerColors.border),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(item.$2, size: 13, color: CustomerColors.caramel),
                  const SizedBox(width: 4),
                  Text(
                    item.$1,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: CustomerColors.espresso,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _FloatingQrisScanBadge extends StatelessWidget {
  const _FloatingQrisScanBadge({required this.scanPosition});

  final double scanPosition;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CustomerColors.border),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.06),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 32,
            height: 32,
            child: Stack(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: CustomerColors.softLatte,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.qr_code_2_rounded,
                    size: 22,
                    color: CustomerColors.espresso,
                  ),
                ),
                Positioned(
                  top: 4 + (scanPosition.clamp(0.0, 1.0) * 22),
                  left: 3,
                  right: 3,
                  child: Container(
                    height: 2,
                    decoration: BoxDecoration(
                      color: const Color(0xFF00AA13),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Text(
            'Scan QRIS',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: CustomerColors.espresso,
            ),
          ),
        ],
      ),
    );
  }
}

class _FloatingBaristaTrackerCard extends StatelessWidget {
  const _FloatingBaristaTrackerCard({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final stages = [
      ('Menunggu', progress >= 0.2),
      ('Diracik', progress >= 0.55),
      ('Siap Diambil', progress >= 0.85),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CustomerColors.border),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final connectorWidth =
              ((box.maxWidth - 236) / 2).clamp(10.0, 42.0);
          return FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (int i = 0; i < stages.length; i++) ...[
                  if (i > 0)
                    Container(
                      width: connectorWidth,
                      height: 2,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      color: stages[i].$2
                          ? CustomerColors.sage
                          : CustomerColors.border,
                    ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        stages[i].$2
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 14,
                        color: i == 2 && stages[i].$2
                            ? CustomerColors.sage
                            : CustomerColors.caramel,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        stages[i].$1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight:
                              i == 2 ? FontWeight.w700 : FontWeight.w600,
                          color: i == 2 && stages[i].$2
                              ? CustomerColors.sage
                              : CustomerColors.espresso,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FloatingMenuPreviewCard extends StatelessWidget {
  const _FloatingMenuPreviewCard({
    required this.outletText,
    required this.title,
    required this.subtitle,
    required this.badgeText,
    required this.icon,
    required this.accentColor,
  });

  final String outletText;
  final String title;
  final String subtitle;
  final String badgeText;
  final IconData icon;
  final Color accentColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: CustomerColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CustomerColors.border),
        boxShadow: [
          BoxShadow(
            color: CustomerColors.espresso.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: CustomerColors.activePill,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accentColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  outletText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: accentColor,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: CustomerColors.espresso,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: CustomerColors.mutedText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badgeText,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: accentColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Menggambar aksen ilustrasi bergaya buku cerita / referensi editorial:
/// garis lengkung putus-putus, bintang 4-sudut berkilau, ulir uap, dan biji kopi.
class _EditorialDoodlePainter extends CustomPainter {
  const _EditorialDoodlePainter({
    required this.stepIndex,
    required this.drawProgress,
    required this.ambientPhase,
    required this.accentColor,
  });

  final int stepIndex;
  final double drawProgress;
  final double ambientPhase;
  final Color accentColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawProgress <= 0 || size.width <= 0 || size.height <= 0) return;

    final w = size.width;
    final h = size.height;

    // 1. Hand-drawn dashed curved loop (like the yellow dashed path in the reference)
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = CustomerColors.caramel.withValues(
        alpha: 0.42 * drawProgress.clamp(0.0, 1.0),
      );

    final curvePath = Path();
    if (stepIndex.isEven) {
      curvePath
        ..moveTo(w * 0.10, h * 0.64)
        ..cubicTo(w * 0.04, h * 0.36, w * 0.24, h * 0.14, w * 0.50, h * 0.12)
        ..cubicTo(w * 0.78, h * 0.10, w * 0.94, h * 0.36, w * 0.88, h * 0.66);
    } else {
      curvePath
        ..moveTo(w * 0.12, h * 0.32)
        ..cubicTo(w * 0.06, h * 0.62, w * 0.26, h * 0.78, w * 0.52, h * 0.76)
        ..cubicTo(w * 0.80, h * 0.74, w * 0.94, h * 0.52, w * 0.86, h * 0.26);
    }

    for (final metric in curvePath.computeMetrics()) {
      final maxLen = metric.length * drawProgress.clamp(0.0, 1.0);
      double dist = 0;
      while (dist < maxLen) {
        final next = math.min(dist + 6.0, maxLen);
        canvas.drawPath(metric.extractPath(dist, next), dashPaint);
        dist += 12.0;
      }
    }

    // 2. Curly spring squiggle accent (bottom-right / bottom-left like reference)
    final squigglePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round
      ..color = accentColor.withValues(
        alpha: 0.48 * drawProgress.clamp(0.0, 1.0),
      );
    final sx = stepIndex.isEven ? w * 0.80 : w * 0.15;
    final sy = h * 0.70;
    final squiggle = Path()
      ..moveTo(sx, sy)
      ..cubicTo(sx + 8, sy - 10, sx + 16, sy + 10, sx + 22, sy - 2)
      ..cubicTo(sx + 28, sy - 12, sx + 34, sy + 8, sx + 42, sy - 3);
    for (final m in squiggle.computeMetrics()) {
      canvas.drawPath(
        m.extractPath(0, m.length * drawProgress.clamp(0.0, 1.0)),
        squigglePaint,
      );
    }

    // 3. Twinkling 4-point editorial stars (✦) & warm dots around the mascot
    final starSpecs = <(double rx, double ry, double radius, double phaseOff, Color color)>[
      (0.16, 0.24, 8.5, 0.0, CustomerColors.caramel),
      (0.84, 0.22, 7.5, 1.4, CustomerColors.amber),
      (0.88, 0.56, 6.5, 2.6, CustomerColors.caramel),
      (0.13, 0.58, 6.0, 3.8, CustomerColors.sage),
    ];

    for (final s in starSpecs) {
      final pulse = 0.78 + 0.22 * math.sin(ambientPhase + s.$4);
      final r = s.$3 * drawProgress.clamp(0.0, 1.0) * pulse;
      if (r <= 0.5) continue;
      _drawFourPointStar(
        canvas,
        center: Offset(w * s.$1, h * s.$2),
        radius: r,
        color: s.$5.withValues(alpha: 0.85 * drawProgress.clamp(0.0, 1.0)),
      );
    }

    // 4. Floating roasted coffee bean glyphs
    _drawCoffeeBean(
      canvas,
      center: Offset(
        w * 0.22,
        h * 0.16 + math.sin(ambientPhase + 0.6) * 3,
      ),
      size: 11 * drawProgress.clamp(0.0, 1.0),
      angle: -0.4,
    );
    _drawCoffeeBean(
      canvas,
      center: Offset(
        w * 0.78,
        h * 0.68 + math.cos(ambientPhase + 1.8) * 3,
      ),
      size: 10 * drawProgress.clamp(0.0, 1.0),
      angle: 0.55,
    );
  }

  void _drawFourPointStar(
    Canvas canvas, {
    required Offset center,
    required double radius,
    required Color color,
  }) {
    final inner = radius * 0.28;
    final path = Path()
      ..moveTo(center.dx, center.dy - radius)
      ..quadraticBezierTo(
        center.dx + inner,
        center.dy - inner,
        center.dx + radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx + inner,
        center.dy + inner,
        center.dx,
        center.dy + radius,
      )
      ..quadraticBezierTo(
        center.dx - inner,
        center.dy + inner,
        center.dx - radius,
        center.dy,
      )
      ..quadraticBezierTo(
        center.dx - inner,
        center.dy - inner,
        center.dx,
        center.dy - radius,
      )
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawCoffeeBean(
    Canvas canvas, {
    required Offset center,
    required double size,
    required double angle,
  }) {
    if (size <= 1) return;
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(angle);
    final rect = Rect.fromCenter(
      center: Offset.zero,
      width: size * 1.25,
      height: size * 0.88,
    );
    canvas.drawOval(
      rect,
      Paint()..color = CustomerColors.espresso.withValues(alpha: 0.22),
    );
    final crease = Path()
      ..moveTo(-size * 0.45, 0)
      ..cubicTo(-size * 0.15, -size * 0.18, size * 0.15, size * 0.18, size * 0.45, 0);
    canvas.drawPath(
      crease,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..color = CustomerColors.cream,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _EditorialDoodlePainter oldDelegate) =>
      oldDelegate.stepIndex != stepIndex ||
      oldDelegate.drawProgress != drawProgress ||
      oldDelegate.ambientPhase != ambientPhase ||
      oldDelegate.accentColor != accentColor;
}
