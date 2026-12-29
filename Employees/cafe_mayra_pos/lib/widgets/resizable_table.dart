import 'dart:math' as math;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';

class ResizableTableColumn {
  const ResizableTableColumn({
    required this.label,
    required this.initialFraction,
    this.minWidth = 84,
    this.align = TextAlign.left,
  });

  final String label;
  final double initialFraction;
  final double minWidth;
  final TextAlign align;
}

/// Excel-style desktop table with interactive draggable column dividers:
/// - Hovering a header divider highlights it and shows the horizontal resize cursor.
/// - Dragging resizes the adjacent columns smoothly while respecting [minWidth].
/// - Shows a live vertical guide line and width indicator pill (`Width: 240 px`)
///   while dragging.
/// - Double-clicking any divider resets all columns back to their default proportions.
class ResizableDataTable extends StatefulWidget {
  const ResizableDataTable({
    super.key,
    required this.columns,
    required this.itemCount,
    required this.scrollController,
    required this.rowCellsBuilder,
    this.rowBackgroundBuilder,
    this.horizontalPadding = 18,
    this.rowVerticalPadding = 11,
  });

  final List<ResizableTableColumn> columns;
  final int itemCount;
  final ScrollController scrollController;
  final List<Widget> Function(BuildContext context, int index) rowCellsBuilder;
  final Color? Function(int index)? rowBackgroundBuilder;
  final double horizontalPadding;
  final double rowVerticalPadding;

  @override
  State<ResizableDataTable> createState() => _ResizableDataTableState();
}

class _ResizableDataTableState extends State<ResizableDataTable> {
  late List<double> _fractions;
  int? _hoveredDivider;
  int? _draggingDivider;
  double _dragIndicatorX = 0;
  String _dragIndicatorText = '';

  @override
  void initState() {
    super.initState();
    _fractions = _normalizedDefaults();
  }

