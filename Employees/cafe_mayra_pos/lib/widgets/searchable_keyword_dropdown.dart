import 'dart:math' as math;
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../theme/pos_theme.dart';
import 'pos_action_button.dart';

class SearchableKeywordOption<T> {
  const SearchableKeywordOption({
    required this.value,
    required this.label,
    this.subtitle,
    this.keywords = const [],
    this.isPlaceholder = false,
  });

  final T value;
  final String label;
  final String? subtitle;
  final List<String> keywords;
  final bool isPlaceholder;
}

/// Searchable keyword dropdown selector supporting prefix-first matching:
/// typing `"be"` surfaces items starting with `"be"` (e.g. `Beans ...`) first,
/// followed by word-prefix matches, and gracefully falls back to contains if
/// no prefix matches exist.
class SearchableKeywordDropdown<T> extends StatefulWidget {
  const SearchableKeywordDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.decoration,
    this.hintText = 'Ketik kata kunci...',
    this.emptyText = 'Tidak ada pilihan yang cocok.',
    this.maxOptionsHeight = 230,
    this.enabled = true,
  });

  final T? value;
  final List<SearchableKeywordOption<T>> options;
  final ValueChanged<T?> onChanged;
  final InputDecoration? decoration;
  final String hintText;
  final String emptyText;
  final double maxOptionsHeight;
  final bool enabled;

  @override
  State<SearchableKeywordDropdown<T>> createState() =>
      _SearchableKeywordDropdownState<T>();
}

