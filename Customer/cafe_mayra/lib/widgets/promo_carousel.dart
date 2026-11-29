import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

class PromoCarousel extends StatefulWidget {
  const PromoCarousel({
    super.key,
    required this.promos,
    required this.settings,
    this.height = 175,
    this.borderRadius = 18,
    this.onTapPromo,
  });

  final List<PromoModel> promos;
  final CafeSettings settings;
  final double height;
  final double borderRadius;
  final ValueChanged<PromoModel>? onTapPromo;

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  int _index = 0;
  int _direction = 1;
  Timer? _timer;

  static const _fallbackBannerUrl =
      'https://images.unsplash.com/photo-1510586909270-7b3ba37fd565?auto=format&fit=crop&w=1200&h=720&q=80';

  List<PromoModel> get _slides {
    if (widget.promos.isNotEmpty) return widget.promos;
    return [
      PromoModel(
        promoId: 'default_banner',
        nama: 'Signature Coffee ${widget.settings.namaKafe}',
        kode: 'NEW COFFEE',
        tipe: PromoType.persen,
        nilai: 0,
        bannerImageUrl: _fallbackBannerUrl,
      ),
    ];
  }

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant PromoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.carouselAutoPlay != widget.settings.carouselAutoPlay ||
        oldWidget.settings.carouselIntervalSeconds !=
            widget.settings.carouselIntervalSeconds ||
        oldWidget.promos.length != widget.promos.length) {
      if (_index >= _slides.length) _index = 0;
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _restartTimer() {
    _timer?.cancel();
    if (!widget.settings.carouselAutoPlay || _slides.length <= 1) return;
    _timer = Timer.periodic(
      Duration(seconds: widget.settings.carouselIntervalSeconds.clamp(2, 15)),
      (_) => _nextSlide(),
    );
  }

  void _nextSlide() {
    if (!mounted || _slides.length <= 1) return;
    setState(() {
      _direction = 1;
      _index = (_index + 1) % _slides.length;
    });
  }

  void _prevSlide() {
    if (!mounted || _slides.length <= 1) return;
    setState(() {
      _direction = -1;
      _index = (_index - 1 + _slides.length) % _slides.length;
    });
  }

  Widget _buildTransition(Widget child, Animation<double> animation) {
    final mode = widget.settings.carouselTransition;
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
    );

    switch (mode) {
      case 'fade':
        return FadeTransition(opacity: curved, child: child);
      case 'scale':
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
            child: child,
          ),
        );
      case 'flip':
        return FadeTransition(
          opacity: curved,
          child: AnimatedBuilder(
            animation: curved,
            builder: (context, inner) {
              final angle = (1 - curved.value) * (math.pi / 4) * _direction;
              return Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(angle),
                child: inner,
              );
            },
            child: child,
          ),
        );
      case 'slide':
      default:
        final offset = Tween<Offset>(
          begin: Offset(0.25 * _direction, 0),
          end: Offset.zero,
        ).animate(curved);
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(position: offset, child: child),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slides;
    final safeIndex = _index % slides.length;
    final current = slides[safeIndex];
    final imgUrl = current.bannerImageUrl.trim().isNotEmpty
        ? current.bannerImageUrl.trim()
        : _fallbackBannerUrl;

    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration: Duration(
                  milliseconds: widget.settings.carouselTransitionDurationMs
                      .clamp(200, 1200),
                ),
                transitionBuilder: _buildTransition,
                child: GestureDetector(
                  key: ValueKey('${current.promoId}_$safeIndex'),
                  onTap: widget.promos.isNotEmpty && widget.onTapPromo != null
                      ? () => widget.onTapPromo!(current)
                      : null,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        imgUrl,
                        fit: BoxFit.cover,
                        cacheWidth: 960,
                        filterQuality: FilterQuality.low,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => Container(
                          color: CustomerColors.espresso,
                          child: const Icon(
                            Icons.local_cafe_rounded,
                            size: 54,
                            color: CustomerColors.caramel,
                          ),
                        ),
                      ),
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.black.withValues(alpha: 0.12),
                            Colors.black.withValues(alpha: 0.72),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: CustomerColors.caramel,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              current.kode,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            current.nama,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              height: 1.15,
                            ),
                          ),
                          if (current.nilai > 0) ...[
                            const SizedBox(height: 3),
                            Text(
                              current.benefitSummary,
                              style: const TextStyle(
                                color: Color(0xFFF3E5D8),
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (slides.length > 1) ...[
              Positioned(
                left: 6,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.35),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _prevSlide,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                ),
              ),
              Positioned(
                right: 6,
                top: 0,
                bottom: 0,
                child: Center(
                  child: IconButton.filledTonal(
                    visualDensity: VisualDensity.compact,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.black.withValues(alpha: 0.35),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _nextSlide,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ),
              ),
              Positioned(
                bottom: 10,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(slides.length, (i) {
                    final active = i == safeIndex;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      height: 6,
                      width: active ? 20 : 6,
                      decoration: BoxDecoration(
                        color: active
                            ? CustomerColors.caramel
                            : Colors.white.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    );
                  }),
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