  @override
  void didUpdateWidget(covariant ResizableDataTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.columns.length != widget.columns.length) {
      _fractions = _normalizedDefaults();
    }
  }

  List<double> _normalizedDefaults() {
    final total = widget.columns.fold<double>(
      0,
      (sum, col) => sum + math.max(0.01, col.initialFraction),
    );
    return widget.columns
        .map((c) => math.max(0.01, c.initialFraction) / total)
        .toList();
  }

  List<double> _resolveWidths(double totalWidth) {
    final count = widget.columns.length;
    if (count == 0) return const [];
    final raw = List<double>.generate(
      count,
      (i) => totalWidth * _fractions[i],
    );
    final sumMin =
        widget.columns.fold<double>(0, (s, c) => s + c.minWidth);
    if (totalWidth <= sumMin) {
      return widget.columns
          .map((c) => totalWidth * (c.minWidth / math.max(1.0, sumMin)))
          .toList();
    }
    // Enforce minWidth cleanly by borrowing surplus proportionally from wider columns.
    final widths = List<double>.from(raw);
    double deficit = 0;
    for (int i = 0; i < count; i++) {
      if (widths[i] < widget.columns[i].minWidth) {
        deficit += widget.columns[i].minWidth - widths[i];
        widths[i] = widget.columns[i].minWidth;
      }
    }
    if (deficit > 0) {
      double surplusTotal = 0;
      for (int i = 0; i < count; i++) {
        surplusTotal += math.max(0, widths[i] - widget.columns[i].minWidth);
      }
      if (surplusTotal > 0) {
        for (int i = 0; i < count; i++) {
          final surplus = math.max(0.0, widths[i] - widget.columns[i].minWidth);
          if (surplus > 0) {
            widths[i] -= deficit * (surplus / surplusTotal);
          }
        }
      }
    }
    return widths;
  }

  void _handleDragUpdate(int dividerIdx, double deltaDx, double totalWidth) {
    if (totalWidth <= 0 || deltaDx == 0) return;
    final widths = _resolveWidths(totalWidth);

    if (deltaDx > 0) {
      // Expanding column dividerIdx: borrow width from right neighbor first,
      // then cascade to columns further right if needed.
      double remaining = deltaDx;
      double gained = 0;
      for (int j = dividerIdx + 1; j < widths.length && remaining > 0; j++) {
        final avail = math.max(0.0, widths[j] - widget.columns[j].minWidth);
        if (avail <= 0) continue;
        final take = math.min(avail, remaining);
        widths[j] -= take;
        gained += take;
        remaining -= take;
      }
      widths[dividerIdx] += gained;
    } else {
      // Shrinking column dividerIdx: push width into right neighbor,
      // borrowing from dividerIdx first then cascading left if needed.
      double remaining = -deltaDx;
      double freed = 0;
      for (int j = dividerIdx; j >= 0 && remaining > 0; j--) {
        final avail = math.max(0.0, widths[j] - widget.columns[j].minWidth);
        if (avail <= 0) continue;
        final take = math.min(avail, remaining);
        widths[j] -= take;
        freed += take;
        remaining -= take;
      }
      widths[dividerIdx + 1] += freed;
    }

    double cumulativeX = widget.horizontalPadding;
    for (int i = 0; i <= dividerIdx; i++) {
      cumulativeX += widths[i];
    }

    setState(() {
      _fractions = widths.map((w) => w / totalWidth).toList();
      _draggingDivider = dividerIdx;
      _dragIndicatorX = cumulativeX;
      _dragIndicatorText =
          '${widget.columns[dividerIdx].label}: ${widths[dividerIdx].round()} px';
    });
  }

  void _resetWidths() {
    setState(() {
      _fractions = _normalizedDefaults();
      _draggingDivider = null;
      _dragIndicatorText = '';
    });
  }

  Alignment _alignmentFor(TextAlign align) {
    return switch (align) {
      TextAlign.right => Alignment.centerRight,
      TextAlign.center => Alignment.center,
      _ => Alignment.centerLeft,
    };
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final contentWidth =
            math.max(1.0, constraints.maxWidth - (widget.horizontalPadding * 2));
        final widths = _resolveWidths(contentWidth);

        // Precompute divider x-offsets (between column i and i+1)
        final dividerXs = <double>[];
        double runX = widget.horizontalPadding;
        for (int i = 0; i < widths.length - 1; i++) {
          runX += widths[i];
          dividerXs.add(runX);
        }

        return Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Sticky Header with Resizable Handles
                SizedBox(
                  height: 40,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: Container(
                          color: PosColors.softCream,
                          padding: EdgeInsets.symmetric(
                            horizontal: widget.horizontalPadding,
                          ),
                          alignment: Alignment.centerLeft,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              for (int i = 0; i < widget.columns.length; i++)
                                SizedBox(
                                  width: widths[i],
                                  height: double.infinity,
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      left: i == 0 ? 0 : 12,
                                      right: i == widget.columns.length - 1
                                          ? 0
                                          : 12,
                                    ),
                                    child: Align(
                                      alignment: _alignmentFor(
                                        widget.columns[i].align,
                                      ),
                                      child: Text(
                                        widget.columns[i].label,
                                        textAlign: widget.columns[i].align,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          letterSpacing: 0.4,
                                          color: PosColors.mutedText,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      for (int i = 0; i < dividerXs.length; i++)
                        Positioned(
                          left: dividerXs[i] - 7,
                          top: 0,
                          bottom: 0,
                          width: 14,
                          child: Tooltip(
                            message:
                                'Geser untuk ubah lebar kolom • Klik 2x untuk reset',
                            waitDuration: const Duration(milliseconds: 550),
                            child: MouseRegion(
                              cursor: SystemMouseCursors.resizeColumn,
                              onEnter: (_) =>
                                  setState(() => _hoveredDivider = i),
                              onExit: (_) {
                                if (_hoveredDivider == i) {
                                  setState(() => _hoveredDivider = null);
                                }
                              },
                              child: GestureDetector(
                                key: ValueKey('col_resizer_$i'),
                                behavior: HitTestBehavior.opaque,
                                dragStartBehavior: DragStartBehavior.down,
                                onDoubleTap: _resetWidths,
                                onHorizontalDragStart: (_) {
                                  setState(() {
                                    _draggingDivider = i;
                                    _dragIndicatorX = dividerXs[i];
                                    _dragIndicatorText =
                                        '${widget.columns[i].label}: ${widths[i].round()} px';
                                  });
                                },
                                onHorizontalDragUpdate: (details) =>
                                    _handleDragUpdate(
                                  i,
                                  details.delta.dx,
                                  contentWidth,
                                ),
                                onHorizontalDragEnd: (_) => setState(() {
                                  _draggingDivider = null;
                                  _dragIndicatorText = '';
                                }),
                                onHorizontalDragCancel: () => setState(() {
                                  _draggingDivider = null;
                                  _dragIndicatorText = '';
                                }),
                                child: Center(
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 120),
                                    width: (_hoveredDivider == i ||
                                            _draggingDivider == i)
                                        ? 2.5
                                        : 1,
                                    height: (_hoveredDivider == i ||
                                            _draggingDivider == i)
                                        ? 22
                                        : 16,
                                    decoration: BoxDecoration(
                                      color: (_hoveredDivider == i ||
                                              _draggingDivider == i)
                                          ? PosColors.caramel
                                          : PosColors.border
                                              .withValues(alpha: 0.9),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: PosColors.border),

                // Table Body Rows synced to live column widths
                Expanded(
                  child: ListView.separated(
                    controller: widget.scrollController,
                    padding: EdgeInsets.zero,
                    itemCount: widget.itemCount,
                    separatorBuilder: (_, _) =>
                        const Divider(height: 1, color: PosColors.border),
                    itemBuilder: (context, idx) {
                      final cells = widget.rowCellsBuilder(context, idx);
                      final bg = widget.rowBackgroundBuilder?.call(idx);
                      final row = _ResizableRowHoverSurface(
                        backgroundColor: bg,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: widget.horizontalPadding,
                            vertical: widget.rowVerticalPadding,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              for (int i = 0; i < widget.columns.length; i++)
                                SizedBox(
                                  width: widths[i],
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      left: i == 0 ? 0 : 12,
                                      right: i == widget.columns.length - 1
                                          ? 0
                                          : 12,
                                    ),
                                    child: Align(
                                      alignment:
                                          _alignmentFor(widget.columns[i].align),
                                      child: cells[i],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                      return row;
                    },
                  ),
                ),
              ],
            ),

            // Live Excel-style vertical guide line & width pill during drag
            if (_draggingDivider != null) ...[
              Positioned(
                left: _dragIndicatorX - 0.75,
                top: 0,
                bottom: 0,
                width: 1.5,
                child: IgnorePointer(
                  child: ColoredBox(
                    color: PosColors.caramel.withValues(alpha: 0.45),
                  ),
                ),
              ),
              if (_dragIndicatorText.isNotEmpty)
                Positioned(
                  left: (_dragIndicatorX - 75)
                      .clamp(8.0, math.max(8.0, constraints.maxWidth - 210.0)),
                  top: 44,
                  child: IgnorePointer(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.espresso,
                        borderRadius: BorderRadius.circular(8),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.14),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Text(
                        _dragIndicatorText,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }
}

class _ResizableRowHoverSurface extends StatefulWidget {
  const _ResizableRowHoverSurface({
    required this.child,
    this.backgroundColor,
  });

  final Widget child;
  final Color? backgroundColor;

  @override
  State<_ResizableRowHoverSurface> createState() =>
      _ResizableRowHoverSurfaceState();
}

class _ResizableRowHoverSurfaceState extends State<_ResizableRowHoverSurface> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 110),
        color: _hovered
            ? PosColors.softCream.withValues(alpha: 0.55)
            : (widget.backgroundColor ?? Colors.transparent),
        child: widget.child,
      ),
    );
  }
}
