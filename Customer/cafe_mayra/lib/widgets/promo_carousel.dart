import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/customer_theme.dart';

class ShowcaseSlideItem {
  const ShowcaseSlideItem({
    required this.badge,
    required this.title,
    this.subtitle = '',
    this.imageUrl = '',
  });

  final String badge;
  final String title;
  final String subtitle;
  final String imageUrl;
}

class PromoCarousel extends StatefulWidget {
  const PromoCarousel({
    super.key,
    required this.settings,
    this.slides = const [],
    this.height = 175,
    this.borderRadius = 18,
    this.onTapSlide,
  });

  final CafeSettings settings;
  final List<ShowcaseSlideItem> slides;
  final double height;
  final double borderRadius;
  final VoidCallback? onTapSlide;

  @override
  State<PromoCarousel> createState() => _PromoCarouselState();
}

class _PromoCarouselState extends State<PromoCarousel> {
  static const int _virtualLoopMultiplier = 1000;
  static const _fallbackBannerUrl =
      'https://images.unsplash.com/photo-1510586909270-7b3ba37fd565?auto=format&fit=crop&w=1200&h=720&q=80';

  late PageController _pageController;
  int _index = 0;
  Timer? _timer;

  List<ShowcaseSlideItem> get _slides {
    if (widget.slides.isNotEmpty) return widget.slides;
    final configured = widget.settings
        .resolveCustomerBanners()
        .map(
          (s) => ShowcaseSlideItem(
            badge: s.badge.trim(),
            title: s.title.trim(),
            subtitle: s.subtitle.trim(),
            imageUrl: s.imageUrl.trim(),
          ),
        )
        .toList();
    if (configured.isNotEmpty) return configured;
    return [
      ShowcaseSlideItem(
        badge: 'Promo Spesial',
        title: 'Ngopi Santai, Cerita Panjang',
        subtitle: widget.settings.slogan.trim().isNotEmpty
            ? widget.settings.slogan.trim()
            : 'Racikan kopi segar dari cabang terdekat ${widget.settings.namaKafe}.',
        imageUrl: _fallbackBannerUrl,
      ),
    ];
  }

  int _initialPageFor(int slideCount) =>
      slideCount > 1 ? slideCount * _virtualLoopMultiplier : 0;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: _initialPageFor(_slides.length),
    );
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant PromoCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldConfigured = oldWidget.settings.resolveCustomerBanners();
    final oldCount = oldWidget.slides.isNotEmpty
        ? oldWidget.slides.length
        : (oldConfigured.isNotEmpty ? oldConfigured.length : 1);
    final newCount = _slides.length;
    if (oldCount != newCount) {
      _index = 0;
      final previous = _pageController;
      _pageController = PageController(initialPage: _initialPageFor(newCount));
      WidgetsBinding.instance.addPostFrameCallback((_) => previous.dispose());
    }
    if (oldWidget.settings.carouselAutoPlay !=
            widget.settings.carouselAutoPlay ||
        oldWidget.settings.carouselIntervalSeconds !=
            widget.settings.carouselIntervalSeconds ||
        oldCount != newCount) {
      _restartTimer();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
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
    if (!mounted || _slides.length <= 1 || !_pageController.hasClients) return;
    _pageController.nextPage(
      duration: Duration(
        milliseconds:
            widget.settings.carouselTransitionDurationMs.clamp(250, 1200),
      ),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final slides = _slides;
    final safeIndex = _index % slides.length;

    return RepaintBoundary(
      child: SizedBox(
        height: widget.height,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.borderRadius),
          child: Stack(
            fit: StackFit.expand,
            children: [
              PageView.builder(
                controller: _pageController,
                itemCount: slides.length <= 1 ? slides.length : null,
                physics: slides.length > 1
                    ? const PageScrollPhysics()
                    : const NeverScrollableScrollPhysics(),
                onPageChanged: (page) {
                  if (!mounted) return;
                  setState(() => _index = page % slides.length);
                },
                itemBuilder: (context, rawIndex) {
                  final slide = slides[rawIndex % slides.length];
                  final imgUrl = slide.imageUrl.trim().isNotEmpty
                      ? slide.imageUrl.trim()
                      : _fallbackBannerUrl;
                  return _ShowcaseSlideCard(
                    slide: slide,
                    imageUrl: imgUrl,
                    onTap: widget.onTapSlide,
                  );
                },
              ),
              if (slides.length > 1)
                Positioned(
                  bottom: 10,
                  left: 16,
                  right: 16,
                  child: IgnorePointer(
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
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShowcaseSlideCard extends StatelessWidget {
  const _ShowcaseSlideCard({
    required this.slide,
    required this.imageUrl,
    this.onTap,
  });

  final ShowcaseSlideItem slide;
  final String imageUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasTextOverlay = slide.badge.trim().isNotEmpty ||
        slide.title.trim().isNotEmpty ||
        slide.subtitle.trim().isNotEmpty;
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CafeImageView(
            source: imageUrl,
            fit: BoxFit.cover,
            cacheWidth: 960,
            fallback: Container(
              color: CustomerColors.espresso,
              child: const Icon(
                Icons.local_cafe_rounded,
                size: 54,
                color: CustomerColors.caramel,
              ),
            ),
          ),
          if (hasTextOverlay) ...[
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
                  if (slide.badge.trim().isNotEmpty)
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
                        slide.badge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (slide.title.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      slide.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.15,
                      ),
                    ),
                  ],
                  if (slide.subtitle.trim().isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      slide.subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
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
        ],
      ),
    );
  }
}
