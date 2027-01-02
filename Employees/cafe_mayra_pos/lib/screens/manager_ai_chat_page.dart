import 'dart:async';
import 'dart:convert';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/manager_ai_service.dart';
import '../theme/pos_theme.dart';

enum _AiSidebarSection { chat, koleksi, gambar }

class _QuickPromptItem {
  const _QuickPromptItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.prompt,
    required this.icon,
    this.toolMode = ManagerAiToolMode.none,
  });

  final String title;
  final String subtitle;
  final String category;
  final String prompt;
  final IconData icon;
  final ManagerAiToolMode toolMode;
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
    this.sessionCache,
    this.onPickFile,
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
  final ManagerAiSessionCache? sessionCache;
  final Future<PickedAiFile?> Function(String accept)? onPickFile;

  @override
  State<ManagerAiChatPage> createState() => _ManagerAiChatPageState();
}

class _ManagerAiChatPageState extends State<ManagerAiChatPage> {
  static final DateFormat _shortDateFmt = DateFormat('dd MMM, HH:mm');

  static const List<_QuickPromptItem> _promptLibrary = [
    _QuickPromptItem(
      title: 'Ringkasan omzet & laba',
      subtitle: 'Bandingkan hari ini vs 7 hari & 30 hari + 3 aksi cepat',
      category: 'Keuangan & HPP',
      prompt:
          'Berikan ringkasan performa omzet, estimasi HPP, laba kotor, dan margin hari ini dibanding 7 hari dan 30 hari terakhir. Berikan 3 saran konkret untuk meningkatkan penjualan.',
      icon: Icons.trending_up_rounded,
      toolMode: ManagerAiToolMode.businessAnalysis,
    ),
    _QuickPromptItem(
      title: 'Prioritas restock kritis',
      subtitle: 'Urutkan bahan baku & kemasan yang hampir habis',
      category: 'Stok & Operasional',
      prompt:
          'Cek daftar bahan baku dan kemasan yang habis atau menipis saat ini. Urutkan prioritas belanja restock dan sebutkan menu apa yang terdampak.',
      icon: Icons.inventory_2_outlined,
    ),
    _QuickPromptItem(
      title: 'Ide promo menu sepi',
      subtitle: 'Strategi bundling & diskon untuk mendongkrak menu lambat',
      category: 'Marketing & Promo',
      prompt:
          'Bandingkan menu paling laris dan paling sepi dalam 30 hari terakhir. Rekomendasikan strategi promo atau bundling yang pas untuk mendongkrak menu yang kurang laku.',
      icon: Icons.local_offer_outlined,
      toolMode: ManagerAiToolMode.promoCreator,
    ),
    _QuickPromptItem(
      title: 'Audit margin & HPP',
      subtitle: 'Temukan menu bermargin tipis & efisiensi resep',
      category: 'Keuangan & HPP',
      prompt:
          'Analisis daftar menu dengan margin HPP terendah vs tertinggi. Menu mana yang perlu penyesuaian harga jual atau efisiensi resep?',
      icon: Icons.calculate_outlined,
      toolMode: ManagerAiToolMode.businessAnalysis,
    ),
    _QuickPromptItem(
      title: 'Strategi repeat order',
      subtitle: 'Konversi pengunjung Walk-in ke member aplikasi aktif',
      category: 'Marketing & Promo',
      prompt:
          'Lihat data member aplikasi dan perbandingan order Walk-in vs Aplikasi HP. Buat strategi retensi praktis untuk meningkatkan repeat order minggu ini.',
      icon: Icons.people_outline_rounded,
    ),
    _QuickPromptItem(
      title: 'Briefing shift hari ini',
      subtitle: 'Poin arahan singkat kasir & barista sebelum buka',
      category: 'Stok & Operasional',
      prompt:
          'Buatkan poin briefing singkat untuk tim kasir dan barista hari ini berdasarkan kondisi stok, antrean, dan menu unggulan cabang saat ini.',
      icon: Icons.assignment_outlined,
    ),
    _QuickPromptItem(
      title: 'Tren minuman kopi terbaru',
      subtitle: 'Cari tren kafe populer di Indonesia lewat Google Search',
      category: 'Riset Pasar',
      prompt:
          'Cari tren minuman kopi dan pastry kafe yang sedang viral di Indonesia tahun ini, lalu sarankan 2 menu baru yang cocok untuk Cafe Mayra.',
      icon: Icons.travel_explore_rounded,
      toolMode: ManagerAiToolMode.googleSearch,
    ),
    _QuickPromptItem(
      title: 'Poster promo akhir pekan',
      subtitle: 'Generate visual poster minuman signature Cafe Mayra',
      category: 'Visual & Konten',
      prompt:
          'Poster promosi kopi signature Iced Aren Latte Cafe Mayra bergaya editorial hangat, cangkir es kopi dengan tetesan embun, latar kayu krem estetik, pencahayaan pagi alami.',
      icon: Icons.image_outlined,
      toolMode: ManagerAiToolMode.generateImage,
    ),
  ];

  late final ManagerAiSessionCache _sessionCache =
      widget.sessionCache ?? ManagerAiSessionCache.instance;
  late ManagerAiSessionState _session =
      _sessionCache.sessionFor(widget.currentUser.uid);
  late ManagerAiChatBackend _backend =
      widget.backend ?? (_session.sharedBackend ??= FirebaseManagerAiBackend());
  late final ManagerAiHistoryStore _historyStore =
      widget.historyStore ?? const LocalManagerAiHistoryStore();

  final TextEditingController _inputCtrl = TextEditingController();
  final TextEditingController _sidebarSearchCtrl = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scrollCtrl = SmoothScrollController();

  final List<ManagerAiMessageRecord> _messages = [];
  List<ManagerAiChatThread> _threads = [];
  String? _activeThreadId;

  // Sidebar & navigation state
  bool _sidebarExpanded = true;
  bool _mobileDrawerOpen = false;
  bool _showSidebarSearch = false;
  String _sidebarSearchQuery = '';
  _AiSidebarSection _activeSection = _AiSidebarSection.chat;
  bool _showLiveDataBar = false;

  // Composer "+" menu, tool modes & attachments
  bool _showPlusMenu = false;
  bool _showReportSubmenu = false;
  bool _showMoreToolsSubmenu = false;
  ManagerAiToolMode _activeToolMode = ManagerAiToolMode.none;
  final List<ManagerAiAttachment> _pendingAttachments = [];
  List<String> _typingSuggestions = const [];

  late ManagerCafeContextSnapshot _snapshot;
  String _selectedModelId = ManagerAiModelOption.defaultModelId;
  bool _isSending = false;

  @override
  void initState() {
    super.initState();
    _snapshot = _buildSnapshot();
    _threads = List<ManagerAiChatThread>.from(
      _historyStore.loadThreads(widget.currentUser.uid),
    );
    _restoreFromSession();
    _session.listener = _onSessionChanged;
    _inputCtrl.addListener(_onInputChanged);
    _sidebarSearchCtrl.addListener(() {
      final q = _sidebarSearchCtrl.text.trim();
      if (q != _sidebarSearchQuery) {
        setState(() => _sidebarSearchQuery = q);
      }
    });
    if (_messages.isNotEmpty) {
      _scrollToBottom();
    }
  }

