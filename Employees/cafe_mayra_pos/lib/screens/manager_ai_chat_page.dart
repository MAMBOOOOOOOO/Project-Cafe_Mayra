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
    required this.prompt,
    required this.icon,
  });

  final String title;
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
      title: 'Ringkasan omzet & laba',
      prompt:
          'Berikan ringkasan performa omzet, estimasi HPP, laba kotor, dan margin hari ini dibanding 7 hari dan 30 hari terakhir. Berikan 3 saran konkret untuk meningkatkan penjualan.',
      icon: Icons.trending_up_rounded,
    ),
    _QuickPromptItem(
      title: 'Prioritas restock kritis',
      prompt:
          'Cek daftar bahan baku dan kemasan yang habis atau menipis saat ini. Urutkan prioritas belanja restock dan sebutkan menu apa yang terdampak.',
      icon: Icons.inventory_2_outlined,
    ),
    _QuickPromptItem(
      title: 'Ide promo menu sepi',
      prompt:
          'Bandingkan menu paling laris dan paling sepi dalam 30 hari terakhir. Rekomendasikan strategi promo atau bundling yang pas untuk mendongkrak menu yang kurang laku.',
      icon: Icons.local_offer_outlined,
    ),
    _QuickPromptItem(
      title: 'Audit margin & HPP',
      prompt:
          'Analisis daftar menu dengan margin HPP terendah vs tertinggi. Menu mana yang perlu penyesuaian harga jual atau efisiensi resep?',
      icon: Icons.calculate_outlined,
    ),
    _QuickPromptItem(
      title: 'Strategi repeat order',
      prompt:
          'Lihat data member aplikasi dan perbandingan order Walk-in vs Aplikasi HP. Buat strategi retensi praktis untuk meningkatkan repeat order minggu ini.',
      icon: Icons.people_outline_rounded,
    ),
    _QuickPromptItem(
      title: 'Briefing shift hari ini',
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
  bool _showLiveDataBar = false;
  List<String> _typingSuggestions = const [];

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
    _inputCtrl.addListener(_onInputChanged);
  }

  void _onInputChanged() {
    final next = _isSending
        ? const <String>[]
        : ManagerAiSuggestionHelper.typingSuggestions(
            _inputCtrl.text,
            _snapshot,
          );
    if (_listEquals(next, _typingSuggestions) &&
        _inputCtrl.text.isNotEmpty) {
      setState(() {});
      return;
    }
    setState(() => _typingSuggestions = next);
  }

  bool _listEquals(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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
    _inputCtrl.removeListener(_onInputChanged);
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
      _typingSuggestions = const [];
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
      _typingSuggestions = const [];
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
            followUpSuggestions: const [],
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
          final parsed = ManagerAiSuggestionHelper.parseResponse(
            buffer.toString(),
          );
          final idx = _messages.indexWhere((m) => m.id == aiMsgId);
          if (idx >= 0) {
            setState(() {
              _messages[idx] = _messages[idx].copyWith(
                text: parsed.body,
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
          final parsed = ManagerAiSuggestionHelper.parseResponse(
            buffer.toString(),
          );
          final finalText = parsed.body.trim();
          final followUps = finalText.isEmpty
              ? const <String>[]
              : (parsed.suggestions.isNotEmpty
                  ? parsed.suggestions
                  : ManagerAiSuggestionHelper.fallbackFollowUps(
                      lastResponse: finalText,
                      snapshot: _snapshot,
                    ));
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
                followUpSuggestions: followUps,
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
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            icon: const Icon(Icons.edit_outlined, size: 16),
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
                          'Percakapan otomatis tersimpan di sini.',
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
                      color: isSelected ? PosColors.softCream : Colors.transparent,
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
                                  : Colors.transparent,
                              width: isSelected ? 1.3 : 1,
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
                                            : FontWeight.w600,
                                        color: PosColors.espresso,
                                        height: 1.25,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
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

  Widget _buildGeminiTopBar({
    required bool isWide,
    required bool isCompactMobile,
    required int stockIssueCount,
  }) {
    return Container(
      key: isCompactMobile ? const ValueKey('ai_mobile_header') : null,
      padding: EdgeInsets.symmetric(
        horizontal: isCompactMobile ? 10 : 18,
        vertical: isCompactMobile ? 8 : 10,
      ),
      decoration: const BoxDecoration(
        color: PosColors.canvas,
        border: Border(bottom: BorderSide(color: PosColors.border)),
      ),
      child: Row(
        children: [
          Tooltip(
            message: 'Riwayat Chat (${_threads.length})',
            child: InkWell(
              key: const ValueKey('ai_toggle_history_btn'),
              borderRadius: BorderRadius.circular(999),
              onTap: isWide
                  ? () => setState(() => _showHistoryPanel = !_showHistoryPanel)
                  : _openMobileHistorySheet,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isCompactMobile ? 10 : 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: (isWide && _showHistoryPanel)
                      ? PosColors.softCream
                      : Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: (isWide && _showHistoryPanel)
                        ? PosColors.caramel
                        : PosColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.history_rounded,
                      size: 17,
                      color: PosColors.espresso,
                    ),
                    if (!isCompactMobile || _threads.isNotEmpty) ...[
                      const SizedBox(width: 5),
                      Text(
                        isCompactMobile
                            ? '${_threads.length}'
                            : 'Riwayat (${_threads.length})',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PosColors.espresso,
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
            child: Row(
              children: [
                const Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: PosColors.caramel,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    isCompactMobile ? 'Mayra AI' : 'Asisten AI Manager',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isCompactMobile ? 15.5 : 16.5,
                      fontWeight: FontWeight.w800,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
              ],
            ),
          ),
          InkWell(
            key: const ValueKey('ai_toggle_live_kpi_btn'),
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() => _showLiveDataBar = !_showLiveDataBar),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _showLiveDataBar ? PosColors.softCream : Colors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: _showLiveDataBar ? PosColors.caramel : PosColors.border,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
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
                  const SizedBox(width: 6),
                  Text(
                    isCompactMobile ? 'Data' : 'Data Live',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PosColors.espresso,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _showLiveDataBar
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 15,
                    color: PosColors.mutedText,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          Tooltip(
            message: 'Chat Baru',
            child: IconButton(
              key: const ValueKey('ai_new_chat_btn'),
              visualDensity: VisualDensity.compact,
              onPressed: _messages.isEmpty ? null : _startNewChat,
              icon: Icon(
                Icons.edit_square,
                size: 19,
                color: _messages.isEmpty
                    ? PosColors.mutedText.withValues(alpha: 0.4)
                    : PosColors.espresso,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCollapsibleKpiStrip(int stockIssueCount) {
    return AnimatedCrossFade(
      duration: const Duration(milliseconds: 200),
      crossFadeState: _showLiveDataBar
          ? CrossFadeState.showFirst
          : CrossFadeState.showSecond,
      firstChild: Container(
        key: const ValueKey('ai_live_kpi_strip'),
        width: double.infinity,
        decoration: const BoxDecoration(
          color: PosColors.softCream,
          border: Border(bottom: BorderSide(color: PosColors.border)),
        ),
        child: SizedBox(
          height: 66,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            children: [
              _buildKpiChip(
                label: 'Omzet Hari Ini',
                value: CurrencyFormatter.formatIdr(_snapshot.todayRevenue),
                icon: Icons.payments_outlined,
                accent: PosColors.caramel,
              ),
              const SizedBox(width: 8),
              _buildKpiChip(
                label:
                    'Laba 30h (${_snapshot.last30dMarginPercent.toStringAsFixed(0)}%)',
                value: CurrencyFormatter.formatIdr(_snapshot.last30dProfit),
                icon: Icons.savings_outlined,
                accent: PosColors.sage,
              ),
              const SizedBox(width: 8),
              _buildKpiChip(
                label: 'Stok Kritis',
                value:
                    stockIssueCount == 0 ? 'Aman' : '$stockIssueCount item',
                icon: Icons.inventory_2_outlined,
                accent:
                    stockIssueCount > 0 ? PosColors.danger : PosColors.sage,
              ),
              const SizedBox(width: 8),
              _buildKpiChip(
                label: 'Terlaris (30h)',
                value: _snapshot.topMenuName,
                icon: Icons.local_cafe_outlined,
                accent: PosColors.espresso,
              ),
            ],
          ),
        ),
      ),
      secondChild: const SizedBox.shrink(),
    );
  }

  Widget _buildKpiChip({
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 210),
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
            padding: const EdgeInsets.only(top: 8, bottom: 3),
            child: Text(
              heading.replaceAll('**', ''),
              style: TextStyle(
                fontSize: 14.5,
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
        fontSize: 14,
        height: 1.55,
        color: baseColor,
      );
      if (bulletMatch != null) {
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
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
            padding: const EdgeInsets.only(bottom: 4),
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

  Widget _buildGeminiWelcome({required bool isCompact}) {
    final stockIssueCount =
        _snapshot.outOfStockCount + _snapshot.lowStockCount;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.symmetric(
          horizontal: isCompact ? 16 : 28,
          vertical: isCompact ? 18 : 28,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.auto_awesome_rounded,
                    size: 22,
                    color: PosColors.caramel,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Halo, ${widget.currentUser.nama}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: isCompact ? 17 : 20,
                        fontWeight: FontWeight.w700,
                        color: PosColors.caramel,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Apa yang ingin kita analisis hari ini?',
                style: TextStyle(
                  fontSize: isCompact ? 24 : 30,
                  fontWeight: FontWeight.w800,
                  color: PosColors.espresso,
                  height: 1.18,
                  letterSpacing: -0.4,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Terhubung ke data live ${_snapshot.branchName} • Omzet hari ini ${CurrencyFormatter.formatIdr(_snapshot.todayRevenue)} • ${stockIssueCount > 0 ? "$stockIssueCount stok perlu perhatian" : "Semua stok aman"}.',
                style: const TextStyle(
                  fontSize: 13,
                  color: PosColors.mutedText,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 22),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (int i = 0; i < _quickPrompts.length; i++)
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('ai_quick_prompt_$i'),
                        onTap: _isSending
                            ? null
                            : () => _sendPrompt(_quickPrompts[i].prompt),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _quickPrompts[i].icon,
                                size: 16,
                                color: PosColors.caramel,
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  _quickPrompts[i].title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.espresso,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMessageItem(
    ManagerAiMessageRecord msg, {
    required bool isLatestAi,
  }) {
    if (msg.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Container(
            margin: const EdgeInsets.only(bottom: 18),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
            decoration: BoxDecoration(
              color: PosColors.softCream,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(20),
                topRight: Radius.circular(20),
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(6),
              ),
              border: Border.all(color: PosColors.border),
            ),
            child: Text(
              msg.text,
              style: const TextStyle(
                fontSize: 14,
                height: 1.48,
                fontWeight: FontWeight.w500,
                color: PosColors.espresso,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: msg.isError
                  ? PosColors.danger.withValues(alpha: 0.14)
                  : PosColors.caramel.withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: Icon(
              msg.isError
                  ? Icons.error_outline_rounded
                  : Icons.auto_awesome_rounded,
              size: 16,
              color: msg.isError ? PosColors.danger : PosColors.caramel,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (msg.isError)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: PosColors.danger.withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: PosColors.danger.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Kendala AI',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            color: PosColors.danger,
                          ),
                        ),
                        const SizedBox(height: 6),
                        _buildFormattedAiText(msg.text, isError: true),
                        if (msg.failedPrompt != null) ...[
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
                  )
                else if (msg.isStreaming && msg.text.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Row(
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
                            fontSize: 13.5,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  _buildFormattedAiText(msg.text),
                  if (msg.isStreaming) ...[
                    const SizedBox(height: 8),
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: PosColors.caramel,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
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
                                  content: Text(
                                    'Jawaban AI disalin ke clipboard.',
                                  ),
                                  duration: Duration(seconds: 2),
                                ),
                              );
                            },
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 4,
                              ),
                              child: Icon(
                                Icons.copy_rounded,
                                size: 15,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ),
                        ),
                        if (msg.modelLabel?.isNotEmpty ?? false) ...[
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              msg.modelLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: PosColors.mutedText,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (isLatestAi && msg.followUpSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text(
                        'Saran lanjutan',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.mutedText,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (int i = 0;
                              i < msg.followUpSuggestions.length;
                              i++)
                            Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              clipBehavior: Clip.antiAlias,
                              child: InkWell(
                                key: ValueKey('ai_followup_chip_$i'),
                                onTap: _isSending
                                    ? null
                                    : () => _sendPrompt(
                                          msg.followUpSuggestions[i],
                                        ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(color: PosColors.border),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.subdirectory_arrow_right_rounded,
                                        size: 14,
                                        color: PosColors.caramel,
                                      ),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          msg.followUpSuggestions[i],
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: PosColors.espresso,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGeminiPillComposer({required bool isCompact}) {
    final hasText = _inputCtrl.text.trim().isNotEmpty;
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              isCompact ? 10 : 20,
              6,
              isCompact ? 10 : 20,
              isCompact ? 10 : 16,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Inline next-word / sentence autocomplete chips while typing
                if (_typingSuggestions.isNotEmpty) ...[
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _typingSuggestions.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 6),
                      itemBuilder: (_, idx) {
                        final suggestion = _typingSuggestions[idx];
                        return Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(999),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: ValueKey('ai_typing_suggestion_$idx'),
                            onTap: () => _sendPrompt(suggestion),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: PosColors.caramel
                                      .withValues(alpha: 0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.auto_awesome_outlined,
                                    size: 13,
                                    color: PosColors.caramel,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    suggestion,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: PosColors.espresso,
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
                  const SizedBox(height: 8),
                ],

                // Gemini-inspired Floating Pill Bar: [ + ]  Input...  [Otomatis v] [ ^ ]
                Container(
                  key: const ValueKey('ai_gemini_composer_pill'),
                  padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: PosColors.border, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: PosColors.espresso.withValues(alpha: 0.08),
                        blurRadius: 18,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // Left "+" Quick Actions Menu (like Gemini's "+" button)
                      PopupMenuButton<String>(
                        key: const ValueKey('ai_composer_plus_menu'),
                        tooltip: 'Opsi cepat',
                        enabled: !_isSending,
                        onSelected: (action) {
                          switch (action) {
                            case 'new':
                              _startNewChat();
                            case 'sync':
                              _refreshContext();
                            case 'kpi':
                              setState(
                                () => _showLiveDataBar = !_showLiveDataBar,
                              );
                          }
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(
                            value: 'new',
                            child: Row(
                              children: [
                                Icon(Icons.add_comment_outlined, size: 17),
                                SizedBox(width: 8),
                                Text('Percakapan Baru'),
                              ],
                            ),
                          ),
                          const PopupMenuItem(
                            value: 'sync',
                            child: Row(
                              children: [
                                Icon(Icons.refresh_rounded, size: 17),
                                SizedBox(width: 8),
                                Text('Sinkron Data Kafe'),
                              ],
                            ),
                          ),
                          PopupMenuItem(
                            value: 'kpi',
                            child: Row(
                              children: [
                                const Icon(Icons.insights_rounded, size: 17),
                                const SizedBox(width: 8),
                                Text(
                                  _showLiveDataBar
                                      ? 'Sembunyikan Data Live'
                                      : 'Tampilkan Data Live',
                                ),
                              ],
                            ),
                          ),
                        ],
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: PosColors.canvas,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.add_rounded,
                            size: 21,
                            color: PosColors.espresso,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('ai_chat_input'),
                          controller: _inputCtrl,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendPrompt(_inputCtrl.text),
                          style: const TextStyle(
                            fontSize: 14,
                            color: PosColors.espresso,
                          ),
                          decoration: const InputDecoration(
                            hintText: 'Tanya Mayra AI...',
                            hintStyle: TextStyle(
                              fontSize: 14,
                              color: PosColors.mutedText,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Inline Model Selector Pill (like Gemini's "Otomatis v")
                      PopupMenuButton<String>(
                        key: const ValueKey('ai_model_dropdown'),
                        enabled: !_isSending,
                        tooltip: 'Pilih mode model AI',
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
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            '${opt.shortLabel} (${opt.label})',
                                            style: const TextStyle(
                                              fontSize: 12.5,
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
                        child: Container(
                          height: 38,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            color: PosColors.canvas,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _activeModelOption.shortLabel,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                              const SizedBox(width: 2),
                              const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                size: 16,
                                color: PosColors.mutedText,
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      // Circular Send Button (like Gemini's circular up-arrow)
                      SizedBox(
                        width: 38,
                        height: 38,
                        child: IconButton.filled(
                          key: const ValueKey('ai_chat_send_btn'),
                          tooltip: 'Kirim',
                          onPressed: _isSending || !hasText
                              ? null
                              : () => _sendPrompt(_inputCtrl.text),
                          style: IconButton.styleFrom(
                            backgroundColor: PosColors.espresso,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor:
                                PosColors.border.withValues(alpha: 0.7),
                            disabledForegroundColor: PosColors.mutedText,
                            padding: EdgeInsets.zero,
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
                              : const Icon(
                                  Icons.arrow_upward_rounded,
                                  size: 19,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!isCompact) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Mayra AI (${_activeModelOption.label}) dapat menganalisis data live ${_snapshot.branchName}. Selalu verifikasi keputusan keuangan penting.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 11,
                      color: PosColors.mutedText,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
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
        final isWide = outerConstraints.maxWidth >= 960;

        int latestAiIndex = -1;
        for (int i = _messages.length - 1; i >= 0; i--) {
          if (!_messages[i].isUser && !_messages[i].isError) {
            latestAiIndex = i;
            break;
          }
        }

        final mainChatColumn = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildGeminiTopBar(
              isWide: isWide,
              isCompactMobile: isCompactMobile,
              stockIssueCount: stockIssueCount,
            ),
            _buildCollapsibleKpiStrip(stockIssueCount),
            Expanded(
              child: _messages.isEmpty
                  ? _buildGeminiWelcome(isCompact: isCompactMobile)
                  : Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 820),
                        child: ListView.builder(
                          controller: _scrollCtrl,
                          padding: EdgeInsets.fromLTRB(
                            isCompactMobile ? 14 : 24,
                            18,
                            isCompactMobile ? 14 : 24,
                            12,
                          ),
                          itemCount: _messages.length,
                          itemBuilder: (_, idx) => _buildMessageItem(
                            _messages[idx],
                            isLatestAi: idx == latestAiIndex,
                          ),
                        ),
                      ),
                    ),
            ),
            _buildGeminiPillComposer(isCompact: isCompactMobile),
          ],
        );

        return ColoredBox(
          color: PosColors.canvas,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (isWide && _showHistoryPanel)
                Container(
                  key: const ValueKey('ai_history_sidebar'),
                  width: 264,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(right: BorderSide(color: PosColors.border)),
                  ),
                  child: _buildHistoryPanelContent(
                    onSelectThread: _selectThread,
                    onNewChat: _startNewChat,
                    onDeleteThread: _deleteThread,
                    onClearAll: _clearAllThreads,
                  ),
                ),
              Expanded(child: mainChatColumn),
            ],
          ),
        );
      },
    );
  }
}
