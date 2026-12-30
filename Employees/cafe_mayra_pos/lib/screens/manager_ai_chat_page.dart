import 'dart:async';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/manager_ai_service.dart';
import '../theme/pos_theme.dart';

class _QuickPromptItem {
  const _QuickPromptItem({
    required this.title,
    required this.subtitle,
    required this.prompt,
    required this.icon,
  });

  final String title;
  final String subtitle;
  final String prompt;
  final IconData icon;
}

class ManagerAiChatPage extends StatefulWidget {
  const ManagerAiChatPage({
    super.key,
    required this.currentUser,
    required this.orders,
    required this.menus,
    required this.inventory,
    required this.users,
    required this.settings,
    this.activeBranchId = '',
    this.backend,
    this.historyStore,
  });

  final AppUser currentUser;
  final List<OrderModel> orders;
  final List<MenuItemModel> menus;
  final List<InventoryItem> inventory;
  final List<AppUser> users;
  final CafeSettings settings;
  final String activeBranchId;
  final ManagerAiChatBackend? backend;
  final ManagerAiHistoryStore? historyStore;

  @override
  State<ManagerAiChatPage> createState() => _ManagerAiChatPageState();
}

class _ManagerAiChatPageState extends State<ManagerAiChatPage> {
  static final DateFormat _shortDateFmt = DateFormat('dd MMM, HH:mm');
  static const List<_QuickPromptItem> _quickPrompts = [
    _QuickPromptItem(
      title: 'Ringkasan Omzet & Laba',
      subtitle: 'Evaluasi performa hari ini, 7 hari & 30 hari',
      prompt:
          'Berikan ringkasan performa omzet, estimasi HPP, laba kotor, dan margin hari ini dibanding 7 hari dan 30 hari terakhir. Berikan 3 saran konkret untuk meningkatkan penjualan.',
      icon: Icons.trending_up_rounded,
    ),
    _QuickPromptItem(
      title: 'Prioritas Restock Stok Kritis',
      subtitle: 'Daftar bahan baku & kemasan habis/menipis',
      prompt:
          'Cek daftar bahan baku dan kemasan yang habis atau menipis saat ini. Urutkan prioritas belanja restock dan sebutkan menu apa yang terdampak.',
      icon: Icons.inventory_2_outlined,
    ),
    _QuickPromptItem(
      title: 'Menu Terlaris vs Sepi',
      subtitle: 'Ide promo bundling & dorong produk lambat',
      prompt:
          'Bandingkan menu paling laris dan paling sepi dalam 30 hari terakhir. Rekomendasikan strategi promo atau bundling yang pas untuk mendongkrak menu yang kurang laku.',
      icon: Icons.local_offer_outlined,
    ),
    _QuickPromptItem(
      title: 'Audit Margin & HPP Menu',
      subtitle: 'Deteksi menu dengan margin terlalu tipis',
      prompt:
          'Analisis daftar menu dengan margin HPP terendah vs tertinggi. Menu mana yang perlu penyesuaian harga jual atau efisiensi resep?',
      icon: Icons.calculate_outlined,
    ),
    _QuickPromptItem(
      title: 'Strategi Repeat Customer',
      subtitle: 'Optimalkan member aplikasi & top spender',
      prompt:
          'Lihat data member aplikasi dan perbandingan order Walk-in vs Aplikasi HP. Buat strategi retensi praktis untuk meningkatkan repeat order minggu ini.',
      icon: Icons.people_outline_rounded,
    ),
    _QuickPromptItem(
      title: 'Briefing Harian Tim Shift',
      subtitle: 'Checklist fokus kasir & barista hari ini',
      prompt:
          'Buatkan poin briefing singkat untuk tim kasir dan barista hari ini berdasarkan kondisi stok, antrean, dan menu unggulan cabang saat ini.',
      icon: Icons.assignment_outlined,
    ),
  ];

  late final ManagerAiChatBackend _backend =
      widget.backend ?? FirebaseManagerAiBackend();
  late final ManagerAiHistoryStore _historyStore =
      widget.historyStore ?? const LocalManagerAiHistoryStore();

  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = SmoothScrollController();
  final List<ManagerAiMessageRecord> _messages = [];
  List<ManagerAiChatThread> _threads = [];
  String? _activeThreadId;
  bool _showHistoryPanel = true;
  bool _mobileStatsExpanded = false;

  late ManagerCafeContextSnapshot _snapshot;
  String _selectedModelId = ManagerAiModelOption.defaultModelId;
  bool _isSending = false;
  StreamSubscription<String>? _activeSub;