  void _restoreFromSession() {
    _activeThreadId = _session.activeThreadId;
    _messages
      ..clear()
      ..addAll(_session.messages);
    _selectedModelId = _session.selectedModelId;
    _activeToolMode = _session.activeToolMode;
    _inputCtrl.text = _session.draftText;
    _pendingAttachments
      ..clear()
      ..addAll(_session.pendingAttachments);
    final idx = _session.activeSectionIndex.clamp(
      0,
      _AiSidebarSection.values.length - 1,
    );
    _activeSection = _AiSidebarSection.values[idx];
    _showLiveDataBar = _session.showLiveDataBar;
    _sidebarExpanded = _session.sidebarExpanded;
    _isSending = _session.isSending;
  }

  void _saveToSession() {
    _session.activeThreadId = _activeThreadId;
    _session.messages = List<ManagerAiMessageRecord>.from(_messages);
    _session.selectedModelId = _selectedModelId;
    _session.activeToolMode = _activeToolMode;
    _session.draftText = _inputCtrl.text;
    _session.pendingAttachments = List<ManagerAiAttachment>.from(
      _pendingAttachments,
    );
    _session.activeSectionIndex = _activeSection.index;
    _session.showLiveDataBar = _showLiveDataBar;
    _session.sidebarExpanded = _sidebarExpanded;
    _session.isSending = _isSending;
  }

  void _onSessionChanged() {
    if (!mounted) return;
    setState(() {
      _activeThreadId = _session.activeThreadId;
      _messages
        ..clear()
        ..addAll(_session.messages);
      _isSending = _session.isSending;
      _threads = List<ManagerAiChatThread>.from(
        _historyStore.loadThreads(widget.currentUser.uid),
      );
    });
    _scrollToBottom();
  }