class _SearchableKeywordDropdownState<T>
    extends State<SearchableKeywordDropdown<T>> {
  final GlobalKey _fieldKey = GlobalKey();
  late final TextEditingController _controller;
  late final FocusNode _focusNode;
  bool _isTypingQuery = false;
  bool _openUp = false;

  void _updateOpenDirection() {
    final ctx = _fieldKey.currentContext;
    if (ctx == null) return;
    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return;
    final media = MediaQuery.maybeOf(ctx);
    if (media == null) return;
    final screenHeight = media.size.height - media.viewInsets.bottom;
    final offset = renderObj.localToGlobal(Offset.zero);
    final spaceAbove = offset.dy - media.padding.top;
    final spaceBelow = screenHeight - (offset.dy + renderObj.size.height);
    final desired = math.min(widget.maxOptionsHeight, 200.0);
    final nextOpenUp = spaceBelow < desired && spaceAbove > spaceBelow;
    if (nextOpenUp != _openUp && mounted) {
      setState(() => _openUp = nextOpenUp);
    }
  }

  SearchableKeywordOption<T>? get _selectedOption {
    for (final opt in widget.options) {
      if (opt.value == widget.value) return opt;
    }
    return null;
  }

  String get _selectedLabel => _selectedOption?.label ?? '';

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _selectedLabel);
    _focusNode = FocusNode();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void didUpdateWidget(covariant SearchableKeywordDropdown<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    final nextLabel = _selectedLabel;
    if (!_focusNode.hasFocus && _controller.text != nextLabel) {
      _controller.text = nextLabel;
    } else if (oldWidget.value != widget.value && _controller.text != nextLabel) {
      _isTypingQuery = false;
      _controller.text = nextLabel;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus) {
      _updateOpenDirection();
      _isTypingQuery = false;
      final text = _controller.text;
      if (text.isNotEmpty) {
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: text.length,
        );
      }
      // Trigger RawAutocomplete options overlay on focus even if text matches selection.
      _controller.value = _controller.value.copyWith();
    } else {
      _isTypingQuery = false;
      final expected = _selectedLabel;
      if (_controller.text != expected) {
        _controller.text = expected;
      }
    }
  }

  static final RegExp _wordSplitRe = RegExp(r'[\s\-_/().,•]+');

  List<SearchableKeywordOption<T>> _filterOptions(String rawText) {
    if (widget.options.isEmpty) return const [];
    final q = rawText.trim().toLowerCase();
    // Show full list when query is empty or still equals the already-selected label.
    if (q.isEmpty || (!_isTypingQuery && q == _selectedLabel.trim().toLowerCase())) {
      return widget.options;
    }

    final exactPrefix = <SearchableKeywordOption<T>>[];
    final wordPrefix = <SearchableKeywordOption<T>>[];
    final containsMatch = <SearchableKeywordOption<T>>[];

    for (final opt in widget.options) {
      final lowerLabel = opt.label.toLowerCase();
      final lowerSub = (opt.subtitle ?? '').toLowerCase();
      final lowerKeys = opt.keywords.map((k) => k.toLowerCase()).toList();

      if (lowerLabel.startsWith(q) || lowerKeys.any((k) => k.startsWith(q))) {
        exactPrefix.add(opt);
        continue;
      }

      final words = <String>[
        ...lowerLabel.split(_wordSplitRe),
        ...lowerSub.split(_wordSplitRe),
        for (final k in lowerKeys) ...k.split(_wordSplitRe),
      ];
      if (words.any((w) => w.isNotEmpty && w.startsWith(q))) {
        wordPrefix.add(opt);
        continue;
      }

      if (lowerLabel.contains(q) ||
          lowerSub.contains(q) ||
          lowerKeys.any((k) => k.contains(q))) {
        containsMatch.add(opt);
      }
    }

    if (exactPrefix.isNotEmpty || wordPrefix.isNotEmpty) {
      return [...exactPrefix, ...wordPrefix];
    }
    return containsMatch;
  }

  Widget _buildHighlightedLabel(
    String text,
    String query, {
    required bool isSelected,
    required bool isPlaceholder,
  }) {
    final baseStyle = TextStyle(
      fontSize: 13.5,
      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      color: isPlaceholder
          ? PosColors.mutedText
          : (isSelected ? PosColors.caramel : PosColors.espresso),
    );
    final q = query.trim().toLowerCase();
    if (!_isTypingQuery || q.isEmpty) {
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: baseStyle);
    }
    final lower = text.toLowerCase();
    final matchIdx = lower.indexOf(q);
    if (matchIdx < 0) {
      return Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: baseStyle);
    }
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(
        style: baseStyle,
        children: [
          if (matchIdx > 0) TextSpan(text: text.substring(0, matchIdx)),
          TextSpan(
            text: text.substring(matchIdx, matchIdx + q.length),
            style: baseStyle.copyWith(
              color: PosColors.caramel,
              fontWeight: FontWeight.w800,
              backgroundColor: PosColors.sidebarActive,
            ),
          ),
          if (matchIdx + q.length < text.length)
            TextSpan(text: text.substring(matchIdx + q.length)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final baseDec = widget.decoration ?? const InputDecoration();
    final hasEmptyOption = widget.options.any((o) => o.isPlaceholder);
    final showClear = widget.enabled &&
        hasEmptyOption &&
        _selectedOption != null &&
        !_selectedOption!.isPlaceholder;

    return RawAutocomplete<SearchableKeywordOption<T>>(
      textEditingController: _controller,
      focusNode: _focusNode,
      optionsViewOpenDirection: _openUp
          ? OptionsViewOpenDirection.up
          : OptionsViewOpenDirection.down,
      displayStringForOption: (opt) => opt.label,
      optionsBuilder: (textEditingValue) =>
          _filterOptions(textEditingValue.text),
      onSelected: (opt) {
        _isTypingQuery = false;
        _controller.text = opt.label;
        widget.onChanged(opt.value);
        _focusNode.unfocus();
      },
      fieldViewBuilder: (
        context,
        controller,
        focusNode,
        onFieldSubmitted,
      ) {
        final isPlaceholderSelected =
            _selectedOption?.isPlaceholder == true && !_isTypingQuery;
        return TextField(
          key: _fieldKey,
          controller: controller,
          focusNode: focusNode,
          enabled: widget.enabled,
          inputFormatters: InputValidators.maxLength(80),
          style: TextStyle(
            fontSize: 13.5,
            color: isPlaceholderSelected
                ? PosColors.mutedText
                : PosColors.espresso,
          ),
          onTap: () {
            if (!widget.enabled) return;
            _updateOpenDirection();
            _isTypingQuery = false;
            if (controller.text.isNotEmpty) {
              controller.selection = TextSelection(
                baseOffset: 0,
                extentOffset: controller.text.length,
              );
            }
            controller.value = controller.value.copyWith();
          },
          onChanged: (val) {
            setState(() => _isTypingQuery = true);
          },
          onSubmitted: (_) => onFieldSubmitted(),
          decoration: baseDec.copyWith(
            hintText: baseDec.hintText ?? widget.hintText,
            suffixIconConstraints: const BoxConstraints(
              minWidth: 36,
              minHeight: 36,
            ),
            suffixIcon: Padding(
              padding: const EdgeInsets.only(right: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (showClear) ...[
                    PosIconActionButton.clear(
                      tooltip: 'Kosongkan pilihan',
                      onPressed: () {
                        final placeholder =
                            widget.options.firstWhere((o) => o.isPlaceholder);
                        _isTypingQuery = false;
                        controller.text = placeholder.label;
                        widget.onChanged(placeholder.value);
                        focusNode.unfocus();
                      },
                    ),
                    Container(
                      width: 1,
                      height: 16,
                      margin: const EdgeInsets.symmetric(horizontal: 5),
                      color: PosColors.border,
                    ),
                  ],
                  Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: !widget.enabled
                          ? null
                          : () {
                              if (focusNode.hasFocus) {
                                focusNode.unfocus();
                              } else {
                                _updateOpenDirection();
                                _isTypingQuery = false;
                                focusNode.requestFocus();
                                controller.value = controller.value.copyWith();
                              }
                            },
                      child: const SizedBox(
                        width: 26,
                        height: 26,
                        child: Center(
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 19,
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
        );
      },
      optionsViewBuilder: (context, onSelected, options) {
        final opts = options.toList();
        final renderObj = _fieldKey.currentContext?.findRenderObject();
        final fieldWidth = (renderObj is RenderBox && renderObj.hasSize)
            ? renderObj.size.width
            : 260.0;
        double effectiveMaxHeight = widget.maxOptionsHeight;
        final media = MediaQuery.maybeOf(context);
        if (media != null && renderObj is RenderBox && renderObj.hasSize) {
          final offset = renderObj.localToGlobal(Offset.zero);
          final screenHeight = media.size.height - media.viewInsets.bottom;
          final available = _openUp
              ? (offset.dy - media.padding.top - 16.0)
              : (screenHeight - (offset.dy + renderObj.size.height) - 16.0);
          if (available > 80.0) {
            effectiveMaxHeight = math.min(widget.maxOptionsHeight, available);
          }
        }
        return Align(
          alignment: _openUp ? Alignment.bottomLeft : Alignment.topLeft,
          child: Padding(
            padding: _openUp
                ? const EdgeInsets.only(bottom: 4)
                : const EdgeInsets.only(top: 4),
            child: Material(
              elevation: 6,
              color: Colors.white,
              clipBehavior: Clip.antiAlias,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: const BorderSide(color: PosColors.border),
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: effectiveMaxHeight,
                  minWidth: fieldWidth,
                  maxWidth: fieldWidth,
                ),
              child: opts.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        widget.emptyText,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PosColors.mutedText,
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      shrinkWrap: true,
                      itemCount: opts.length,
                      itemBuilder: (context, index) {
                        final opt = opts[index];
                        final isSelected = opt.value == widget.value;
                        final highlighted =
                            AutocompleteHighlightedOption.of(context) == index;
                        return InkWell(
                          onTap: () => onSelected(opt),
                          child: Container(
                            color: highlighted
                                ? PosColors.softCream
                                : (isSelected
                                    ? PosColors.sidebarActive
                                    : Colors.transparent),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      _buildHighlightedLabel(
                                        opt.label,
                                        _controller.text,
                                        isSelected: isSelected,
                                        isPlaceholder: opt.isPlaceholder,
                                      ),
                                      if (opt.subtitle != null &&
                                          opt.subtitle!.isNotEmpty)
                                        Text(
                                          opt.subtitle!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 11,
                                            color: PosColors.mutedText,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                if (isSelected)
                                  const Padding(
                                    padding: EdgeInsets.only(left: 8),
                                    child: Icon(
                                      Icons.check_rounded,
                                      size: 16,
                                      color: PosColors.caramel,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
              ),
            ),
          ),
        );
      },
    );
  }
}