  @override
  void initState() {
    super.initState();
    _snapshot = _buildSnapshot();
    _threads = List<ManagerAiChatThread>.from(
      _historyStore.loadThreads(widget.currentUser.uid),
    );
  }

  @override
  void didUpdateWidget(covariant ManagerAiChatPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final userChanged = oldWidget.currentUser.uid != widget.currentUser.uid;
    final branchChanged = oldWidget.activeBranchId != widget.activeBranchId;
    final dataChanged = branchChanged ||
        userChanged ||
        !identical(oldWidget.orders, widget.orders) ||
        !identical(oldWidget.menus, widget.menus) ||
        !identical(oldWidget.inventory, widget.inventory) ||
        !identical(oldWidget.users, widget.users) ||
        oldWidget.settings.namaKafe != widget.settings.namaKafe;
    if (userChanged) {
      _activeSub?.cancel();
      _activeSub = null;
      _backend.resetSession();
      _isSending = false;
      _activeThreadId = null;
      _messages.clear();
      _threads = List<ManagerAiChatThread>.from(
        _historyStore.loadThreads(widget.currentUser.uid),
      );
    }
    if (dataChanged) {
      _snapshot = _buildSnapshot();
      if (branchChanged) {
        _backend.resetSession();
      }
    }
  }

  @override
  void dispose() {
    _activeSub?.cancel();
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  ManagerCafeContextSnapshot _buildSnapshot() {
    return ManagerCafeContextSnapshot.build(
      settings: widget.settings,
      activeBranchId: widget.activeBranchId,
      orders: widget.orders,
      menus: widget.menus,
      inventory: widget.inventory,
      users: widget.users,
      currentUser: widget.currentUser,
    );
  }

  ManagerAiModelOption get _activeModelOption {
    for (final opt in ManagerAiModelOption.options) {
      if (opt.id == _selectedModelId) return opt;
    }
    return ManagerAiModelOption.options.first;
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      );
    });
  }

  void _persistActiveThread() {
    if (_messages.isEmpty) return;
    final now = DateTime.now();
    final firstUserPrompt = _messages
        .firstWhere(
          (m) => m.isUser && m.text.trim().isNotEmpty,
          orElse: () => _messages.first,
        )
        .text;
    final threadId = _activeThreadId ?? 'chat_${now.microsecondsSinceEpoch}';
    _activeThreadId = threadId;

    final existingIdx = _threads.indexWhere((t) => t.threadId == threadId);
    final savedMessages = _messages
        .where((m) => !m.isStreaming)
        .toList(growable: false);
    if (savedMessages.isEmpty) return;

    final updatedThread = existingIdx >= 0
        ? _threads[existingIdx].copyWith(
            branchName: _snapshot.branchName,
            modelId: _selectedModelId,
            messages: savedMessages,
            updatedAt: now,
          )
        : ManagerAiChatThread(
            threadId: threadId,
            title: ManagerAiChatThread.deriveTitle(firstUserPrompt),
            branchName: _snapshot.branchName,
            modelId: _selectedModelId,
            messages: savedMessages,
            createdAt: now,
            updatedAt: now,
          );

    if (existingIdx >= 0) {
      _threads.removeAt(existingIdx);
    }
    _threads.insert(0, updatedThread);
    _historyStore.saveThreads(widget.currentUser.uid, _threads);
  }

  void _selectThread(ManagerAiChatThread thread) {
    if (_isSending) return;
    _activeSub?.cancel();
    _activeSub = null;
    _backend.resetSession();
    setState(() {
      _activeThreadId = thread.threadId;
      _messages
        ..clear()
        ..addAll(thread.messages);
      if (ManagerAiModelOption.options.any((o) => o.id == thread.modelId)) {
        _selectedModelId = thread.modelId;
      }
    });
    _scrollToBottom();
  }

  void _deleteThread(String threadId) {
    if (_isSending && _activeThreadId == threadId) return;
    setState(() {
      _threads.removeWhere((t) => t.threadId == threadId);
      if (_activeThreadId == threadId) {
        _activeThreadId = null;
        _messages.clear();
        _backend.resetSession();
      }
    });
    _historyStore.saveThreads(widget.currentUser.uid, _threads);
  }

  void _clearAllThreads() {
    if (_isSending) return;
    _activeSub?.cancel();
    _activeSub = null;
    _backend.resetSession();
    setState(() {
      _threads.clear();
      _activeThreadId = null;
      _messages.clear();
    });
    _historyStore.clearThreads(widget.currentUser.uid);
  }

  void _startNewChat() {
    _activeSub?.cancel();
    _activeSub = null;
    _backend.resetSession();
    setState(() {
      _isSending = false;
      _activeThreadId = null;
      _messages.clear();
      _snapshot = _buildSnapshot();
    });
  }

  void _refreshContext() {
    _backend.resetSession();
    setState(() {
      _snapshot = _buildSnapshot();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: PosColors.espresso,
        content: Text(
          'Konteks data cabang "${_snapshot.branchName}" diperbarui.',
        ),
      ),
    );
  }

  String _formatThreadTime(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return 'Hari ini, ${DateFormatter.timeOnly(dt)}';
    }
    return _shortDateFmt.format(dt);
  }

  Future<void> _openMobileHistorySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).height * 0.72,
            child: _buildHistoryPanelContent(
              onSelectThread: (thread) {
                Navigator.pop(ctx);
                _selectThread(thread);
              },
              onNewChat: () {
                Navigator.pop(ctx);
                _startNewChat();
              },
              onDeleteThread: (id) {
                _deleteThread(id);
                setSheetState(() {});
              },
              onClearAll: () {
                _clearAllThreads();
                setSheetState(() {});
              },
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _sendPrompt(String rawPrompt) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || _isSending) return;

    _inputCtrl.clear();
    _snapshot = _buildSnapshot();

    final priorHistory = List<ManagerAiMessageRecord>.from(_messages);
    final now = DateTime.now();
    final userMsg = ManagerAiMessageRecord(
      id: 'u_${now.microsecondsSinceEpoch}',
      isUser: true,
      text: prompt,
      createdAt: now,
    );
    final aiMsgId = 'a_${now.microsecondsSinceEpoch + 1}';
    final aiPlaceholder = ManagerAiMessageRecord(
      id: aiMsgId,
      isUser: false,
      text: '',
      createdAt: now,
      isStreaming: true,
      modelLabel: _activeModelOption.label,
    );

    setState(() {
      _isSending = true;
      _messages
        ..add(userMsg)
        ..add(aiPlaceholder);
    });
    _scrollToBottom();

    final buffer = StringBuffer();
    final completer = Completer<void>();

    void finishWithError(Object err) {
      if (!mounted) {
        if (!completer.isCompleted) completer.complete();
        return;
      }
      final idx = _messages.indexWhere((m) => m.id == aiMsgId);
      setState(() {
        _isSending = false;
        if (idx >= 0) {
          _messages[idx] = _messages[idx].copyWith(
            text: err.toString(),
            isStreaming: false,
            isError: true,
            failedPrompt: prompt,
          );
        }
        _persistActiveThread();
      });
      _scrollToBottom();
      if (!completer.isCompleted) completer.complete();
    }

    try {
      final stream = _backend.sendMessageStream(
        prompt: prompt,
        systemInstruction: _snapshot.systemPrompt,
        modelName: _selectedModelId,
        history: priorHistory,
      );
      _activeSub = stream.listen(
        (chunk) {
          buffer.write(chunk);
          if (!mounted) return;
          final idx = _messages.indexWhere((m) => m.id == aiMsgId);
          if (idx >= 0) {
            setState(() {
              _messages[idx] = _messages[idx].copyWith(
                text: buffer.toString(),
                isStreaming: true,
              );
            });
            _scrollToBottom();
          }
        },
        onError: finishWithError,
        onDone: () {
          if (!mounted) {
            if (!completer.isCompleted) completer.complete();
            return;
          }
          final idx = _messages.indexWhere((m) => m.id == aiMsgId);
          final finalText = buffer.toString().trim();
          setState(() {
            _isSending = false;
            if (idx >= 0) {
              _messages[idx] = _messages[idx].copyWith(
                text: finalText.isEmpty
                    ? 'AI tidak mengembalikan teks jawaban. Coba ulangi pertanyaan dengan lebih spesifik.'
                    : finalText,
                isStreaming: false,
                isError: finalText.isEmpty,
                failedPrompt: finalText.isEmpty ? prompt : null,
              );
            }
            _persistActiveThread();
          });
          _scrollToBottom();
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );
    } catch (e) {
      finishWithError(e);
    }

    await completer.future;
  }

  Widget _buildHistoryPanelContent({
    required ValueChanged<ManagerAiChatThread> onSelectThread,
    required VoidCallback onNewChat,
    required ValueChanged<String> onDeleteThread,
    required VoidCallback onClearAll,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 10),
          child: Row(
            children: [
              const Icon(
                Icons.history_rounded,
                size: 18,
                color: PosColors.caramel,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Riwayat Chat (${_threads.length})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.espresso,
                  ),
                ),
              ),
              if (_threads.isNotEmpty)
                Tooltip(
                  message: 'Hapus semua riwayat',
                  child: IconButton(
                    key: const ValueKey('ai_clear_all_history_btn'),
                    visualDensity: VisualDensity.compact,
                    onPressed: _isSending ? null : onClearAll,
                    icon: const Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: PosColors.mutedText,
                    ),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: OutlinedButton.icon(
            onPressed: _isSending ? null : onNewChat,
            style: OutlinedButton.styleFrom(
              foregroundColor: PosColors.espresso,
              backgroundColor: PosColors.softCream,
              side: const BorderSide(color: PosColors.border),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text(
              'Percakapan Baru',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: _threads.isEmpty
              ? const Center(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 28,
                          color: PosColors.mutedText,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Belum ada riwayat chat',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: PosColors.espresso,
                          ),
                        ),
                        SizedBox(height: 3),
                        Text(
                          'Percakapan yang kamu kirim otomatis tersimpan di sini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 11.5,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: _threads.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (_, idx) {
                    final thread = _threads[idx];
                    final isSelected = thread.threadId == _activeThreadId;
                    final userTurnCount =
                        thread.messages.where((m) => m.isUser).length;
                    return Material(
                      color: isSelected ? PosColors.softCream : PosColors.canvas,
                      borderRadius: BorderRadius.circular(12),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('ai_history_item_${thread.threadId}'),
                        onTap: _isSending ? null : () => onSelectThread(thread),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(11, 9, 6, 9),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isSelected
                                  ? PosColors.caramel
                                  : PosColors.border,
                              width: isSelected ? 1.4 : 1,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      thread.title,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: isSelected
                                            ? FontWeight.w800
                                            : FontWeight.w700,
                                        color: PosColors.espresso,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_formatThreadTime(thread.updatedAt)} • $userTurnCount pesan',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: PosColors.mutedText,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                key: ValueKey(
                                  'ai_history_delete_${thread.threadId}',
                                ),
                                tooltip: 'Hapus riwayat ini',
                                visualDensity: VisualDensity.compact,
                                padding: const EdgeInsets.all(4),
                                constraints: const BoxConstraints(
                                  minWidth: 28,
                                  minHeight: 28,
                                ),
                                onPressed: _isSending
                                    ? null
                                    : () => onDeleteThread(thread.threadId),
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                  color: PosColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildKpiTile({
    required String label,
    required String value,
    required String subtitle,
    required IconData icon,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: PosColors.mutedText,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: PosColors.espresso,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: accent,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormattedAiText(String text, {bool isError = false}) {
    final baseColor = isError ? PosColors.danger : PosColors.espresso;
    final lines = text.split('\n');
    final widgets = <Widget>[];

    List<InlineSpan> parseInlineBold(String line, TextStyle style) {
      final spans = <InlineSpan>[];
      final regex = RegExp(r'\*\*(.+?)\*\*');
      int cursor = 0;
      for (final match in regex.allMatches(line)) {
        if (match.start > cursor) {
          spans.add(
            TextSpan(text: line.substring(cursor, match.start), style: style),
          );
        }
        spans.add(
          TextSpan(
            text: match.group(1),
            style: style.copyWith(fontWeight: FontWeight.w700),
          ),
        );
        cursor = match.end;
      }
      if (cursor < line.length) {
        spans.add(TextSpan(text: line.substring(cursor), style: style));
      }
      return spans;
    }

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) {
        widgets.add(const SizedBox(height: 6));
        continue;
      }
      if (trimmed.startsWith('### ') ||
          trimmed.startsWith('## ') ||
          trimmed.startsWith('# ')) {
        final heading = trimmed.replaceFirst(RegExp(r'^#{1,3}\s+'), '');
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 3),
            child: Text(
              heading.replaceAll('**', ''),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: baseColor,
                height: 1.35,
              ),
            ),
          ),
        );
        continue;
      }
      final bulletMatch = RegExp(r'^[-*•]\s+(.*)$').firstMatch(trimmed);
      final bodyStyle = TextStyle(
        fontSize: 13.5,
        height: 1.48,
        color: baseColor,
      );
      if (bulletMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: bodyStyle.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isError ? PosColors.danger : PosColors.caramel,
                  ),
                ),
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children:
                          parseInlineBold(bulletMatch.group(1)!, bodyStyle),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      } else {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Text.rich(
              TextSpan(children: parseInlineBold(trimmed, bodyStyle)),
            ),
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: widgets,
    );
  }

  Widget _buildMobileTopBar() {
    return Container(
      key: const ValueKey('ai_mobile_header'),
      padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: PosColors.border)),
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Riwayat Chat (${_threads.length})',
            child: InkWell(
              key: const ValueKey('ai_toggle_history_btn'),
              borderRadius: BorderRadius.circular(10),
              onTap: _openMobileHistorySheet,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                decoration: BoxDecoration(
                  color: PosColors.softCream,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: PosColors.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 17,
                      color: PosColors.espresso,
                    ),
                    if (_threads.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Text(
                        '${_threads.length}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: PosColors.caramel,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: PopupMenuButton<String>(
              key: const ValueKey('ai_mobile_model_menu'),
              enabled: !_isSending,
              tooltip: 'Pilih model AI',
              onSelected: (val) {
                if (val == _selectedModelId) return;
                _backend.resetSession();
                setState(() => _selectedModelId = val);
              },
              itemBuilder: (_) => ManagerAiModelOption.options
                  .map(
                    (opt) => PopupMenuItem<String>(
                      value: opt.id,
                      child: Row(
                        children: [
                          Icon(
                            opt.id == _selectedModelId
                                ? Icons.check_circle_rounded
                                : Icons.circle_outlined,
                            size: 16,
                            color: opt.id == _selectedModelId
                                ? PosColors.caramel
                                : PosColors.mutedText,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  opt.label,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  opt.subtitle,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome_rounded,
                        size: 15,
                        color: PosColors.caramel,
                      ),
                      SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          'Mayra AI',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: PosColors.espresso,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          '${_activeModelOption.label} • ${_snapshot.branchName}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 14,
                        color: PosColors.mutedText,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('ai_refresh_context_btn'),
            tooltip: 'Sinkron Data Kafe',
            visualDensity: VisualDensity.compact,
            onPressed: _isSending ? null : _refreshContext,
            icon: const Icon(
              Icons.refresh_rounded,
              size: 20,
              color: PosColors.espresso,
            ),
          ),
          IconButton(
            key: const ValueKey('ai_new_chat_btn'),
            tooltip: 'Chat Baru',
            visualDensity: VisualDensity.compact,
            onPressed: _messages.isEmpty ? null : _startNewChat,
            icon: Icon(
              Icons.add_comment_outlined,
              size: 20,
              color: _messages.isEmpty
                  ? PosColors.mutedText.withValues(alpha: 0.4)
                  : PosColors.caramel,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileKpiStrip(int stockIssueCount) {
    final showExpanded = _messages.isEmpty || _mobileStatsExpanded;
    return Container(
      key: const ValueKey('ai_mobile_kpi_strip'),
      decoration: const BoxDecoration(
        color: PosColors.canvas,
        border: Border(bottom: BorderSide(color: PosColors.border)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_messages.isNotEmpty)
            InkWell(
              onTap: () =>
                  setState(() => _mobileStatsExpanded = !_mobileStatsExpanded),
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                child: Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: stockIssueCount > 0
                            ? PosColors.danger
                            : PosColors.sage,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        'Data live: Omzet ${CurrencyFormatter.formatIdr(_snapshot.todayRevenue)} • ${stockIssueCount > 0 ? "$stockIssueCount stok kritis" : "Stok aman"}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ),
                    Icon(
                      _mobileStatsExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 16,
                      color: PosColors.mutedText,
                    ),
                  ],
                ),
              ),
            ),
          if (showExpanded)
            SizedBox(
              height: 66,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                children: [
                  _buildMobileKpiChip(
                    label: 'Omzet Hari Ini',
                    value: CurrencyFormatter.formatIdr(_snapshot.todayRevenue),
                    icon: Icons.payments_outlined,
                    accent: PosColors.caramel,
                  ),
                  const SizedBox(width: 8),
                  _buildMobileKpiChip(
                    label:
                        'Laba 30h (${_snapshot.last30dMarginPercent.toStringAsFixed(0)}%)',
                    value: CurrencyFormatter.formatIdr(_snapshot.last30dProfit),
                    icon: Icons.savings_outlined,
                    accent: PosColors.sage,
                  ),
                  const SizedBox(width: 8),
                  _buildMobileKpiChip(
                    label: 'Stok Kritis',
                    value: stockIssueCount == 0
                        ? 'Aman'
                        : '$stockIssueCount item',
                    icon: Icons.inventory_2_outlined,
                    accent:
                        stockIssueCount > 0 ? PosColors.danger : PosColors.sage,
                  ),
                  const SizedBox(width: 8),
                  _buildMobileKpiChip(
                    label: 'Terlaris (30h)',
                    value: _snapshot.topMenuName,
                    icon: Icons.local_cafe_outlined,
                    accent: PosColors.espresso,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMobileKpiChip({
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 190),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 15, color: accent),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: PosColors.mutedText,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.espresso,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeState({required bool isCompact}) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 14 : 20,
          vertical: isCompact ? 16 : 24,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 780),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: isCompact ? 42 : 54,
                height: isCompact ? 42 : 54,
                decoration: BoxDecoration(
                  color: PosColors.espresso,
                  borderRadius: BorderRadius.circular(isCompact ? 13 : 16),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  color: const Color(0xFFF3D5B5),
                  size: isCompact ? 22 : 28,
                ),
              ),
              SizedBox(height: isCompact ? 10 : 14),
              Text(
                'Halo, ${widget.currentUser.nama}!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isCompact ? 17 : 20,
                  fontWeight: FontWeight.w800,
                  color: PosColors.espresso,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                isCompact
                    ? 'Pilih topik cepat di bawah atau ketik pertanyaan untuk ${_snapshot.branchName}.'
                    : 'Tanyakan apa saja seputar omzet, margin HPP, prioritas restock, atau strategi promo untuk ${_snapshot.branchName}. Mayra AI langsung membaca data live cabang ini.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: isCompact ? 12.5 : 13.5,
                  color: PosColors.mutedText,
                  height: 1.4,
                ),
              ),
              SizedBox(height: isCompact ? 14 : 20),
              LayoutBuilder(
                builder: (context, c) {
                  final cols = c.maxWidth >= 560 ? 2 : 1;
                  final itemWidth =
                      cols == 2 ? (c.maxWidth - 10) / 2 : c.maxWidth;
                  return Wrap(
                    spacing: 10,
                    runSpacing: isCompact ? 8 : 10,
                    children: [
                      for (int i = 0; i < _quickPrompts.length; i++)
                        SizedBox(
                          width: itemWidth,
                          child: Material(
                            color: isCompact ? Colors.white : PosColors.canvas,
                            borderRadius: BorderRadius.circular(13),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              key: ValueKey('ai_quick_prompt_$i'),
                              onTap: _isSending
                                  ? null
                                  : () => _sendPrompt(_quickPrompts[i].prompt),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: isCompact ? 10 : 13,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(13),
                                  border: Border.all(color: PosColors.border),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Container(
                                      width: isCompact ? 30 : 32,
                                      height: isCompact ? 30 : 32,
                                      decoration: BoxDecoration(
                                        color: PosColors.caramel
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(9),
                                      ),
                                      child: Icon(
                                        _quickPrompts[i].icon,
                                        size: isCompact ? 16 : 17,
                                        color: PosColors.caramel,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            _quickPrompts[i].title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: isCompact ? 12.5 : 13,
                                              fontWeight: FontWeight.w700,
                                              color: PosColors.espresso,
                                            ),
                                          ),
                                          const SizedBox(height: 1),
                                          Text(
                                            _quickPrompts[i].subtitle,
                                            maxLines: isCompact ? 1 : 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: PosColors.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      size: 12,
                                      color: PosColors.mutedText,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(ManagerAiMessageRecord msg) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: const BoxDecoration(
              color: PosColors.espresso,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
                bottomLeft: Radius.circular(16),
                bottomRight: Radius.circular(4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  msg.text,
                  style: const TextStyle(
                    fontSize: 13.5,
                    height: 1.45,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormatter.timeOnly(msg.createdAt),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Colors.white.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: msg.isError
                ? PosColors.danger.withValues(alpha: 0.06)
                : PosColors.canvas,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(16),
              topRight: Radius.circular(16),
              bottomRight: Radius.circular(16),
              bottomLeft: Radius.circular(4),
            ),
            border: Border.all(
              color: msg.isError
                  ? PosColors.danger.withValues(alpha: 0.4)
                  : PosColors.border,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: msg.isError
                          ? PosColors.danger
                          : PosColors.caramel,
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(
                      msg.isError
                          ? Icons.error_outline_rounded
                          : Icons.auto_awesome_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    msg.isError ? 'Kendala AI' : 'Mayra AI',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color:
                          msg.isError ? PosColors.danger : PosColors.espresso,
                    ),
                  ),
                  if (!msg.isError && (msg.modelLabel?.isNotEmpty ?? false)) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Text(
                          msg.modelLabel!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                    ),
                  ] else
                    const Spacer(),
                  if (!msg.isError && (msg.modelLabel?.isNotEmpty ?? false))
                    const SizedBox(width: 6),
                  if (!msg.isStreaming && !msg.isError && msg.text.isNotEmpty)
                    Tooltip(
                      message: 'Salin jawaban',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () async {
                          await Clipboard.setData(
                            ClipboardData(text: msg.text),
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Jawaban AI disalin ke clipboard.'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        },
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.copy_rounded,
                            size: 15,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (msg.isStreaming && msg.text.isEmpty)
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: PosColors.caramel,
                      ),
                    ),
                    SizedBox(width: 10),
                    Text(
                      'Menganalisis data kafe...',
                      style: TextStyle(
                        fontSize: 13,
                        color: PosColors.mutedText,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                )
              else
                _buildFormattedAiText(msg.text, isError: msg.isError),
              if (msg.isStreaming && msg.text.isNotEmpty) ...[
                const SizedBox(height: 6),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: PosColors.caramel,
                  ),
                ),
              ],
              if (msg.isError && msg.failedPrompt != null) ...[
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  key: const ValueKey('ai_retry_btn'),
                  onPressed: _isSending
                      ? null
                      : () => _sendPrompt(msg.failedPrompt!),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: PosColors.danger,
                    side: BorderSide(
                      color: PosColors.danger.withValues(alpha: 0.45),
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComposer({required bool isCompact}) {
    if (isCompact) {
      return SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: PosColors.border)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('ai_chat_input'),
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendPrompt(_inputCtrl.text),
                  style: const TextStyle(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Tanya Mayra AI...',
                    hintStyle: const TextStyle(
                      fontSize: 14,
                      color: PosColors.mutedText,
                    ),
                    filled: true,
                    fillColor: PosColors.canvas,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 11,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: PosColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(22),
                      borderSide: const BorderSide(color: PosColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: 44,
                height: 44,
                child: IconButton.filled(
                  key: const ValueKey('ai_chat_send_btn'),
                  tooltip: 'Kirim pesan',
                  onPressed:
                      _isSending ? null : () => _sendPrompt(_inputCtrl.text),
                  style: IconButton.styleFrom(
                    backgroundColor: PosColors.caramel,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor:
                        PosColors.caramel.withValues(alpha: 0.45),
                  ),
                  icon: _isSending
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.arrow_upward_rounded, size: 20),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('ai_chat_input'),
                  controller: _inputCtrl,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _sendPrompt(_inputCtrl.text),
                  decoration: InputDecoration(
                    hintText:
                        'Tanyakan analisis omzet, HPP, stok kritis, atau ide promo...',
                    filled: true,
                    fillColor: PosColors.canvas,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PosColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: PosColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                key: const ValueKey('ai_chat_send_btn'),
                onPressed:
                    _isSending ? null : () => _sendPrompt(_inputCtrl.text),
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.caramel,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(104, 46),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: _isSending
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 17),
                label: Text(_isSending ? 'Proses' : 'Kirim'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Didukung Firebase AI Logic (${_activeModelOption.label}) • Analisis berbasis data live cabang ${_snapshot.branchName}.',
            style: const TextStyle(
              fontSize: 11,
              color: PosColors.mutedText,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stockIssueCount =
        _snapshot.outOfStockCount + _snapshot.lowStockCount;

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final isCompactMobile = outerConstraints.maxWidth < 680;
        if (isCompactMobile) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildMobileTopBar(),
              _buildMobileKpiStrip(stockIssueCount),
              Expanded(
                child: ColoredBox(
                  color: PosColors.canvas,
                  child: _messages.isEmpty
                      ? _buildWelcomeState(isCompact: true)
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.fromLTRB(12, 14, 12, 10),
                          itemCount: _messages.length,
                          itemBuilder: (_, idx) =>
                              _buildMessageBubble(_messages[idx]),
                        ),
                ),
              ),
              _buildComposer(isCompact: true),
            ],
          );
        }

        final isWide = outerConstraints.maxWidth >= 960;
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header Row
              Wrap(
                spacing: 12,
                runSpacing: 10,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 22,
                            color: PosColors.caramel,
                          ),
                          SizedBox(width: 8),
                          Text(
                            'Asisten AI Manager',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: PosColors.espresso,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Firebase AI Logic • Data live ${_snapshot.branchName} (${_snapshot.totalMenusCount} menu, ${_snapshot.registeredCustomerCount} member)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('ai_toggle_history_btn'),
                        onPressed: isWide
                            ? () => setState(
                                  () => _showHistoryPanel = !_showHistoryPanel,
                                )
                            : _openMobileHistorySheet,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosColors.espresso,
                          backgroundColor: (isWide && _showHistoryPanel)
                              ? PosColors.softCream
                              : Colors.white,
                          side: BorderSide(
                            color: (isWide && _showHistoryPanel)
                                ? PosColors.caramel
                                : PosColors.border,
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(Icons.history_rounded, size: 17),
                        label: Text('Riwayat (${_threads.length})'),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            key: const ValueKey('ai_model_dropdown'),
                            value: _selectedModelId,
                            isDense: true,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.espresso,
                            ),
                            items: ManagerAiModelOption.options
                                .map(
                                  (opt) => DropdownMenuItem<String>(
                                    value: opt.id,
                                    child: Text(opt.label),
                                  ),
                                )
                                .toList(),
                            onChanged: _isSending
                                ? null
                                : (val) {
                                    if (val == null ||
                                        val == _selectedModelId) {
                                      return;
                                    }
                                    _backend.resetSession();
                                    setState(() => _selectedModelId = val);
                                  },
                          ),
                        ),
                      ),
                      Tooltip(
                        message: 'Perbarui snapshot data kafe',
                        child: OutlinedButton.icon(
                          key: const ValueKey('ai_refresh_context_btn'),
                          onPressed: _isSending ? null : _refreshContext,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosColors.espresso,
                            backgroundColor: Colors.white,
                            side: const BorderSide(color: PosColors.border),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                          ),
                          icon: const Icon(Icons.refresh_rounded, size: 17),
                          label: const Text('Sinkron Data'),
                        ),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('ai_new_chat_btn'),
                        onPressed: _messages.isEmpty ? null : _startNewChat,
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.espresso,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 13,
                            vertical: 10,
                          ),
                        ),
                        icon: const Icon(Icons.add_comment_outlined, size: 17),
                        label: const Text('Chat Baru'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Live KPI Strip
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 980 ? 4 : 2;
                  final tileW =
                      (constraints.maxWidth - (cols - 1) * 10) / cols;
                  return Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: tileW,
                        child: _buildKpiTile(
                          label: 'Omzet Hari Ini',
                          value: CurrencyFormatter.formatIdr(
                            _snapshot.todayRevenue,
                          ),
                          subtitle:
                              '${_snapshot.todayOrdersCount} transaksi lunas',
                          icon: Icons.payments_outlined,
                          accent: PosColors.caramel,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: _buildKpiTile(
                          label: 'Laba Kotor (30 Hari)',
                          value: CurrencyFormatter.formatIdr(
                            _snapshot.last30dProfit,
                          ),
                          subtitle:
                              'Margin ${_snapshot.last30dMarginPercent.toStringAsFixed(1)}%',
                          icon: Icons.savings_outlined,
                          accent: PosColors.sage,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: _buildKpiTile(
                          label: 'Stok Perlu Perhatian',
                          value: '$stockIssueCount item',
                          subtitle: stockIssueCount == 0
                              ? 'Semua stok aman'
                              : '${_snapshot.outOfStockCount} habis • ${_snapshot.lowStockCount} menipis',
                          icon: Icons.inventory_2_outlined,
                          accent: stockIssueCount > 0
                              ? PosColors.danger
                              : PosColors.sage,
                        ),
                      ),
                      SizedBox(
                        width: tileW,
                        child: _buildKpiTile(
                          label: 'Menu Terlaris (30 Hari)',
                          value: _snapshot.topMenuName,
                          subtitle: _snapshot.topMenuQty > 0
                              ? '${_snapshot.topMenuQty}x terjual'
                              : 'Belum ada penjualan',
                          icon: Icons.local_cafe_outlined,
                          accent: PosColors.espresso,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),

              // Main Workspace: Optional Desktop History Panel + Unified Chat Card
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isWide && _showHistoryPanel) ...[
                      SizedBox(
                        width: 268,
                        child: Container(
                          key: const ValueKey('ai_history_sidebar'),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: _buildHistoryPanelContent(
                            onSelectThread: _selectThread,
                            onNewChat: _startNewChat,
                            onDeleteThread: _deleteThread,
                            onClearAll: _clearAllThreads,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                    ],
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: PosColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _messages.isEmpty
                                  ? _buildWelcomeState(isCompact: false)
                                  : ListView.builder(
                                      controller: _scrollCtrl,
                                      padding: const EdgeInsets.fromLTRB(
                                        18,
                                        18,
                                        18,
                                        12,
                                      ),
                                      itemCount: _messages.length,
                                      itemBuilder: (_, idx) =>
                                          _buildMessageBubble(_messages[idx]),
                                    ),
                            ),
                            const Divider(height: 1, color: PosColors.border),
                            _buildComposer(isCompact: false),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