  void _onInputChanged() {
    _session.draftText = _inputCtrl.text;
    final next = _isSending
        ? const <String>[]
        : ManagerAiSuggestionHelper.typingSuggestions(
            _inputCtrl.text,
            _snapshot,
          );
    if (_listEquals(next, _typingSuggestions) && _inputCtrl.text.isNotEmpty) {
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
      _saveToSession();
      if (_session.listener == _onSessionChanged) {
        _session.listener = null;
      }
      _session = _sessionCache.sessionFor(widget.currentUser.uid);
      _backend = widget.backend ??
          (_session.sharedBackend ??= FirebaseManagerAiBackend());
      _threads = List<ManagerAiChatThread>.from(
        _historyStore.loadThreads(widget.currentUser.uid),
      );
      _restoreFromSession();
      _session.listener = _onSessionChanged;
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
    _saveToSession();
    if (_session.listener == _onSessionChanged) {
      _session.listener = null;
    }
    _inputCtrl.removeListener(_onInputChanged);
    _inputCtrl.dispose();
    _sidebarSearchCtrl.dispose();
    _inputFocus.dispose();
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

  List<ManagerAiChatThread> get _filteredThreads {
    final q = _sidebarSearchQuery.toLowerCase();
    if (q.isEmpty) return _threads;
    return _threads.where((t) {
      if (t.title.toLowerCase().contains(q)) return true;
      return t.messages.any((m) => m.text.toLowerCase().contains(q));
    }).toList();
  }

  List<ManagerAiGeneratedImage> get _allGeneratedImages {
    final imgs = <ManagerAiGeneratedImage>[];
    final seen = <String>{};
    void collect(List<ManagerAiMessageRecord> list) {
      for (final m in list.reversed) {
        for (final img in m.generatedImages) {
          final key = '${img.createdAt.toIso8601String()}_${img.bytes.length}';
          if (seen.add(key)) imgs.add(img);
        }
      }
    }

    collect(_messages);
    for (final t in _threads) {
      collect(t.messages);
    }
    return imgs;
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

  void _closePlusMenu() {
    if (!_showPlusMenu && !_showReportSubmenu && !_showMoreToolsSubmenu) return;
    setState(() {
      _showPlusMenu = false;
      _showReportSubmenu = false;
      _showMoreToolsSubmenu = false;
    });
  }

  void _persistSessionThread({
    required ManagerAiSessionState session,
    required String userUid,
    required String branchName,
    required String modelId,
  }) {
    if (session.messages.isEmpty) return;
    final now = DateTime.now();
    final firstUserPrompt = session.messages
        .firstWhere(
          (m) => m.isUser && m.text.trim().isNotEmpty,
          orElse: () => session.messages.first,
        )
        .text;
    final threadId =
        session.activeThreadId ?? 'chat_${now.microsecondsSinceEpoch}';
    session.activeThreadId = threadId;

    final savedMessages = session.messages
        .where((m) => !m.isStreaming)
        .toList(growable: false);
    if (savedMessages.isEmpty) return;

    final threads = List<ManagerAiChatThread>.from(
      _historyStore.loadThreads(userUid),
    );
    final existingIdx = threads.indexWhere((t) => t.threadId == threadId);
    final updatedThread = existingIdx >= 0
        ? threads[existingIdx].copyWith(
            branchName: branchName,
            modelId: modelId,
            messages: savedMessages,
            updatedAt: now,
          )
        : ManagerAiChatThread(
            threadId: threadId,
            title: ManagerAiChatThread.deriveTitle(firstUserPrompt),
            branchName: branchName,
            modelId: modelId,
            messages: savedMessages,
            createdAt: now,
            updatedAt: now,
          );

    if (existingIdx >= 0) {
      threads.removeAt(existingIdx);
    }
    threads.insert(0, updatedThread);
    _historyStore.saveThreads(userUid, threads);
    if (mounted) {
      _activeThreadId = threadId;
      _threads = threads;
    }
  }

  void _selectThread(ManagerAiChatThread thread) {
    if (_isSending) return;
    _sessionCache.cancelActiveStream(widget.currentUser.uid);
    _backend.resetSession();
    setState(() {
      _activeSection = _AiSidebarSection.chat;
      _mobileDrawerOpen = false;
      _showPlusMenu = false;
      _activeThreadId = thread.threadId;
      _messages
        ..clear()
        ..addAll(thread.messages);
      if (ManagerAiModelOption.options.any((o) => o.id == thread.modelId)) {
        _selectedModelId = thread.modelId;
      }
      _saveToSession();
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
      _saveToSession();
    });
    _historyStore.saveThreads(widget.currentUser.uid, _threads);
  }

  void _clearAllThreads() {
    if (_isSending) return;
    _sessionCache.cancelActiveStream(widget.currentUser.uid);
    _backend.resetSession();
    setState(() {
      _threads.clear();
      _activeThreadId = null;
      _messages.clear();
      _saveToSession();
    });
    _historyStore.clearThreads(widget.currentUser.uid);
  }

  void _startNewChat({ManagerAiToolMode toolMode = ManagerAiToolMode.none}) {
    _sessionCache.cancelActiveStream(widget.currentUser.uid);
    _backend.resetSession();
    setState(() {
      _isSending = false;
      _activeSection = _AiSidebarSection.chat;
      _mobileDrawerOpen = false;
      _showPlusMenu = false;
      _showReportSubmenu = false;
      _showMoreToolsSubmenu = false;
      _activeThreadId = null;
      _activeToolMode = toolMode;
      _pendingAttachments.clear();
      _messages.clear();
      _typingSuggestions = const [];
      _snapshot = _buildSnapshot();
      _saveToSession();
    });
  }

  void _refreshContext() {
    _backend.resetSession();
    setState(() {
      _snapshot = _buildSnapshot();
      _showPlusMenu = false;
      _showMoreToolsSubmenu = false;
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

  Future<void> _pickAttachment({required String accept}) async {
    _closePlusMenu();
    try {
      final picker = widget.onPickFile ??
          (String a) => pickManagerAiFile(accept: a);
      final picked = await picker(accept);
      if (picked == null || !mounted) return;
      if (_pendingAttachments.length >= 4) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            backgroundColor: PosColors.espresso,
            content: Text('Maksimal 4 lampiran per pesan.'),
          ),
        );
        return;
      }
      setState(() {
        _activeSection = _AiSidebarSection.chat;
        _pendingAttachments.add(
          ManagerAiAttachment(
            name: picked.name,
            mimeType: picked.mimeType,
            bytes: picked.bytes,
          ),
        );
      });
      _inputFocus.requestFocus();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text(e.toString().replaceFirst('Exception: ', '')),
        ),
      );
    }
  }

  void _attachCafeReportSnapshot(String title, String content) {
    _closePlusMenu();
    final bytes = Uint8List.fromList(utf8.encode(content));
    setState(() {
      _activeSection = _AiSidebarSection.chat;
      if (_pendingAttachments.length < 4) {
        _pendingAttachments.add(
          ManagerAiAttachment(
            name: '$title.txt',
            mimeType: 'text/plain',
            bytes: bytes,
          ),
        );
      }
    });
    if (_inputCtrl.text.trim().isEmpty) {
      _inputCtrl.text = 'Analisis lampiran $title ini dan berikan 3 rekomendasi aksi.';
    }
    _inputFocus.requestFocus();
  }

  void _setToolMode(ManagerAiToolMode mode) {
    setState(() {
      _activeToolMode = _activeToolMode == mode ? ManagerAiToolMode.none : mode;
      _activeSection = _AiSidebarSection.chat;
      _showPlusMenu = false;
      _showReportSubmenu = false;
      _showMoreToolsSubmenu = false;
    });
    _inputFocus.requestFocus();
  }

  String _formatThreadTime(DateTime dt) {
    final now = DateTime.now();
    if (dt.year == now.year && dt.month == now.month && dt.day == now.day) {
      return DateFormatter.timeOnly(dt);
    }
    return _shortDateFmt.format(dt);
  }

  Future<void> _sendPrompt(
    String rawPrompt, {
    ManagerAiToolMode? overrideToolMode,
  }) async {
    final prompt = rawPrompt.trim();
    if ((prompt.isEmpty && _pendingAttachments.isEmpty) || _isSending) return;

    final effectivePrompt = prompt.isNotEmpty
        ? prompt
        : 'Tolong analisis file lampiran ini untuk operasional ${_snapshot.branchName}.';
    final effectiveTool = overrideToolMode ?? _activeToolMode;
    final attachmentsToSend = List<ManagerAiAttachment>.from(
      _pendingAttachments,
    );

    _inputCtrl.clear();
    _snapshot = _buildSnapshot();

    final priorHistory = List<ManagerAiMessageRecord>.from(_messages);
    final now = DateTime.now();
    final userMsg = ManagerAiMessageRecord(
      id: 'u_${now.microsecondsSinceEpoch}',
      isUser: true,
      text: effectivePrompt,
      createdAt: now,
      attachmentNames: attachmentsToSend.map((a) => a.name).toList(),
      toolMode: effectiveTool,
    );
    final aiMsgId = 'a_${now.microsecondsSinceEpoch + 1}';
    final aiPlaceholder = ManagerAiMessageRecord(
      id: aiMsgId,
      isUser: false,
      text: '',
      createdAt: now,
      isStreaming: true,
      modelLabel: effectiveTool == ManagerAiToolMode.generateImage
          ? 'Nano Banana Image'
          : _activeModelOption.label,
      toolMode: effectiveTool,
    );

    final targetSession = _session;
    final targetUserUid = widget.currentUser.uid;
    final targetBranchName = _snapshot.branchName;
    final targetModelId = _selectedModelId;
    final targetSnapshot = _snapshot;

    setState(() {
      _activeSection = _AiSidebarSection.chat;
      _showPlusMenu = false;
      _showReportSubmenu = false;
      _showMoreToolsSubmenu = false;
      _isSending = true;
      _pendingAttachments.clear();
      _typingSuggestions = const [];
      _messages
        ..add(userMsg)
        ..add(aiPlaceholder);
      _saveToSession();
    });
    _scrollToBottom();

    final buffer = StringBuffer();
    final collectedImages = <ManagerAiGeneratedImage>[];
    final collectedSources = <ManagerAiGroundingSource>[];
    final seenSourceUris = <String>{};
    final completer = Completer<void>();

    void finishWithError(Object err) {
      targetSession.isSending = false;
      targetSession.activeSub = null;
      final idx = targetSession.messages.indexWhere((m) => m.id == aiMsgId);
      if (idx >= 0) {
        targetSession.messages[idx] = targetSession.messages[idx].copyWith(
          text: err.toString(),
          isStreaming: false,
          isError: true,
          failedPrompt: effectivePrompt,
          followUpSuggestions: const [],
        );
      }
      _persistSessionThread(
        session: targetSession,
        userUid: targetUserUid,
        branchName: targetBranchName,
        modelId: targetModelId,
      );
      targetSession.listener?.call();
      if (!completer.isCompleted) completer.complete();
    }

    try {
      final stream = _backend.sendRichStream(
        prompt: effectivePrompt,
        systemInstruction: targetSnapshot.systemPrompt,
        modelName: targetModelId,
        history: priorHistory,
        attachments: attachmentsToSend,
        toolMode: effectiveTool,
      );
      targetSession.activeSub = stream.listen(
        (event) {
          if (event.textDelta.isNotEmpty) {
            buffer.write(event.textDelta);
          }
          if (event.generatedImages.isNotEmpty) {
            collectedImages.addAll(event.generatedImages);
          }
          for (final s in event.sources) {
            if (seenSourceUris.add(s.uri)) {
              collectedSources.add(s);
            }
          }
          final parsed = ManagerAiSuggestionHelper.parseResponse(
            buffer.toString(),
          );
          final idx = targetSession.messages.indexWhere((m) => m.id == aiMsgId);
          if (idx >= 0) {
            targetSession.messages[idx] = targetSession.messages[idx].copyWith(
              text: parsed.body,
              isStreaming: true,
              generatedImages: List<ManagerAiGeneratedImage>.from(
                collectedImages,
              ),
              sources: List<ManagerAiGroundingSource>.from(collectedSources),
            );
            targetSession.listener?.call();
          }
        },
        onError: finishWithError,
        onDone: () {
          targetSession.isSending = false;
          targetSession.activeSub = null;
          final idx = targetSession.messages.indexWhere((m) => m.id == aiMsgId);
          final parsed = ManagerAiSuggestionHelper.parseResponse(
            buffer.toString(),
          );
          final finalText = parsed.body.trim();
          final hasOutput = finalText.isNotEmpty || collectedImages.isNotEmpty;
          final followUps = !hasOutput
              ? const <String>[]
              : (parsed.suggestions.isNotEmpty
                  ? parsed.suggestions
                  : ManagerAiSuggestionHelper.fallbackFollowUps(
                      lastResponse: finalText,
                      snapshot: targetSnapshot,
                    ));
          if (idx >= 0) {
            targetSession.messages[idx] = targetSession.messages[idx].copyWith(
              text: hasOutput
                  ? finalText
                  : 'AI tidak mengembalikan teks jawaban. Coba ulangi pertanyaan dengan lebih spesifik.',
              isStreaming: false,
              isError: !hasOutput,
              failedPrompt: hasOutput ? null : effectivePrompt,
              followUpSuggestions: followUps,
              generatedImages: List<ManagerAiGeneratedImage>.from(
                collectedImages,
              ),
              sources: List<ManagerAiGroundingSource>.from(collectedSources),
            );
          }
          _persistSessionThread(
            session: targetSession,
            userUid: targetUserUid,
            branchName: targetBranchName,
            modelId: targetModelId,
          );
          targetSession.listener?.call();
          if (!completer.isCompleted) completer.complete();
        },
        cancelOnError: true,
      );
    } catch (e) {
      finishWithError(e);
    }

    await completer.future;
  }

  void _openImagePreviewDialog(ManagerAiGeneratedImage img) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: PosColors.caramel,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        img.prompt.isNotEmpty ? img.prompt : 'Gambar Mayra AI',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: PosColors.espresso,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.pop(ctx),
                      icon: const Icon(Icons.close_rounded, size: 20),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.memory(img.bytes, fit: BoxFit.contain),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        downloadManagerAiImage(
                          bytes: img.bytes,
                          mimeType: img.mimeType,
                          fileName:
                              'mayra_ai_${img.createdAt.millisecondsSinceEpoch}.png',
                        );
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: PosColors.espresso,
                      ),
                      icon: const Icon(Icons.download_rounded, size: 17),
                      label: const Text('Unduh Gambar'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // GEMINI-STYLE LEFT SIDEBAR (Matches Foto 3)
  // ---------------------------------------------------------------------------

  Widget _buildGeminiSidebarExpanded({
    required bool isMobileOverlay,
    required int stockIssueCount,
  }) {
    final filtered = _filteredThreads;
    final generatedImgCount = _allGeneratedImages.length;

    return Container(
      key: const ValueKey('ai_history_sidebar'),
      width: isMobileOverlay ? 286 : 268,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: PosColors.border)),
      ),
      child: SafeArea(
        right: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Top Row: ✦ Mayra AI     [🔍] [| ] (exact match to Foto 3)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 8, 8),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [PosColors.caramel, PosColors.espresso],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 9),
                  const Expanded(
                    child: Text(
                      'Mayra AI',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: PosColors.espresso,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('ai_sidebar_search_btn'),
                    tooltip: 'Cari percakapan',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() {
                        _showSidebarSearch = !_showSidebarSearch;
                        if (!_showSidebarSearch) {
                          _sidebarSearchCtrl.clear();
                          _sidebarSearchQuery = '';
                        }
                      });
                    },
                    icon: Icon(
                      _showSidebarSearch
                          ? Icons.search_off_rounded
                          : Icons.search_rounded,
                      size: 20,
                      color: _showSidebarSearch
                          ? PosColors.caramel
                          : PosColors.espresso,
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('ai_toggle_history_btn'),
                    tooltip:
                        isMobileOverlay ? 'Tutup sidebar' : 'Ciutkan sidebar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      setState(() {
                        if (isMobileOverlay) {
                          _mobileDrawerOpen = false;
                        } else {
                          _sidebarExpanded = false;
                        }
                      });
                    },
                    icon: const Icon(
                      Icons.view_sidebar_outlined,
                      size: 20,
                      color: PosColors.espresso,
                    ),
                  ),
                ],
              ),
            ),

            // Inline Search Box (toggled by 🔍 in sidebar header)
            if (_showSidebarSearch)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: TextField(
                  key: const ValueKey('ai_sidebar_search_input'),
                  controller: _sidebarSearchCtrl,
                  autofocus: true,
                  inputFormatters: InputValidators.searchQuery(maxLength: 80),
                  style: const TextStyle(
                    fontSize: 13,
                    color: PosColors.espresso,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Cari riwayat chat...',
                    hintStyle: const TextStyle(
                      fontSize: 12.5,
                      color: PosColors.mutedText,
                    ),
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      size: 17,
                      color: PosColors.mutedText,
                    ),
                    suffixIcon: _sidebarSearchQuery.isNotEmpty
                        ? IconButton(
                            onPressed: () => _sidebarSearchCtrl.clear(),
                            icon: const Icon(Icons.close_rounded, size: 16),
                          )
                        : null,
                    isDense: true,
                    filled: true,
                    fillColor: PosColors.canvas,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: PosColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(999),
                      borderSide: const BorderSide(color: PosColors.border),
                    ),
                  ),
                ),
              ),

            // Primary Gemini Navigation Rows (Matches Foto 3: Percakapan baru, Koleksi, Gambar, Data Live)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Column(
                children: [
                  _buildSidebarNavItem(
                    key: const ValueKey('ai_new_chat_btn'),
                    icon: Icons.edit_square,
                    label: 'Percakapan baru',
                    selected: _activeSection == _AiSidebarSection.chat &&
                        _messages.isEmpty,
                    onTap: _isSending ? null : _startNewChat,
                  ),
                  _buildSidebarNavItem(
                    key: const ValueKey('ai_nav_koleksi'),
                    icon: Icons.grid_view_rounded,
                    label: 'Koleksi',
                    selected: _activeSection == _AiSidebarSection.koleksi,
                    onTap: () => setState(() {
                      _activeSection = _AiSidebarSection.koleksi;
                      _mobileDrawerOpen = false;
                    }),
                  ),
                  _buildSidebarNavItem(
                    key: const ValueKey('ai_nav_gambar'),
                    icon: Icons.photo_library_outlined,
                    label: 'Gambar',
                    selected: _activeSection == _AiSidebarSection.gambar,
                    trailing: generatedImgCount > 0
                        ? Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: PosColors.softCream,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '$generatedImgCount',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: PosColors.espresso,
                              ),
                            ),
                          )
                        : null,
                    onTap: () => setState(() {
                      _activeSection = _AiSidebarSection.gambar;
                      _mobileDrawerOpen = false;
                    }),
                  ),
                  _buildSidebarNavItem(
                    key: const ValueKey('ai_toggle_live_kpi_btn'),
                    icon: Icons.insights_rounded,
                    label: 'Data Live Kafe',
                    selected: _showLiveDataBar,
                    trailing: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: stockIssueCount > 0
                            ? PosColors.danger
                            : PosColors.sage,
                        shape: BoxShape.circle,
                      ),
                    ),
                    onTap: () => setState(() {
                      _showLiveDataBar = !_showLiveDataBar;
                      if (_activeSection != _AiSidebarSection.chat) {
                        _activeSection = _AiSidebarSection.chat;
                      }
                      if (isMobileOverlay) _mobileDrawerOpen = false;
                    }),
                  ),
                ],
              ),
            ),

            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Divider(height: 1, color: PosColors.border),
            ),

            // "Terbaru" History Section Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Riwayat Chat (${_threads.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: PosColors.mutedText,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ),
                  if (_threads.isNotEmpty)
                    Tooltip(
                      message: 'Hapus semua riwayat',
                      child: IconButton(
                        key: const ValueKey('ai_clear_all_history_btn'),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(4),
                        constraints: const BoxConstraints(
                          minWidth: 28,
                          minHeight: 28,
                        ),
                        onPressed: _isSending ? null : _clearAllThreads,
                        icon: const Icon(
                          Icons.delete_sweep_outlined,
                          size: 17,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Recent Threads List
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Text(
                          _sidebarSearchQuery.isNotEmpty
                              ? 'Tidak ada chat cocok dengan "$_sidebarSearchQuery".'
                              : 'Percakapan otomatis tersimpan di sini.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.mutedText,
                            height: 1.4,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(8, 2, 8, 12),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 2),
                      itemBuilder: (_, idx) {
                        final thread = filtered[idx];
                        final isSelected =
                            _activeSection == _AiSidebarSection.chat &&
                                thread.threadId == _activeThreadId;
                        return Material(
                          color: isSelected
                              ? PosColors.softCream
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(12),
                          clipBehavior: Clip.antiAlias,
                          child: InkWell(
                            key: ValueKey('ai_history_item_${thread.threadId}'),
                            onTap:
                                _isSending ? null : () => _selectThread(thread),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.chat_bubble_outline_rounded,
                                    size: 14,
                                    color: isSelected
                                        ? PosColors.caramel
                                        : PosColors.mutedText,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          thread.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: isSelected
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: PosColors.espresso,
                                          ),
                                        ),
                                        Text(
                                          _formatThreadTime(thread.updatedAt),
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
                                      minWidth: 26,
                                      minHeight: 26,
                                    ),
                                    onPressed: _isSending
                                        ? null
                                        : () => _deleteThread(thread.threadId),
                                    icon: const Icon(
                                      Icons.delete_outline_rounded,
                                      size: 15,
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

            // Footer Branch Pill
            Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: PosColors.border)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.storefront_outlined,
                    size: 15,
                    color: PosColors.caramel,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      _snapshot.branchName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: 'Sinkron Data Kafe',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(999),
                      onTap: _refreshContext,
                      child: const Padding(
                        padding: EdgeInsets.all(4),
                        child: Icon(
                          Icons.refresh_rounded,
                          size: 16,
                          color: PosColors.mutedText,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarNavItem({
    Key? key,
    required IconData icon,
    required String label,
    required bool selected,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1.5),
      child: Material(
        color: selected ? PosColors.softCream : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9.5),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected ? PosColors.caramel : PosColors.espresso,
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Slim collapsed Gemini icon rail on desktop when sidebar is minimized.
  Widget _buildCollapsedSidebarRail({required int stockIssueCount}) {
    return Container(
      key: const ValueKey('ai_collapsed_rail'),
      width: 58,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(right: BorderSide(color: PosColors.border)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          IconButton(
            key: const ValueKey('ai_toggle_history_btn'),
            tooltip: 'Buka sidebar',
            onPressed: () => setState(() => _sidebarExpanded = true),
            icon: const Icon(
              Icons.view_sidebar_outlined,
              size: 20,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(height: 6),
          IconButton(
            key: const ValueKey('ai_new_chat_btn'),
            tooltip: 'Percakapan baru',
            onPressed: _isSending ? null : _startNewChat,
            icon: const Icon(
              Icons.edit_square,
              size: 20,
              color: PosColors.espresso,
            ),
          ),
          IconButton(
            tooltip: 'Cari percakapan',
            onPressed: () => setState(() {
              _sidebarExpanded = true;
              _showSidebarSearch = true;
            }),
            icon: const Icon(
              Icons.search_rounded,
              size: 20,
              color: PosColors.espresso,
            ),
          ),
          IconButton(
            key: const ValueKey('ai_nav_koleksi'),
            tooltip: 'Koleksi',
            onPressed: () =>
                setState(() => _activeSection = _AiSidebarSection.koleksi),
            icon: Icon(
              Icons.grid_view_rounded,
              size: 20,
              color: _activeSection == _AiSidebarSection.koleksi
                  ? PosColors.caramel
                  : PosColors.espresso,
            ),
          ),
          IconButton(
            key: const ValueKey('ai_nav_gambar'),
            tooltip: 'Gambar',
            onPressed: () =>
                setState(() => _activeSection = _AiSidebarSection.gambar),
            icon: Icon(
              Icons.photo_library_outlined,
              size: 20,
              color: _activeSection == _AiSidebarSection.gambar
                  ? PosColors.caramel
                  : PosColors.espresso,
            ),
          ),
          const Spacer(),
          Tooltip(
            message: 'Data Live Kafe',
            child: Stack(
              alignment: Alignment.topRight,
              children: [
                IconButton(
                  key: const ValueKey('ai_toggle_live_kpi_btn'),
                  onPressed: () =>
                      setState(() => _showLiveDataBar = !_showLiveDataBar),
                  icon: Icon(
                    Icons.insights_rounded,
                    size: 20,
                    color: _showLiveDataBar
                        ? PosColors.caramel
                        : PosColors.espresso,
                  ),
                ),
                Positioned(
                  right: 10,
                  top: 10,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: stockIssueCount > 0
                          ? PosColors.danger
                          : PosColors.sage,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // MINIMAL TOP BAR (Only for compact mobile; desktop stays ultra-clean)
  // ---------------------------------------------------------------------------

  Widget _buildMobileMinimalBar() {
    return Container(
      key: const ValueKey('ai_mobile_header'),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: const BoxDecoration(
        color: PosColors.canvas,
        border: Border(bottom: BorderSide(color: PosColors.border)),
      ),
      child: Row(
        children: [
          IconButton(
            key: const ValueKey('ai_toggle_history_btn'),
            tooltip: 'Buka menu sidebar',
            onPressed: () => setState(() => _mobileDrawerOpen = true),
            icon: const Icon(
              Icons.view_sidebar_outlined,
              size: 21,
              color: PosColors.espresso,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(
            Icons.auto_awesome_rounded,
            size: 18,
            color: PosColors.caramel,
          ),
          const SizedBox(width: 6),
          const Expanded(
            child: Text(
              'Mayra AI',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: PosColors.espresso,
              ),
            ),
          ),
          IconButton(
            key: const ValueKey('ai_mobile_new_chat_btn'),
            tooltip: 'Percakapan baru',
            onPressed: _isSending ? null : _startNewChat,
            icon: const Icon(
              Icons.edit_square,
              size: 20,
              color: PosColors.espresso,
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
                value: stockIssueCount == 0 ? 'Aman' : '$stockIssueCount item',
                icon: Icons.inventory_2_outlined,
                accent: stockIssueCount > 0 ? PosColors.danger : PosColors.sage,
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

  // ---------------------------------------------------------------------------
  // KOLEKSI & GAMBAR VIEWS (Triggered from Sidebar)
  // ---------------------------------------------------------------------------

  Widget _buildKoleksiView({required bool isCompact}) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          key: const ValueKey('ai_koleksi_view'),
          padding: EdgeInsets.fromLTRB(
            isCompact ? 16 : 28,
            24,
            isCompact ? 16 : 28,
            24,
          ),
          children: [
            Row(
              children: [
                const Icon(
                  Icons.grid_view_rounded,
                  size: 22,
                  color: PosColors.caramel,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Koleksi Prompt Manager',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Pilih template siap pakai untuk analisis ${_snapshot.branchName}, riset Google, atau pembuatan visual promo.',
              style: const TextStyle(
                fontSize: 13.5,
                color: PosColors.mutedText,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final item in _promptLibrary)
                  SizedBox(
                    width: isCompact ? double.infinity : 254,
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: _isSending
                            ? null
                            : () {
                                setState(() {
                                  _activeSection = _AiSidebarSection.chat;
                                  _activeToolMode = item.toolMode;
                                });
                                _sendPrompt(
                                  item.prompt,
                                  overrideToolMode: item.toolMode,
                                );
                              },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: PosColors.softCream,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(
                                      item.icon,
                                      size: 17,
                                      color: PosColors.caramel,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      item.category,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.caramel,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Text(
                                item.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: PosColors.espresso,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                item.subtitle,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: PosColors.mutedText,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGambarGalleryView({required bool isCompact}) {
    final images = _allGeneratedImages;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 840),
        child: ListView(
          key: const ValueKey('ai_gambar_view'),
          padding: EdgeInsets.fromLTRB(
            isCompact ? 16 : 28,
            24,
            isCompact ? 16 : 28,
            24,
          ),
          children: [
            Row(
              children: [
                const Icon(
                  Icons.photo_library_outlined,
                  size: 22,
                  color: PosColors.caramel,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Galeri Gambar AI',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: PosColors.espresso,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () {
                    setState(() {
                      _activeSection = _AiSidebarSection.chat;
                      _activeToolMode = ManagerAiToolMode.generateImage;
                    });
                    _inputFocus.requestFocus();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: PosColors.espresso,
                  ),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                  label: const Text('Buat Gambar'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Semua poster promo, foto konsep menu, dan ilustrasi yang dibuat lewat alat "Buat gambar" muncul di sini.',
              style: TextStyle(fontSize: 13.5, color: PosColors.mutedText),
            ),
            const SizedBox(height: 20),
            if (images.isEmpty)
              Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: PosColors.border),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.image_search_rounded,
                      size: 40,
                      color: PosColors.caramel,
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Belum ada gambar yang dibuat',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: PosColors.espresso,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Klik tombol "+" di kolom chat lalu pilih "Buat gambar" untuk membuat poster promo atau visual menu Cafe Mayra.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PosColors.mutedText,
                      ),
                    ),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final img in images)
                    SizedBox(
                      width: isCompact ? double.infinity : 254,
                      child: Material(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => _openImagePreviewDialog(img),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                AspectRatio(
                                  aspectRatio: 4 / 3,
                                  child: Image.memory(
                                    img.bytes,
                                    fit: BoxFit.cover,
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(10),
                                  child: Text(
                                    img.prompt.isNotEmpty
                                        ? img.prompt
                                        : 'Gambar Mayra AI',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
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
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // CHAT WELCOME, MESSAGES & FORMATTING
  // ---------------------------------------------------------------------------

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
    final stockIssueCount = _snapshot.outOfStockCount + _snapshot.lowStockCount;
    final quick6 = _promptLibrary.take(6).toList();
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
                  for (int i = 0; i < quick6.length; i++)
                    Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        key: ValueKey('ai_quick_prompt_$i'),
                        onTap: _isSending
                            ? null
                            : () => _sendPrompt(quick6[i].prompt),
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
                                quick6[i].icon,
                                size: 16,
                                color: PosColors.caramel,
                              ),
                              const SizedBox(width: 7),
                              Flexible(
                                child: Text(
                                  quick6[i].title,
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (msg.toolMode != ManagerAiToolMode.none ||
                    msg.attachmentNames.isNotEmpty) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (msg.toolMode != ManagerAiToolMode.none)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: PosColors.caramel.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _toolIcon(msg.toolMode),
                                size: 12,
                                color: PosColors.caramel,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                msg.toolMode.label,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (final fileName in msg.attachmentNames)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.attach_file_rounded,
                                size: 12,
                                color: PosColors.mutedText,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                fileName,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                ],
                Text(
                  msg.text,
                  style: const TextStyle(
                    fontSize: 14,
                    height: 1.48,
                    fontWeight: FontWeight.w500,
                    color: PosColors.espresso,
                  ),
                ),
              ],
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
                                : () => _sendPrompt(
                                      msg.failedPrompt!,
                                      overrideToolMode: msg.toolMode,
                                    ),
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
                else if (msg.isStreaming &&
                    msg.text.isEmpty &&
                    msg.generatedImages.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: PosColors.caramel,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          msg.toolMode == ManagerAiToolMode.generateImage
                              ? 'Membuat gambar dengan Nano Banana...'
                              : msg.toolMode == ManagerAiToolMode.googleSearch
                                  ? 'Menelusuri Google & menganalisis data...'
                                  : 'Menganalisis data live Cafe Mayra...',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (msg.generatedImages.isNotEmpty) ...[
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final img in msg.generatedImages)
                          GestureDetector(
                            onTap: () => _openImagePreviewDialog(img),
                            child: Stack(
                              alignment: Alignment.bottomRight,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 360,
                                      maxHeight: 320,
                                    ),
                                    child: Image.memory(
                                      img.bytes,
                                      fit: BoxFit.cover,
                                    ),
                                  ),
                                ),
                                Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: Material(
                                    color: PosColors.espresso
                                        .withValues(alpha: 0.8),
                                    shape: const CircleBorder(),
                                    child: InkWell(
                                      customBorder: const CircleBorder(),
                                      onTap: () => downloadManagerAiImage(
                                        bytes: img.bytes,
                                        mimeType: img.mimeType,
                                        fileName:
                                            'mayra_ai_${img.createdAt.millisecondsSinceEpoch}.png',
                                      ),
                                      child: const Padding(
                                        padding: EdgeInsets.all(7),
                                        child: Icon(
                                          Icons.download_rounded,
                                          size: 16,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (msg.text.isNotEmpty) _buildFormattedAiText(msg.text),
                  if (msg.sources.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final src in msg.sources.take(5))
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.public_rounded,
                                  size: 12,
                                  color: PosColors.caramel,
                                ),
                                const SizedBox(width: 5),
                                ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(maxWidth: 200),
                                  child: Text(
                                    src.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: PosColors.espresso,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (!msg.isStreaming) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        InkWell(
                          borderRadius: BorderRadius.circular(999),
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: msg.text));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                backgroundColor: PosColors.espresso,
                                content: Text('Jawaban AI disalin.'),
                                duration: Duration(seconds: 2),
                              ),
                            );
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 4,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.copy_rounded,
                                  size: 14,
                                  color: PosColors.mutedText,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Salin',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.mutedText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (msg.modelLabel != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '• ${msg.modelLabel!}',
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
                        spacing: 7,
                        runSpacing: 7,
                        children: [
                          for (int i = 0;
                              i < msg.followUpSuggestions.length;
                              i++)
                            Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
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
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(999),
                                    border: Border.all(
                                      color: PosColors.border,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.subdirectory_arrow_right_rounded,
                                        size: 14,
                                        color: PosColors.caramel,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          msg.followUpSuggestions[i],
                                          maxLines: 1,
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

  IconData _toolIcon(ManagerAiToolMode mode) {
    switch (mode) {
      case ManagerAiToolMode.none:
        return Icons.auto_awesome_rounded;
      case ManagerAiToolMode.googleSearch:
        return Icons.search_rounded;
      case ManagerAiToolMode.generateImage:
        return Icons.image_outlined;
      case ManagerAiToolMode.businessAnalysis:
        return Icons.analytics_outlined;
      case ManagerAiToolMode.promoCreator:
        return Icons.campaign_outlined;
    }
  }

  // ---------------------------------------------------------------------------
  // GEMINI "+" FLOATING TOOL & ATTACHMENT MENU (Matches Foto 2)
  // ---------------------------------------------------------------------------

  Widget _buildGeminiPlusMenuCard() {
    return Material(
      key: const ValueKey('ai_plus_menu_card'),
      color: Colors.white,
      elevation: 10,
      shadowColor: PosColors.espresso.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 274,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: PosColors.border, width: 1.1),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Section 1: Attachments (Upload file, Upload foto, Lampirkan laporan)
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_upload_file'),
                icon: Icons.attach_file_rounded,
                label: 'Upload file',
                subtitle: 'PDF, CSV, TXT, atau gambar',
                onTap: () => _pickAttachment(
                  accept: '.pdf,.csv,.txt,.json,image/*',
                ),
              ),
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_upload_photo'),
                icon: Icons.add_photo_alternate_outlined,
                label: 'Upload foto',
                subtitle: 'Struk, stok, atau foto menu',
                onTap: () => _pickAttachment(accept: 'image/*'),
              ),
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_attach_report'),
                icon: Icons.description_outlined,
                label: 'Lampirkan laporan kafe',
                trailingIcon: _showReportSubmenu
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.chevron_right_rounded,
                onTap: () => setState(() {
                  _showReportSubmenu = !_showReportSubmenu;
                  _showMoreToolsSubmenu = false;
                }),
              ),
              if (_showReportSubmenu)
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: PosColors.canvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Column(
                    children: [
                      _buildSubmenuItem(
                        label: 'Snapshot Omzet & HPP',
                        onTap: () => _attachCafeReportSnapshot(
                          'Omzet_HPP_${_snapshot.branchName}',
                          _snapshot.systemPrompt,
                        ),
                      ),
                      _buildSubmenuItem(
                        label: 'Daftar Stok Kritis',
                        onTap: () => _attachCafeReportSnapshot(
                          'Stok_Kritis_${_snapshot.branchName}',
                          'Stok habis: ${_snapshot.outOfStockCount}, menipis: ${_snapshot.lowStockCount}\n${_snapshot.systemPrompt}',
                        ),
                      ),
                      _buildSubmenuItem(
                        label: 'Performa Menu 30 Hari',
                        onTap: () => _attachCafeReportSnapshot(
                          'Performa_Menu_${_snapshot.branchName}',
                          'Menu terlaris: ${_snapshot.topMenuName} (${_snapshot.topMenuQty}x)\n${_snapshot.systemPrompt}',
                        ),
                      ),
                    ],
                  ),
                ),

              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Divider(height: 1, color: PosColors.border),
              ),

              // Section 2: Gemini AI Tools (Telusuri Google, Buat gambar, Analisis bisnis, Buat promo, Alat lainnya)
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_google_search'),
                icon: Icons.search_rounded,
                label: 'Telusuri Google',
                isActive: _activeToolMode == ManagerAiToolMode.googleSearch,
                onTap: () => _setToolMode(ManagerAiToolMode.googleSearch),
              ),
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_generate_image'),
                icon: Icons.image_outlined,
                label: 'Buat gambar',
                isActive: _activeToolMode == ManagerAiToolMode.generateImage,
                onTap: () => _setToolMode(ManagerAiToolMode.generateImage),
              ),
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_business_analysis'),
                icon: Icons.analytics_outlined,
                label: 'Analisis bisnis',
                isActive: _activeToolMode == ManagerAiToolMode.businessAnalysis,
                onTap: () => _setToolMode(ManagerAiToolMode.businessAnalysis),
              ),
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_promo_creator'),
                icon: Icons.campaign_outlined,
                label: 'Buat copy promo',
                isActive: _activeToolMode == ManagerAiToolMode.promoCreator,
                onTap: () => _setToolMode(ManagerAiToolMode.promoCreator),
              ),
              _buildPlusMenuRow(
                key: const ValueKey('ai_tool_more'),
                icon: Icons.more_horiz_rounded,
                label: 'Alat lainnya',
                trailingIcon: _showMoreToolsSubmenu
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.chevron_right_rounded,
                onTap: () => setState(() {
                  _showMoreToolsSubmenu = !_showMoreToolsSubmenu;
                  _showReportSubmenu = false;
                }),
              ),
              if (_showMoreToolsSubmenu)
                Container(
                  margin: const EdgeInsets.fromLTRB(12, 2, 12, 4),
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  decoration: BoxDecoration(
                    color: PosColors.canvas,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Column(
                    children: [
                      _buildSubmenuItem(
                        label: 'Sinkron Data Kafe',
                        onTap: _refreshContext,
                      ),
                      _buildSubmenuItem(
                        label: _showLiveDataBar
                            ? 'Sembunyikan Data Live'
                            : 'Tampilkan Data Live',
                        onTap: () {
                          _closePlusMenu();
                          setState(() => _showLiveDataBar = !_showLiveDataBar);
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlusMenuRow({
    Key? key,
    required IconData icon,
    required String label,
    String? subtitle,
    bool isActive = false,
    IconData? trailingIcon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Container(
        color: isActive ? PosColors.softCream : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        child: Row(
          children: [
            Icon(
              icon,
              size: 19,
              color: isActive ? PosColors.caramel : PosColors.espresso,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                      color: PosColors.espresso,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle,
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
            if (isActive)
              const Icon(
                Icons.check_rounded,
                size: 17,
                color: PosColors.caramel,
              )
            else if (trailingIcon != null)
              Icon(trailingIcon, size: 18, color: PosColors.mutedText),
          ],
        ),
      ),
    );
  }

  Widget _buildSubmenuItem({
    required String label,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        child: Row(
          children: [
            const Icon(
              Icons.subdirectory_arrow_right_rounded,
              size: 14,
              color: PosColors.caramel,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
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
    );
  }

  // ---------------------------------------------------------------------------
  // FLOATING PILL COMPOSER (Matches Foto 2 + previous Gemini Pill Bar)
  // ---------------------------------------------------------------------------

  Widget _buildGeminiPillComposer({required bool isCompact}) {
    final canSend = !_isSending &&
        (_inputCtrl.text.trim().isNotEmpty || _pendingAttachments.isNotEmpty);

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
                if (_typingSuggestions.isNotEmpty && !_showPlusMenu) ...[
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

                // Pending attachments & active tool pills above the composer
                if (_pendingAttachments.isNotEmpty ||
                    _activeToolMode != ManagerAiToolMode.none) ...[
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (_activeToolMode != ManagerAiToolMode.none)
                        Container(
                          key: const ValueKey('ai_active_tool_chip'),
                          padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
                          decoration: BoxDecoration(
                            color: PosColors.caramel.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: PosColors.caramel.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                _toolIcon(_activeToolMode),
                                size: 14,
                                color: PosColors.caramel,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                _activeToolMode.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.espresso,
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                key: const ValueKey('ai_clear_tool_btn'),
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(
                                  () => _activeToolMode = ManagerAiToolMode.none,
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: PosColors.espresso,
                                ),
                              ),
                            ],
                          ),
                        ),
                      for (int i = 0; i < _pendingAttachments.length; i++)
                        Container(
                          key: ValueKey('ai_attachment_chip_$i'),
                          padding: const EdgeInsets.fromLTRB(8, 4, 6, 4),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: PosColors.border),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_pendingAttachments[i].isImage)
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: Image.memory(
                                    _pendingAttachments[i].bytes,
                                    width: 24,
                                    height: 24,
                                    fit: BoxFit.cover,
                                  ),
                                )
                              else
                                const Icon(
                                  Icons.insert_drive_file_outlined,
                                  size: 16,
                                  color: PosColors.caramel,
                                ),
                              const SizedBox(width: 6),
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 140),
                                child: Text(
                                  '${_pendingAttachments[i].name} (${_pendingAttachments[i].sizeLabel})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: PosColors.espresso,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              InkWell(
                                borderRadius: BorderRadius.circular(999),
                                onTap: () => setState(
                                  () => _pendingAttachments.removeAt(i),
                                ),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 15,
                                  color: PosColors.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                ],

                // Floating Pill Bar: [ + / x ]  Input...  [Otomatis v] [ ^ ]
                Container(
                  key: const ValueKey('ai_gemini_composer_pill'),
                  padding: const EdgeInsets.fromLTRB(6, 5, 6, 5),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: _showPlusMenu
                          ? PosColors.caramel
                          : PosColors.border,
                      width: 1.2,
                    ),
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
                      // Left "+" button that toggles into "x" when menu is open (exact match to Foto 2)
                      Material(
                        color: _showPlusMenu
                            ? PosColors.softCream
                            : PosColors.canvas,
                        shape: const CircleBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: const ValueKey('ai_composer_plus_menu'),
                          onTap: _isSending
                              ? null
                              : () => setState(() {
                                    _showPlusMenu = !_showPlusMenu;
                                    if (!_showPlusMenu) {
                                      _showReportSubmenu = false;
                                      _showMoreToolsSubmenu = false;
                                    }
                                  }),
                          child: SizedBox(
                            width: 38,
                            height: 38,
                            child: AnimatedRotation(
                              duration: const Duration(milliseconds: 180),
                              turns: _showPlusMenu ? 0.125 : 0,
                              child: Icon(
                                Icons.add_rounded,
                                size: 21,
                                color: _showPlusMenu
                                    ? PosColors.caramel
                                    : PosColors.espresso,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('ai_chat_input'),
                          controller: _inputCtrl,
                          focusNode: _inputFocus,
                          inputFormatters: InputValidators.maxLength(2000),
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onTap: _closePlusMenu,
                          onSubmitted: (_) => _sendPrompt(_inputCtrl.text),
                          style: const TextStyle(
                            fontSize: 14,
                            color: PosColors.espresso,
                          ),
                          decoration: InputDecoration(
                            hintText: _activeToolMode.composerHint,
                            hintStyle: const TextStyle(
                              fontSize: 14,
                              color: PosColors.mutedText,
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      // Inline Model Selector Pill ("Otomatis v")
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
                      // Circular Send Button ("^")
                      SizedBox(
                        width: 38,
                        height: 38,
                        child: IconButton.filled(
                          key: const ValueKey('ai_chat_send_btn'),
                          tooltip: 'Kirim',
                          onPressed: canSend
                              ? () => _sendPrompt(_inputCtrl.text)
                              : null,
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
                    'Mayra AI (${_activeModelOption.label}) terhubung ke data live ${_snapshot.branchName}. Selalu verifikasi keputusan keuangan penting.',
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
    final stockIssueCount = _snapshot.outOfStockCount + _snapshot.lowStockCount;

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final isCompactMobile = outerConstraints.maxWidth < 760;
        final isDesktop = !isCompactMobile;

        int latestAiIndex = -1;
        for (int i = _messages.length - 1; i >= 0; i--) {
          if (!_messages[i].isUser && !_messages[i].isError) {
            latestAiIndex = i;
            break;
          }
        }

        Widget bodyContent;
        switch (_activeSection) {
          case _AiSidebarSection.koleksi:
            bodyContent = _buildKoleksiView(isCompact: isCompactMobile);
          case _AiSidebarSection.gambar:
            bodyContent = _buildGambarGalleryView(isCompact: isCompactMobile);
          case _AiSidebarSection.chat:
            bodyContent = _messages.isEmpty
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
                  );
        }

        final mainWorkspace = Stack(
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (isCompactMobile) _buildMobileMinimalBar(),
                _buildCollapsibleKpiStrip(stockIssueCount),
                Expanded(child: bodyContent),
                _buildGeminiPillComposer(isCompact: isCompactMobile),
              ],
            ),

            // Dismiss backdrop + Gemini "+" Tool Menu anchored cleanly above the pill bar
            if (_showPlusMenu) ...[
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _closePlusMenu,
                  child: const SizedBox.expand(),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: isCompactMobile ? 74 : 92,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 820),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: isCompactMobile ? 10 : 20,
                      ),
                      child: Align(
                        alignment: Alignment.bottomLeft,
                        child: _buildGeminiPlusMenuCard(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        );

        return ColoredBox(
          color: PosColors.canvas,
          child: Stack(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDesktop)
                    _sidebarExpanded
                        ? _buildGeminiSidebarExpanded(
                            isMobileOverlay: false,
                            stockIssueCount: stockIssueCount,
                          )
                        : _buildCollapsedSidebarRail(
                            stockIssueCount: stockIssueCount,
                          ),
                  Expanded(child: mainWorkspace),
                ],
              ),

              // Mobile slide-in Gemini sidebar drawer
              if (isCompactMobile && _mobileDrawerOpen) ...[
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => setState(() => _mobileDrawerOpen = false),
                    child: ColoredBox(
                      color: Colors.black.withValues(alpha: 0.36),
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: _buildGeminiSidebarExpanded(
                    isMobileOverlay: true,
                    stockIssueCount: stockIssueCount,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
