import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';

/// Displays a bundled package asset (`asset:assets/...`), a
/// `data:image/...;base64,...` URI (from database gallery uploads), or a
/// standard network image URL, with graceful fallback.
class CafeImageView extends StatefulWidget {
  const CafeImageView({
    super.key,
    required this.source,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
    this.filterQuality = FilterQuality.low,
    this.grayscale = false,
    this.fallback,
  });

  final String source;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final FilterQuality filterQuality;
  final bool grayscale;
  final Widget? fallback;

  @override
  State<CafeImageView> createState() => _CafeImageViewState();
}

const ColorFilter _kGrayscaleColorFilter = ColorFilter.matrix(<double>[
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0.2126, 0.7152, 0.0722, 0, 0,
  0, 0, 0, 1, 0,
]);

class _CafeImageViewState extends State<CafeImageView> {
  String _lastSource = '';
  Uint8List? _decodedBytes;
  bool _isDataUri = false;

  @override
  void initState() {
    super.initState();
    _syncBytes();
  }

  @override
  void didUpdateWidget(covariant CafeImageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _syncBytes();
    }
  }

  void _syncBytes() {
    final trimmed = widget.source.trim();
    if (trimmed == _lastSource) return;
    _lastSource = trimmed;
    if (trimmed.toLowerCase().startsWith('data:image/')) {
      _isDataUri = true;
      final commaIdx = trimmed.indexOf(',');
      if (commaIdx >= 0 && commaIdx + 1 < trimmed.length) {
        try {
          _decodedBytes = base64Decode(trimmed.substring(commaIdx + 1));
          return;
        } catch (_) {}
      }
      _decodedBytes = null;
    } else {
      _isDataUri = false;
      _decodedBytes = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final fallback = widget.fallback ??
        const Center(
          child: Icon(Icons.image_not_supported_outlined),
        );
    final trimmed = widget.source.trim();
    Widget result;
    if (trimmed.isEmpty) {
      result = fallback;
    } else if (trimmed.toLowerCase().startsWith('asset:')) {
      final rawAsset = trimmed.substring(6).trim();
      final cleanPath =
          rawAsset.startsWith('/') ? rawAsset.substring(1) : rawAsset;
      String? pkg;
      String resolvedPath = cleanPath;
      if (cleanPath.startsWith('packages/')) {
        final rest = cleanPath.substring('packages/'.length);
        final slash = rest.indexOf('/');
        if (slash > 0) {
          pkg = rest.substring(0, slash);
          resolvedPath = rest.substring(slash + 1);
        }
      } else if (cleanPath.startsWith('assets/debug_menus/')) {
        pkg = 'cafe_mayra_core';
      }
      result = Image.asset(
        resolvedPath,
        package: pkg,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        cacheWidth: widget.cacheWidth,
        filterQuality: widget.filterQuality,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    } else if (_isDataUri) {
      final bytes = _decodedBytes;
      if (bytes == null || bytes.isEmpty) {
        result = fallback;
      } else {
        result = Image.memory(
          bytes,
          fit: widget.fit,
          width: widget.width,
          height: widget.height,
          cacheWidth: widget.cacheWidth,
          filterQuality: widget.filterQuality,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => fallback,
        );
      }
    } else {
      result = Image.network(
        trimmed,
        fit: widget.fit,
        width: widget.width,
        height: widget.height,
        cacheWidth: widget.cacheWidth,
        filterQuality: widget.filterQuality,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    }

    if (widget.grayscale) {
      return ColorFiltered(
        colorFilter: _kGrayscaleColorFilter,
        child: result,
      );
    }
    return result;
  }
}
