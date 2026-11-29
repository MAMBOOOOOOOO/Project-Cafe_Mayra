import 'dart:async';
import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class _ShowcaseSlide {
  const _ShowcaseSlide({
    required this.keyId,
    required this.badge,
    required this.title,
    required this.subtitle,
    required this.imageUrl,
    required this.isPromo,
  });

  final String keyId;
  final String badge;
  final String title;
  final String subtitle;
  final String imageUrl;
  final bool isPromo;
}

class PosShowcaseCarousel extends StatefulWidget {
  const PosShowcaseCarousel({
    super.key,
    required this.promos,
    required this.menus,
    required this.settings,
  });

  final List<PromoModel> promos;
  final List<MenuItemModel> menus;
  final CafeSettings settings;

  @override
  State<PosShowcaseCarousel> createState() => _PosShowcaseCarouselState();
}

class _PosShowcaseCarouselState extends State<PosShowcaseCarousel> {
  int _index = 0;
  int _direction = 1;
  Timer? _timer;

  static const _fallbackUrl =
      'https://images.unsplash.com/photo-1510586909270-7b3ba37fd565?auto=format&fit=crop&w=1200&h=720&q=80';

  List<_ShowcaseSlide> get _slides {
    final items = <_ShowcaseSlide>[];

    for (final c in widget.settings.displayCustomSlides.where((e) => e.isActive)) {
      items.add(
        _ShowcaseSlide(
          keyId: 'custom_${c.id}',
          badge: c.badge.trim().isNotEmpty ? c.badge.trim() : 'INFO',
          title: c.title.trim().isNotEmpty ? c.title.trim() : widget.settings.namaKafe,
          subtitle: c.subtitle.trim(),
          imageUrl: c.imageUrl.trim().isNotEmpty ? c.imageUrl.trim() : _fallbackUrl,
          isPromo: true,
        ),
      );
    }

    if (widget.settings.displayShowPromos) {
      for (final p in widget.promos.where((e) => e.isActive)) {
        items.add(
          _ShowcaseSlide(
            keyId: 'promo_${p.promoId}',
            badge: 'PROMO • ${p.kode}',
            title: p.nama,
            subtitle: p.benefitSummary,
            imageUrl: p.bannerImageUrl.trim().isNotEmpty
                ? p.bannerImageUrl.trim()
                : _fallbackUrl,
            isPromo: true,
          ),
        );
      }
    }

    if (widget.settings.displayShowMenus) {
      for (final m in widget.menus.where((e) => e.isAvailable)) {
        if (m.gambarUrl.trim().isEmpty) continue;
        final labelPart =
            m.labelVisual.trim().isNotEmpty ? m.labelVisual.trim().toUpperCase() : '';
        items.add(
          _ShowcaseSlide(
            keyId: 'menu_${m.menuId}',
            badge: m.hasDiscount
                ? 'DISKON ${m.discountBadgeLabel}${labelPart.isNotEmpty ? ' • $labelPart' : ''} • ${m.kategori.toUpperCase()}'
                : labelPart.isNotEmpty
                    ? '$labelPart • ${m.kategori.toUpperCase()}'
                    : 'MENU • ${m.kategori.toUpperCase()}',
            title: m.nama,
            subtitle: m.hasDiscount
                ? 'Promo ${CurrencyFormatter.formatIdr(m.hargaSetelahDiskon)} (Normal ${CurrencyFormatter.formatIdr(m.harga)})${m.deskripsi.isNotEmpty ? ' — ${m.deskripsi}' : ''}'
                : '${CurrencyFormatter.formatIdr(m.harga)}${m.deskripsi.isNotEmpty ? ' — ${m.deskripsi}' : ''}',
            imageUrl: m.gambarUrl.trim(),
            isPromo: m.hasDiscount,
          ),
        );
      }
    }

    if (items.isEmpty) {
      items.add(
        _ShowcaseSlide(
          keyId: 'default_welcome',
          badge: 'NEW COFFEE',
          title: widget.settings.namaKafe,
          subtitle: widget.settings.headerStruk,
          imageUrl: _fallbackUrl,
          isPromo: true,
        ),
      );
    }

    return items;
  }

  @override
  void initState() {
    super.initState();
    _restartTimer();
  }

  @override
  void didUpdateWidget(covariant PosShowcaseCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.settings.carouselAutoPlay != widget.settings.carouselAutoPlay ||
        oldWidget.settings.carouselIntervalSeconds !=
            widget.settings.carouselIntervalSeconds ||
        oldWidget.settings.displayShowPromos !=
            widget.settings.displayShowPromos ||
        oldWidget.settings.displayShowMenus !=
            widget.settings.displayShowMenus ||
        oldWidget.settings.displayCustomSlides.length !=
            widget.settings.displayCustomSlides.length ||
        oldWidget.promos.length != widget.promos.length ||
        oldWidget.menus.length != widget.menus.length) {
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
      (_) => _next(),
    );
  }

  void _next() {
    if (!mounted || _slides.length <= 1) return;
    setState(() {
      _direction = 1;
      _index = (_index + 1) % _slides.length;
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

    return RepaintBoundary(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedSwitcher(
              duration: Duration(
                milliseconds: widget.settings.carouselTransitionDurationMs
                    .clamp(200, 1200),
              ),
              transitionBuilder: _buildTransition,
              child: Stack(
                key: ValueKey('${current.keyId}_$safeIndex'),
                fit: StackFit.expand,
                children: [
                  Image.network(
                    current.imageUrl,
                    fit: BoxFit.cover,
                    cacheWidth: 960,
                    filterQuality: FilterQuality.low,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => Container(
                      color: PosColors.espresso,
                      child: const Icon(
                        Icons.local_cafe_rounded,
                        size: 64,
                        color: PosColors.caramel,
                      ),
                    ),
                  ),
                Container(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.10),
                        Colors.black.withValues(alpha: 0.78),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 20, 22, 34),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: current.isPromo
                              ? PosColors.caramel
                              : PosColors.sage,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          current.badge,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        current.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w900,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        current.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Color(0xFFF3E5D8),
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (slides.length > 1)
            Positioned(
              bottom: 12,
              left: 20,
              right: 20,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(slides.length, (i) {
                  final active = i == safeIndex;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    height: 6,
                    width: active ? 22 : 6,
                    decoration: BoxDecoration(
                      color: active
                          ? PosColors.caramel
                          : Colors.white.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    ),
    );
  }
}
