import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';
import 'ai_file_picker_stub.dart' show PickedAiFile;
import 'ai_file_picker_stub.dart'
    if (dart.library.js_interop) 'ai_file_picker_web.dart' as file_io;
import 'ai_history_store_stub.dart'
    if (dart.library.js_interop) 'ai_history_store_web.dart' as history_io;

export 'ai_file_picker_stub.dart' show PickedAiFile;

Future<PickedAiFile?> pickManagerAiFile({
  required String accept,
  int maxBytes = 15 * 1024 * 1024,
}) =>
    file_io.pickAiAttachmentFile(accept: accept, maxBytes: maxBytes);

void downloadManagerAiImage({
  required Uint8List bytes,
  required String mimeType,
  required String fileName,
}) =>
    file_io.triggerImageDownload(
      bytes: bytes,
      mimeType: mimeType,
      fileName: fileName,
    );

/// Active Gemini tool mode selected from the "+" composer menu.
enum ManagerAiToolMode {
  none,
  googleSearch,
  generateImage,
  businessAnalysis,
  promoCreator;

  String get label {
    switch (this) {
      case ManagerAiToolMode.none:
        return '';
      case ManagerAiToolMode.googleSearch:
        return 'Telusuri Google';
      case ManagerAiToolMode.generateImage:
        return 'Buat gambar';
      case ManagerAiToolMode.businessAnalysis:
        return 'Analisis bisnis';
      case ManagerAiToolMode.promoCreator:
        return 'Buat copy promo';
    }
  }

  String get composerHint {
    switch (this) {
      case ManagerAiToolMode.none:
        return 'Tanya Mayra AI...';
      case ManagerAiToolMode.googleSearch:
        return 'Cari tren kopi, harga pasar, atau info terbaru di Google...';
      case ManagerAiToolMode.generateImage:
        return 'Jelaskan gambar poster/menu kafe yang ingin dibuat...';
      case ManagerAiToolMode.businessAnalysis:
        return 'Tanyakan audit mendalam omzet, HPP, atau margin cabang...';
      case ManagerAiToolMode.promoCreator:
        return 'Tulis ide promo, caption IG/WA, atau bundling menu...';
    }
  }

  static ManagerAiToolMode fromName(String? raw) {
    for (final v in values) {
      if (v.name == raw) return v;
    }
    return ManagerAiToolMode.none;
  }
}

/// Multimodal file attachment picked from the manager's device.
class ManagerAiAttachment {
  const ManagerAiAttachment({
    required this.name,
    required this.mimeType,
    required this.bytes,
  });

  final String name;
  final String mimeType;
  final Uint8List bytes;

  bool get isImage => mimeType.toLowerCase().startsWith('image/');

  String get sizeLabel {
    final kb = bytes.length / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(0)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

/// AI-generated image returned by Nano Banana / Gemini image models.
class ManagerAiGeneratedImage {
  const ManagerAiGeneratedImage({
    required this.mimeType,
    required this.bytes,
    required this.prompt,
    required this.createdAt,
  });

  final String mimeType;
  final Uint8List bytes;
  final String prompt;
  final DateTime createdAt;

  Map<String, dynamic> toMap() => {
        'mimeType': mimeType,
        'base64': base64Encode(bytes),
        'prompt': prompt,
        'createdAt': createdAt.toIso8601String(),
      };

  factory ManagerAiGeneratedImage.fromMap(Map<String, dynamic> map) {
    final rawB64 = (map['base64'] as String?) ?? '';
    return ManagerAiGeneratedImage(
      mimeType: (map['mimeType'] as String?) ?? 'image/png',
      bytes: rawB64.isEmpty ? Uint8List(0) : base64Decode(rawB64),
      prompt: (map['prompt'] as String?) ?? '',
      createdAt: DateTime.tryParse((map['createdAt'] as String?) ?? '') ??
          DateTime.now(),
    );
  }
}

/// Web source returned by Google Search grounding.
class ManagerAiGroundingSource {
  const ManagerAiGroundingSource({
    required this.title,
    required this.uri,
  });

  final String title;
  final String uri;

  Map<String, dynamic> toMap() => {'title': title, 'uri': uri};

  factory ManagerAiGroundingSource.fromMap(Map<String, dynamic> map) {
    return ManagerAiGroundingSource(
      title: (map['title'] as String?) ?? '',
      uri: (map['uri'] as String?) ?? '',
    );
  }
}

/// Event yielded during streaming AI responses (text, images, web sources).
class ManagerAiStreamEvent {
  const ManagerAiStreamEvent({
    this.textDelta = '',
    this.generatedImages = const [],
    this.sources = const [],
  });

  final String textDelta;
  final List<ManagerAiGeneratedImage> generatedImages;
  final List<ManagerAiGroundingSource> sources;
}

/// Available Firebase AI Logic (Gemini Developer API) models for Manager chat.
class ManagerAiModelOption {
  const ManagerAiModelOption({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.subtitle,
  });

  final String id;
  final String label;
  final String shortLabel;
  final String subtitle;

  static const List<ManagerAiModelOption> options = [
    ManagerAiModelOption(
      id: 'gemini-3.6-flash',
      label: 'Gemini 3.6 Flash',
      shortLabel: 'Otomatis',
      subtitle: 'Cepat & stabil untuk analisis operasional',
    ),
    ManagerAiModelOption(
      id: 'gemini-3.8-flash',
      label: 'Gemini 3.8 Flash',
      shortLabel: 'Pro 3.8',
      subtitle: 'Penalaran lebih mendalam untuk strategi bisnis',
    ),
    ManagerAiModelOption(
      id: 'gemini-3.5-flash-lite',
      label: 'Gemini 3.5 Flash-Lite',
      shortLabel: 'Cepat',
      subtitle: 'Super ringan & respons paling cepat',
    ),
  ];

  static const String defaultModelId = 'gemini-3.6-flash';
}

/// Parses Gemini follow-up suggestions and provides inline next-word /
/// prompt autocomplete suggestions while the manager types.
class ManagerAiSuggestionHelper {
  const ManagerAiSuggestionHelper._();

  static const String startMarker = '<<SARAN>>';
  static const String endMarker = '<<END_SARAN>>';

  /// Strips `<<SARAN>>...<<END_SARAN>>` (including partial streaming tags)
  /// from [rawText] and extracts up to 3 clean follow-up questions.
  static ({String body, List<String> suggestions}) parseResponse(
    String rawText,
  ) {
    final startIdx = rawText.indexOf(startMarker);
    if (startIdx < 0) {
      // Hide partial trailing marker while streaming (e.g. "<<SAR")
      final partialIdx = rawText.lastIndexOf('<<');
      if (partialIdx >= 0 && rawText.length - partialIdx <= 12) {
        final tail = rawText.substring(partialIdx);
        if (startMarker.startsWith(tail)) {
          return (
            body: rawText.substring(0, partialIdx).trimRight(),
            suggestions: const [],
          );
        }
      }
      return (body: rawText.trim(), suggestions: const []);
    }

    final body = rawText.substring(0, startIdx).trimRight();
    final afterStart = rawText.substring(startIdx + startMarker.length);
    final endIdx = afterStart.indexOf(endMarker);
    final block = endIdx >= 0 ? afterStart.substring(0, endIdx) : afterStart;

    final parsed = <String>[];
    for (final line in block.split('\n')) {
      final clean = line
          .trim()
          .replaceFirst(RegExp(r'^([-*•]|\d+[.)])\s*'), '')
          .replaceAll('**', '')
          .trim();
      if (clean.length >= 6 && clean.length <= 120) {
        parsed.add(clean);
      }
      if (parsed.length >= 3) break;
    }
    return (body: body, suggestions: parsed);
  }

  /// Generates 3 contextual follow-up prompts when the AI omits `<<SARAN>>`.
  static List<String> fallbackFollowUps({
    required String lastResponse,
    required ManagerCafeContextSnapshot snapshot,
  }) {
    final lower = lastResponse.toLowerCase();
    final list = <String>[];
    if (!lower.contains('restock') &&
        (snapshot.outOfStockCount + snapshot.lowStockCount) > 0) {
      list.add('Buat daftar belanja restock prioritas minggu ini');
    }
    if (!lower.contains('promo') && !lower.contains('bundling')) {
      list.add('Rekomendasikan paket promo bundling untuk menu sepi');
    }
    if (!lower.contains('margin') && !lower.contains('hpp')) {
      list.add('Cek menu mana yang margin HPP-nya perlu dievaluasi');
    }
    if (!lower.contains('briefing') && !lower.contains('barista')) {
      list.add('Buatkan poin briefing singkat untuk tim shift hari ini');
    }
    if (list.length < 3) {
      list.add('Bandingkan performa Walk-in vs Aplikasi HP bulan ini');
    }
    if (list.length < 3) {
      list.add('Strategi tingkatkan repeat order member aplikasi');
    }
    return list.take(3).toList(growable: false);
  }

  /// Returns up to 4 smart sentence/word suggestions as the manager types
  /// inside the Gemini-style composer.
  static List<String> typingSuggestions(
    String rawQuery,
    ManagerCafeContextSnapshot snapshot,
  ) {
    final q = rawQuery.trim().toLowerCase();
    if (q.isEmpty) return const [];

    final topMenu =
        snapshot.topMenuName != '-' ? snapshot.topMenuName : 'menu terlaris';
    final catalog = <String>[
      'Analisis omzet dan laba kotor hari ini di ${snapshot.branchName}',
      'Audit margin HPP menu terendah dan saran penyesuaian harga',
      'Apa saja stok bahan baku yang kritis dan harus segera di-restock?',
      'Bandingkan performa penjualan 7 hari vs 30 hari terakhir',
      'Buatkan ide promo bundling untuk mendongkrak menu yang sepi',
      'Buatkan briefing harian singkat untuk tim kasir dan barista',
      'Cek stok bahan baku yang menipis dan prioritas restock',
      'Cek menu yang stok bahannya habis atau belum punya resep HPP',
      'Evaluasi transaksi Walk-in dibanding pesanan dari Aplikasi HP',
      'Kenapa $topMenu paling laris dan bagaimana cara upsell-nya?',
      'Lihat ringkasan top pelanggan dan strategi repeat order',
      'Omzet hari ini berapa dan apa target yang realistis sampai tutup?',
      'Prioritas belanja bahan baku dan kemasan minggu ini',
      'Rekomendasi diskon per ukuran cup untuk menaikkan omzet',
      'Ringkasan performa cabang ${snapshot.branchName} bulan ini',
      'Stok apa yang hampir habis dan menu apa yang terdampak?',
      'Strategi mengurangi pesanan batal atau void di kasir',
    ];

    final starts = <String>[];
    final wordStarts = <String>[];
    final contains = <String>[];
    final allTokens = <String>[];
    final wordBoundary = RegExp(r'(?:^|\s)' + RegExp.escape(q));
    final tokens = q.split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();

    for (final s in catalog) {
      final lower = s.toLowerCase();
      if (lower == q) continue;
      if (lower.startsWith(q)) {
        starts.add(s);
      } else if (wordBoundary.hasMatch(lower)) {
        wordStarts.add(s);
      } else if (lower.contains(q)) {
        contains.add(s);
      } else if (tokens.length > 1 && tokens.every(lower.contains)) {
        allTokens.add(s);
      }
    }
    return [...starts, ...wordStarts, ...contains, ...allTokens]
        .take(4)
        .toList();
  }
}

/// Serializable chat message inside a [ManagerAiChatThread].
class ManagerAiMessageRecord {
  const ManagerAiMessageRecord({
    required this.id,
    required this.isUser,
    required this.text,
    required this.createdAt,
    this.isStreaming = false,
    this.isError = false,
    this.failedPrompt,
    this.modelLabel,
    this.followUpSuggestions = const [],
    this.attachmentNames = const [],
    this.toolMode = ManagerAiToolMode.none,
    this.sources = const [],
    this.generatedImages = const [],
  });

  final String id;
  final bool isUser;
  final String text;
  final DateTime createdAt;
  final bool isStreaming;
  final bool isError;
  final String? failedPrompt;
  final String? modelLabel;
  final List<String> followUpSuggestions;
  final List<String> attachmentNames;
  final ManagerAiToolMode toolMode;
  final List<ManagerAiGroundingSource> sources;
  final List<ManagerAiGeneratedImage> generatedImages;

  ManagerAiMessageRecord copyWith({
    String? text,
    bool? isStreaming,
    bool? isError,
    String? failedPrompt,
    List<String>? followUpSuggestions,
    List<String>? attachmentNames,
    ManagerAiToolMode? toolMode,
    List<ManagerAiGroundingSource>? sources,
    List<ManagerAiGeneratedImage>? generatedImages,
  }) {
    return ManagerAiMessageRecord(
      id: id,
      isUser: isUser,
      text: text ?? this.text,
      createdAt: createdAt,
      isStreaming: isStreaming ?? this.isStreaming,
      isError: isError ?? this.isError,
      failedPrompt: failedPrompt ?? this.failedPrompt,
      modelLabel: modelLabel,
      followUpSuggestions: followUpSuggestions ?? this.followUpSuggestions,
      attachmentNames: attachmentNames ?? this.attachmentNames,
      toolMode: toolMode ?? this.toolMode,
      sources: sources ?? this.sources,
      generatedImages: generatedImages ?? this.generatedImages,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'isUser': isUser,
        'text': text,
        'createdAt': createdAt.toIso8601String(),
        'isError': isError,
        if (failedPrompt != null) 'failedPrompt': failedPrompt,
        if (modelLabel != null) 'modelLabel': modelLabel,
        if (followUpSuggestions.isNotEmpty)
          'followUpSuggestions': followUpSuggestions,
        if (attachmentNames.isNotEmpty) 'attachmentNames': attachmentNames,
        if (toolMode != ManagerAiToolMode.none) 'toolMode': toolMode.name,
        if (sources.isNotEmpty)
          'sources': sources.map((s) => s.toMap()).toList(),
        // Keep persisted images capped so browser localStorage never overflows.
        if (generatedImages.isNotEmpty &&
            generatedImages.first.bytes.length <= 450 * 1024)
          'generatedImages': [generatedImages.first.toMap()],
      };

  factory ManagerAiMessageRecord.fromMap(Map<String, dynamic> map) {
    final rawFollowUps = (map['followUpSuggestions'] as List?) ?? const [];
    final rawAttach = (map['attachmentNames'] as List?) ?? const [];
    final rawSources = (map['sources'] as List?) ?? const [];
    final rawImgs = (map['generatedImages'] as List?) ?? const [];
    return ManagerAiMessageRecord(
      id: (map['id'] as String?) ?? '',
      isUser: (map['isUser'] as bool?) ?? false,
      text: (map['text'] as String?) ?? '',
      createdAt: DateTime.tryParse((map['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      isError: (map['isError'] as bool?) ?? false,
      failedPrompt: map['failedPrompt'] as String?,
      modelLabel: map['modelLabel'] as String?,
      followUpSuggestions: rawFollowUps.whereType<String>().toList(),
      attachmentNames: rawAttach.whereType<String>().toList(),
      toolMode: ManagerAiToolMode.fromName(map['toolMode'] as String?),
      sources: rawSources
          .whereType<Map>()
          .map(
            (s) => ManagerAiGroundingSource.fromMap(
              Map<String, dynamic>.from(s),
            ),
          )
          .where((s) => s.uri.isNotEmpty)
          .toList(),
      generatedImages: rawImgs
          .whereType<Map>()
          .map(
            (i) => ManagerAiGeneratedImage.fromMap(
              Map<String, dynamic>.from(i),
            ),
          )
          .where((i) => i.bytes.isNotEmpty)
          .toList(),
    );
  }
}

/// Persisted conversation thread for Asisten AI Manager.
class ManagerAiChatThread {
  const ManagerAiChatThread({
    required this.threadId,
    required this.title,
    required this.branchName,
    required this.modelId,
    required this.messages,
    required this.createdAt,
    required this.updatedAt,
  });

  final String threadId;
  final String title;
  final String branchName;
  final String modelId;
  final List<ManagerAiMessageRecord> messages;
  final DateTime createdAt;
  final DateTime updatedAt;

  ManagerAiChatThread copyWith({
    String? title,
    String? branchName,
    String? modelId,
    List<ManagerAiMessageRecord>? messages,
    DateTime? updatedAt,
  }) {
    return ManagerAiChatThread(
      threadId: threadId,
      title: title ?? this.title,
      branchName: branchName ?? this.branchName,
      modelId: modelId ?? this.modelId,
      messages: messages ?? this.messages,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'threadId': threadId,
        'title': title,
        'branchName': branchName,
        'modelId': modelId,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'messages': messages
            .where((m) => !m.isStreaming)
            .map((m) => m.toMap())
            .toList(),
      };

  factory ManagerAiChatThread.fromMap(Map<String, dynamic> map) {
    final rawMsgs = (map['messages'] as List?) ?? const [];
    return ManagerAiChatThread(
      threadId: (map['threadId'] as String?) ?? '',
      title: (map['title'] as String?) ?? 'Percakapan AI',
      branchName: (map['branchName'] as String?) ?? '',
      modelId: (map['modelId'] as String?) ?? ManagerAiModelOption.defaultModelId,
      createdAt: DateTime.tryParse((map['createdAt'] as String?) ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse((map['updatedAt'] as String?) ?? '') ??
          DateTime.now(),
      messages: rawMsgs
          .whereType<Map>()
          .map(
            (m) => ManagerAiMessageRecord.fromMap(
              Map<String, dynamic>.from(m),
            ),
          )
          .toList(),
    );
  }

  static String deriveTitle(String firstPrompt) {
    final clean = firstPrompt.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.isEmpty) return 'Percakapan Baru';
    if (clean.length <= 54) return clean;
    return '${clean.substring(0, 51).trimRight()}...';
  }
}

/// In-memory active chat session state so switching away from the AI menu
/// in [PosShell] never resets the live conversation, draft text, or in-flight stream.
class ManagerAiSessionState {
  String? activeThreadId;
  List<ManagerAiMessageRecord> messages = [];
  String selectedModelId = ManagerAiModelOption.defaultModelId;
  ManagerAiToolMode activeToolMode = ManagerAiToolMode.none;
  String draftText = '';
  List<ManagerAiAttachment> pendingAttachments = [];
  int activeSectionIndex = 0;
  bool showLiveDataBar = false;
  bool sidebarExpanded = true;
  bool isSending = false;
  StreamSubscription<ManagerAiStreamEvent>? activeSub;
  ManagerAiChatBackend? sharedBackend;
  void Function()? listener;
}

/// Process-wide cache of active Manager AI sessions keyed by staff UID.
class ManagerAiSessionCache {
  static final ManagerAiSessionCache instance = ManagerAiSessionCache();

  final Map<String, ManagerAiSessionState> _byUid = {};

  String _key(String userUid) =>
      userUid.trim().isEmpty ? 'default' : userUid.trim();

  ManagerAiSessionState sessionFor(String userUid) =>
      _byUid.putIfAbsent(_key(userUid), ManagerAiSessionState.new);

  void cancelActiveStream(String userUid) {
    final s = _byUid[_key(userUid)];
    if (s == null) return;
    s.activeSub?.cancel();
    s.activeSub = null;
    s.isSending = false;
  }

  void clearUser(String userUid) {
    final k = _key(userUid);
    _byUid[k]?.activeSub?.cancel();
    _byUid.remove(k);
  }

  void clearAll() {
    for (final s in _byUid.values) {
      s.activeSub?.cancel();
    }
    _byUid.clear();
  }
}

/// Persistence interface for Manager AI chat threads (backed by localStorage on Web).
abstract class ManagerAiHistoryStore {
  List<ManagerAiChatThread> loadThreads(String userUid);
  void saveThreads(String userUid, List<ManagerAiChatThread> threads);
  void clearThreads(String userUid);
}

class LocalManagerAiHistoryStore implements ManagerAiHistoryStore {
  const LocalManagerAiHistoryStore({this.maxThreads = 30});

  final int maxThreads;

  String _storageKey(String userUid) =>
      'cafe_mayra_pos_ai_history_${userUid.trim().isEmpty ? 'default' : userUid.trim()}';

  @override
  List<ManagerAiChatThread> loadThreads(String userUid) {
    final raw = history_io.readAiHistoryRaw(_storageKey(userUid));
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final threads = decoded
          .whereType<Map>()
          .map(
            (e) => ManagerAiChatThread.fromMap(Map<String, dynamic>.from(e)),
          )
          .where((t) => t.threadId.isNotEmpty && t.messages.isNotEmpty)
          .toList()
        ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return threads;
    } catch (_) {
      return const [];
    }
  }

  @override
  void saveThreads(String userUid, List<ManagerAiChatThread> threads) {
    final sorted = List<ManagerAiChatThread>.from(threads)
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final trimmed = sorted.take(maxThreads).map((t) => t.toMap()).toList();
    try {
      history_io.writeAiHistoryRaw(_storageKey(userUid), jsonEncode(trimmed));
    } catch (_) {}
  }

  @override
  void clearThreads(String userUid) {
    history_io.removeAiHistoryRaw(_storageKey(userUid));
  }
}

/// Abstract chat backend so UI & tests can swap in fake streaming backends.
abstract class ManagerAiChatBackend {
  Stream<String> sendMessageStream({
    required String prompt,
    required String systemInstruction,
    required String modelName,
    List<ManagerAiMessageRecord> history = const [],
  });

  /// Rich multimodal stream supporting attachments, Google Search grounding,
  /// and Nano Banana image generation. Defaults to wrapping [sendMessageStream].
  Stream<ManagerAiStreamEvent> sendRichStream({
    required String prompt,
    required String systemInstruction,
    required String modelName,
    List<ManagerAiMessageRecord> history = const [],
    List<ManagerAiAttachment> attachments = const [],
    ManagerAiToolMode toolMode = ManagerAiToolMode.none,
  }) async* {
    await for (final delta in sendMessageStream(
      prompt: prompt,
      systemInstruction: systemInstruction,
      modelName: modelName,
      history: history,
    )) {
      yield ManagerAiStreamEvent(textDelta: delta);
    }
  }

  void resetSession();
}

/// Production backend backed by Firebase AI Logic (`FirebaseAI.googleAI()`).
class FirebaseManagerAiBackend implements ManagerAiChatBackend {
  static const String imageGenerationModelId = 'gemini-3.1-flash-image';

  ChatSession? _chatSession;
  String? _activeModelName;
  String? _activeSystemInstruction;
  bool _activeGoogleSearch = false;

  ChatSession _ensureSession({
    required String modelName,
    required String systemInstruction,
    required List<ManagerAiMessageRecord> history,
    required bool useGoogleSearch,
  }) {
    if (_chatSession != null &&
        _activeModelName == modelName &&
        _activeSystemInstruction == systemInstruction &&
        _activeGoogleSearch == useGoogleSearch) {
      return _chatSession!;
    }
    final model = FirebaseAI.googleAI().generativeModel(
      model: modelName,
      systemInstruction: Content.system(systemInstruction),
      tools: useGoogleSearch ? [Tool.googleSearch()] : null,
      generationConfig: GenerationConfig(
        temperature: 0.4,
        maxOutputTokens: 2048,
      ),
    );
    final seedHistory = <Content>[];
    for (final msg in history) {
      if (msg.isError || msg.isStreaming || msg.text.trim().isEmpty) continue;
      if (msg.isUser) {
        seedHistory.add(Content.text(msg.text));
      } else {
        seedHistory.add(Content.model([TextPart(msg.text)]));
      }
    }
    _activeModelName = modelName;
    _activeSystemInstruction = systemInstruction;
    _activeGoogleSearch = useGoogleSearch;
    _chatSession = model.startChat(
      history: seedHistory.isEmpty ? null : seedHistory,
    );
    return _chatSession!;
  }

  String _decoratePromptForMode(String prompt, ManagerAiToolMode toolMode) {
    switch (toolMode) {
      case ManagerAiToolMode.businessAnalysis:
        return '[MODE ANALISIS BISNIS MENDALAM]\n'
            'Susun jawaban sebagai laporan eksekutif terstruktur dengan ringkasan angka, akar masalah, estimasi dampak Rupiah/margin, dan rencana aksi bertahap.\n\n'
            '$prompt';
      case ManagerAiToolMode.promoCreator:
        return '[MODE BUAT COPY PROMO CAFE MAYRA]\n'
            'Buatkan materi promosi siap pakai (judul menarik, opsi caption Instagram & WhatsApp broadcast, CTA, serta rekomendasi jam posting) sesuai karakter hangat Cafe Mayra.\n\n'
            '$prompt';
      case ManagerAiToolMode.none:
      case ManagerAiToolMode.googleSearch:
      case ManagerAiToolMode.generateImage:
        return prompt;
    }
  }

  Content _buildUserContent(
    String prompt,
    List<ManagerAiAttachment> attachments,
  ) {
    if (attachments.isEmpty) {
      return Content.text(prompt);
    }
    return Content.multi([
      TextPart(prompt),
      for (final a in attachments) InlineDataPart(a.mimeType, a.bytes),
    ]);
  }

  List<ManagerAiGroundingSource> _extractSources(
    GenerateContentResponse chunk,
  ) {
    final sources = <ManagerAiGroundingSource>[];
    for (final cand in chunk.candidates) {
      final meta = cand.groundingMetadata;
      if (meta == null) continue;
      for (final gc in meta.groundingChunks) {
        final web = gc.web;
        final uri = web?.uri?.trim() ?? '';
        if (uri.isEmpty) continue;
        final title = (web?.title?.trim().isNotEmpty ?? false)
            ? web!.title!.trim()
            : uri;
        sources.add(ManagerAiGroundingSource(title: title, uri: uri));
      }
    }
    return sources;
  }

  Never _rethrowFriendlyError(Object error, {bool isImageMode = false}) {
    if (error is ServiceApiNotEnabled) {
      throw const ManagerAiException(
        'Firebase AI Logic belum diaktifkan di Firebase Console.\n'
        'Langkah aktifkan: buka Firebase Console → proyek db-cafe-mayra → Build → AI Logic → Get started → pilih Gemini Developer API.',
      );
    }
    if (error is QuotaExceeded) {
      throw ManagerAiException(
        isImageMode
            ? 'Kuota generate gambar Gemini sedang penuh atau membutuhkan paket Blaze (pay-as-you-go) di Firebase Console.'
            : 'Kuota permintaan Gemini sedang penuh sementara. Tunggu beberapa saat atau ganti ke model Gemini 3.5 Flash-Lite.',
      );
    }
    if (error is InvalidApiKey) {
      throw const ManagerAiException(
        'Konfigurasi API Key Firebase tidak valid atau belum diizinkan untuk Firebase AI Logic.',
      );
    }
    if (error is FirebaseAIException) {
      final lower = error.message.toLowerCase();
      if (lower.contains('app check')) {
        throw const ManagerAiException(
          'Token Firebase App Check belum valid.\n'
          'Pastikan site key reCAPTCHA Enterprise sudah sesuai di Firebase Console → App Check → Apps → Cafe Mayra POS Web.',
        );
      }
      if (isImageMode &&
          (lower.contains('billing') ||
              lower.contains('not found') ||
              lower.contains('not supported') ||
              lower.contains('permission_denied'))) {
        throw ManagerAiException(
          'Fitur Buat Gambar ($imageGenerationModelId) memerlukan billing/Blaze aktif di Firebase AI Logic.\nDetail: ${error.message}',
        );
      }
      if (lower.contains('permission_denied') ||
          lower.contains('not been used') ||
          lower.contains('disabled')) {
        throw const ManagerAiException(
          'Akses Firebase AI Logic ditolak (belum diaktifkan).\n'
          'Aktifkan dulu di Firebase Console → AI Logic → Get started → Gemini Developer API.',
        );
      }
      throw ManagerAiException('Gagal memproses AI: ${error.message}');
    }
    if (error is FirebaseException) {
      throw ManagerAiException(
        'Terjadi kendala koneksi Firebase (${error.code}): ${error.message ?? 'periksa koneksi internet Anda.'}',
      );
    }
    throw ManagerAiException('Gagal menghubungi Asisten AI: $error');
  }

  @override
  Stream<String> sendMessageStream({
    required String prompt,
    required String systemInstruction,
    required String modelName,
    List<ManagerAiMessageRecord> history = const [],
  }) async* {
    await for (final ev in sendRichStream(
      prompt: prompt,
      systemInstruction: systemInstruction,
      modelName: modelName,
      history: history,
    )) {
      if (ev.textDelta.isNotEmpty) yield ev.textDelta;
    }
  }

  @override
  Stream<ManagerAiStreamEvent> sendRichStream({
    required String prompt,
    required String systemInstruction,
    required String modelName,
    List<ManagerAiMessageRecord> history = const [],
    List<ManagerAiAttachment> attachments = const [],
    ManagerAiToolMode toolMode = ManagerAiToolMode.none,
  }) async* {
    if (toolMode == ManagerAiToolMode.generateImage) {
      try {
        final imageModel = FirebaseAI.googleAI().generativeModel(
          model: imageGenerationModelId,
          generationConfig: GenerationConfig(
            responseModalities: const [
              ResponseModalities.text,
              ResponseModalities.image,
            ],
          ),
        );
        final imagePrompt =
            'Buatkan gambar profesional bergaya modern warm cafe aesthetic untuk Cafe Mayra: $prompt';
        final response = await imageModel.generateContent([
          _buildUserContent(imagePrompt, attachments),
        ]);
        final now = DateTime.now();
        final imgs = response.inlineDataParts
            .where((p) => p.mimeType.startsWith('image/') && p.bytes.isNotEmpty)
            .map(
              (p) => ManagerAiGeneratedImage(
                mimeType: p.mimeType,
                bytes: p.bytes,
                prompt: prompt,
                createdAt: now,
              ),
            )
            .toList();
        final caption = (response.text?.trim().isNotEmpty ?? false)
            ? response.text!.trim()
            : (imgs.isNotEmpty
                ? 'Gambar berhasil dibuat untuk "$prompt". Kamu bisa klik gambar untuk memperbesar atau mengunduhnya.'
                : 'Model tidak menghasilkan gambar untuk prompt tersebut. Coba jelaskan detail visual lebih spesifik.');
        yield ManagerAiStreamEvent(
          textDelta: caption,
          generatedImages: imgs,
        );
      } catch (e) {
        _rethrowFriendlyError(e, isImageMode: true);
      }
      return;
    }

    try {
      final useGoogleSearch = toolMode == ManagerAiToolMode.googleSearch;
      final session = _ensureSession(
        modelName: modelName,
        systemInstruction: systemInstruction,
        history: history,
        useGoogleSearch: useGoogleSearch,
      );
      final finalPrompt = _decoratePromptForMode(prompt, toolMode);
      final content = _buildUserContent(finalPrompt, attachments);
      await for (final chunk in session.sendMessageStream(content)) {
        final text = chunk.text ?? '';
        final sources = useGoogleSearch
            ? _extractSources(chunk)
            : const <ManagerAiGroundingSource>[];
        if (text.isNotEmpty || sources.isNotEmpty) {
          yield ManagerAiStreamEvent(textDelta: text, sources: sources);
        }
      }
    } catch (e) {
      _rethrowFriendlyError(e);
    }
  }

  @override
  void resetSession() {
    _chatSession = null;
    _activeModelName = null;
    _activeSystemInstruction = null;
    _activeGoogleSearch = false;
  }
}

class ManagerAiException implements Exception {
  const ManagerAiException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Summarized operational KPIs & context string fed into the AI system prompt.
class ManagerCafeContextSnapshot {
  const ManagerCafeContextSnapshot({
    required this.branchName,
    required this.cafeName,
    required this.todayRevenue,
    required this.todayOrdersCount,
    required this.last30dRevenue,
    required this.last30dProfit,
    required this.last30dMarginPercent,
    required this.lowStockCount,
    required this.outOfStockCount,
    required this.totalMenusCount,
    required this.topMenuName,
    required this.topMenuQty,
    required this.waitingCashierCount,
    required this.baristaQueueCount,
    required this.registeredCustomerCount,
    required this.systemPrompt,
    required this.generatedAt,
  });

  final String branchName;
  final String cafeName;
  final double todayRevenue;
  final int todayOrdersCount;
  final double last30dRevenue;
  final double last30dProfit;
  final double last30dMarginPercent;
  final int lowStockCount;
  final int outOfStockCount;
  final int totalMenusCount;
  final String topMenuName;
  final int topMenuQty;
  final int waitingCashierCount;
  final int baristaQueueCount;
  final int registeredCustomerCount;
  final String systemPrompt;
  final DateTime generatedAt;

  static ManagerCafeContextSnapshot build({
    required CafeSettings settings,
    required String activeBranchId,
    required List<OrderModel> orders,
    required List<MenuItemModel> menus,
    required List<InventoryItem> inventory,
    required List<AppUser> users,
    required AppUser currentUser,
    DateTime? nowOverride,
  }) {
    final now = nowOverride ?? DateTime.now();
    final defaultBranchId = settings.primaryBranchId;
    final branch = settings.resolveBranchById(activeBranchId);
    final branchId = branch.branchId;

    final branchOrders = orders
        .where(
          (o) =>
              o.belongsToBranch(branchId, defaultBranchId: defaultBranchId),
        )
        .toList();
    final branchMenus = menus
        .where((m) => m.isAvailableInBranch(branchId))
        .toList();
    final branchInventory = inventory
        .where(
          (i) =>
              i.belongsToBranch(branchId, defaultBranchId: defaultBranchId),
        )
        .toList();

    final menuById = <String, MenuItemModel>{
      for (final m in branchMenus)
        if (m.menuId.isNotEmpty) m.menuId: m,
    };
    final menuByLowerName = <String, MenuItemModel>{
      for (final m in branchMenus)
        if (m.nama.trim().isNotEmpty) m.nama.trim().toLowerCase(): m,
    };
    final invById = InventoryItem.buildLookupMap(branchInventory);

    double unitHppFor(OrderItem item) {
      final menu = menuById[item.menuId] ??
          menuByLowerName[item.namaMenu.trim().toLowerCase()];
      if (menu == null) return 0;
      return menu.calculateHpp(branchInventory);
    }

    double orderHpp(OrderModel order) {
      double total = 0;
      for (final item in order.items) {
        total += unitHppFor(item) * item.qty;
      }
      return total;
    }

    final todayStart = DateTime(now.year, now.month, now.day);
    final sevenDaysAgo = todayStart.subtract(const Duration(days: 6));
    final thirtyDaysAgo = todayStart.subtract(const Duration(days: 29));

    final paidOrders = branchOrders
        .where((o) => o.statusBayar == PaymentStatus.lunas)
        .toList();
    final waitingCashierOrders = branchOrders
        .where((o) => o.statusBayar == PaymentStatus.belumBayar)
        .toList();
    final voidedOrders30d = branchOrders
        .where(
          (o) =>
              o.statusBayar == PaymentStatus.voided &&
              !o.createdAt.isBefore(thirtyDaysAgo),
        )
        .length;
    final baristaQueueCount = paidOrders
        .where((o) => o.statusPesanan != OrderStatus.selesai)
        .length;

    double todayRevenue = 0;
    double todayHpp = 0;
    int todayCount = 0;
    double rev7d = 0;
    double hpp7d = 0;
    int count7d = 0;
    double rev30d = 0;
    double hpp30d = 0;
    int count30d = 0;

    final methodRevenue30d = <String, double>{};
    int walkIn30d = 0;
    int appMobile30d = 0;
    final productQty30d = <String, int>{};
    final productRev30d = <String, double>{};
    final customerSpend30d = <String, ({String name, double total, int count})>{};

    for (final o in paidOrders) {
      final hpp = orderHpp(o);
      if (!o.createdAt.isBefore(todayStart)) {
        todayRevenue += o.totalHarga;
        todayHpp += hpp;
        todayCount++;
      }
      if (!o.createdAt.isBefore(sevenDaysAgo)) {
        rev7d += o.totalHarga;
        hpp7d += hpp;
        count7d++;
      }
      if (!o.createdAt.isBefore(thirtyDaysAgo)) {
        rev30d += o.totalHarga;
        hpp30d += hpp;
        count30d++;
        final mLabel = o.metodeBayar.label;
        methodRevenue30d[mLabel] = (methodRevenue30d[mLabel] ?? 0) + o.totalHarga;
        if (o.tipeOrder == OrderType.appAndroid) {
          appMobile30d++;
        } else {
          walkIn30d++;
        }
        for (final item in o.items) {
          productQty30d[item.namaMenu] =
              (productQty30d[item.namaMenu] ?? 0) + item.qty;
          productRev30d[item.namaMenu] =
              (productRev30d[item.namaMenu] ?? 0) + item.subtotal;
        }
        if (o.customerId.trim().isNotEmpty) {
          final cid = o.customerId.trim();
          final prev = customerSpend30d[cid];
          customerSpend30d[cid] = (
            name: o.customerName.trim().isNotEmpty
                ? o.customerName.trim()
                : 'Member',
            total: (prev?.total ?? 0) + o.totalHarga,
            count: (prev?.count ?? 0) + 1,
          );
        }
      }
    }

    final profit30d = rev30d - hpp30d;
    final margin30d = rev30d > 0 ? (profit30d / rev30d) * 100 : 0.0;
    final todayProfit = todayRevenue - todayHpp;

    // Top & slowest menus
    final sortedProducts = productQty30d.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final top5Menus = sortedProducts.take(5).toList();
    final topMenuName = top5Menus.isNotEmpty ? top5Menus.first.key : '-';
    final topMenuQty = top5Menus.isNotEmpty ? top5Menus.first.value : 0;

    final slowestMenus = <({String name, int qty})>[
      for (final m in branchMenus)
        (name: m.nama, qty: productQty30d[m.nama] ?? 0),
    ]..sort((a, b) => a.qty.compareTo(b.qty));

    // Menu margin analysis
    final menuMargins = <({
      String name,
      double price,
      double hpp,
      double marginPct,
      bool orderable,
      bool hasRecipe,
    })>[];
    int missingRecipeCount = 0;
    int unavailableMenuCount = 0;
    int discountedMenuCount = 0;
    for (final m in branchMenus) {
      if (m.hasAnyDiscount) discountedMenuCount++;
      if (!m.hasRecipe) missingRecipeCount++;
      final orderable = m.isOrderableWithInventory(
        branchInventory,
        inventoryById: invById,
      );
      if (!orderable) unavailableMenuCount++;
      final hpp = m.calculateHpp(branchInventory);
      final price = m.hargaSetelahDiskon;
      final marginPct = price > 0 && hpp > 0 ? ((price - hpp) / price) * 100 : 0.0;
      menuMargins.add((
        name: m.nama,
        price: price,
        hpp: hpp,
        marginPct: marginPct,
        orderable: orderable,
        hasRecipe: m.hasRecipe,
      ));
    }
    final validMarginMenus = menuMargins.where((e) => e.hpp > 0).toList()
      ..sort((a, b) => a.marginPct.compareTo(b.marginPct));
    final lowestMarginMenus = validMarginMenus.take(5).toList();
    final highestMarginMenus = validMarginMenus.reversed.take(5).toList();

    // Inventory alerts
    final outOfStockItems = branchInventory
        .where((i) => i.stokSaatIni <= 0)
        .toList();
    final lowStockOnlyItems = branchInventory
        .where((i) => i.stokSaatIni > 0 && i.isLowStock)
        .toList();
    final totalStockValue = branchInventory.fold<double>(
      0,
      (sum, i) => sum + (i.stokSaatIni * i.hargaPerSatuan),
    );

    // Customers
    final registeredCustomers = users
        .where((u) => u.role == UserRole.customer && !u.isGuest)
        .toList();
    final topCustomers = customerSpend30d.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    String fmtRp(double v) => CurrencyFormatter.formatIdr(v);

    final buf = StringBuffer()
      ..writeln('Anda adalah "Mayra AI", asisten bisnis & operasional khusus Manager untuk ${settings.namaKafe}.')
      ..writeln('Pengguna saat ini: ${currentUser.nama} (${currentUser.role.label}).')
      ..writeln('Cabang aktif: ${branch.nama} (Status: ${branch.isOpen ? "Buka" : "Tutup"}, Jam: ${branch.jamOperasional}).')
      ..writeln('Waktu snapshot data: ${DateFormatter.dateTime(now)}.')
      ..writeln('')
      ..writeln('ATURAN JAWABAN:')
      ..writeln('- Jawab dalam Bahasa Indonesia yang profesional, ringkas, langsung ke inti, dan berbasis angka nyata dari data di bawah.')
      ..writeln('- Jangan mengarang angka yang tidak ada di data. Jika data kosong (mis. belum ada transaksi hari ini), sampaikan jujur dan beri rekomendasi praktis.')
      ..writeln('- Gunakan poin-poin terstruktur, angka Rupiah rapi, dan sertakan 2-3 langkah aksi konkret untuk Manager/Barista bila relevan.')
      ..writeln('- WAJIB akhiri setiap jawaban dengan tepat 3 saran pertanyaan lanjutan yang singkat (maks. 9 kata per saran) dalam format persis berikut di baris paling akhir:')
      ..writeln('<<SARAN>>')
      ..writeln('- Pertanyaan lanjutan 1')
      ..writeln('- Pertanyaan lanjutan 2')
      ..writeln('- Pertanyaan lanjutan 3')
      ..writeln('<<END_SARAN>>')
      ..writeln('')
      ..writeln('=== RINGKASAN PENJUALAN & LABA (${branch.nama}) ===')
      ..writeln('- Hari ini: $todayCount transaksi lunas | Omzet: ${fmtRp(todayRevenue)} | Estimasi HPP: ${fmtRp(todayHpp)} | Laba Kotor: ${fmtRp(todayProfit)}')
      ..writeln('- 7 hari terakhir: $count7d transaksi lunas | Omzet: ${fmtRp(rev7d)} | Laba Kotor: ${fmtRp(rev7d - hpp7d)}')
      ..writeln('- 30 hari terakhir: $count30d transaksi lunas | Omzet: ${fmtRp(rev30d)} | Estimasi HPP: ${fmtRp(hpp30d)} | Laba Kotor: ${fmtRp(profit30d)} (Margin ${margin30d.toStringAsFixed(1)}%)')
      ..writeln('- Transaksi batal/void (30 hari): $voidedOrders30d')
      ..writeln('- Channel order 30 hari: Kasir Walk-in $walkIn30d | Aplikasi HP $appMobile30d')
      ..writeln('- Metode bayar 30 hari: ${methodRevenue30d.isEmpty ? "Belum ada data" : methodRevenue30d.entries.map((e) => "${e.key}: ${fmtRp(e.value)}").join(", ")}')
      ..writeln('- Antrean aktif saat ini: ${waitingCashierOrders.length} menunggu bayar di kasir, $baristaQueueCount sedang diproses/antre barista')
      ..writeln('')
      ..writeln('=== KATALOG MENU & PROFITABILITAS ===')
      ..writeln('- Total menu cabang: ${branchMenus.length} (Diskon: $discountedMenuCount, Habis/tidak bisa dipesan: $unavailableMenuCount, Belum ada resep HPP: $missingRecipeCount)')
      ..writeln('- Top 5 menu terlaris (30 hari): ${top5Menus.isEmpty ? "Belum ada penjualan" : top5Menus.map((e) => "${e.key} (${e.value}x, ${fmtRp(productRev30d[e.key] ?? 0)})").join("; ")}')
      ..writeln('- 5 menu paling sepi (30 hari): ${slowestMenus.isEmpty ? "-" : slowestMenus.take(5).map((e) => "${e.name} (${e.qty}x)").join("; ")}')
      ..writeln('- 5 menu margin HPP terendah: ${lowestMarginMenus.isEmpty ? "-" : lowestMarginMenus.map((e) => "${e.name} (Jual ${fmtRp(e.price)}, HPP ${fmtRp(e.hpp)}, Margin ${e.marginPct.toStringAsFixed(1)}%)").join("; ")}')
      ..writeln('- 5 menu margin HPP tertinggi: ${highestMarginMenus.isEmpty ? "-" : highestMarginMenus.map((e) => "${e.name} (Margin ${e.marginPct.toStringAsFixed(1)}%)").join("; ")}')
      ..writeln('')
      ..writeln('=== STOK BAHAN BAKU & KEMASAN ===')
      ..writeln('- Total item stok: ${branchInventory.length} | Estimasi nilai persediaan: ${fmtRp(totalStockValue)}')
      ..writeln('- Stok HABIS (${outOfStockItems.length}): ${outOfStockItems.isEmpty ? "Tidak ada" : outOfStockItems.take(10).map((i) => "${i.namaBahan} (0 ${i.satuan}, min ${i.batasMinimum.toStringAsFixed(0)})").join("; ")}')
      ..writeln('- Stok MENIPIS (${lowStockOnlyItems.length}): ${lowStockOnlyItems.isEmpty ? "Tidak ada" : lowStockOnlyItems.take(10).map((i) => "${i.namaBahan} (${i.stokSaatIni.toStringAsFixed(0)}/${i.batasMinimum.toStringAsFixed(0)} ${i.satuan})").join("; ")}')
      ..writeln('')
      ..writeln('=== PELANGGAN ===')
      ..writeln('- Total member terdaftar: ${registeredCustomers.length}')
      ..writeln('- Top 5 pelanggan 30 hari: ${topCustomers.isEmpty ? "Belum ada data member" : topCustomers.take(5).map((c) => "${c.name} (${c.count}x, ${fmtRp(c.total)})").join("; ")}');

    return ManagerCafeContextSnapshot(
      branchName: branch.nama,
      cafeName: settings.namaKafe,
      todayRevenue: todayRevenue,
      todayOrdersCount: todayCount,
      last30dRevenue: rev30d,
      last30dProfit: profit30d,
      last30dMarginPercent: margin30d,
      lowStockCount: lowStockOnlyItems.length,
      outOfStockCount: outOfStockItems.length,
      totalMenusCount: branchMenus.length,
      topMenuName: topMenuName,
      topMenuQty: topMenuQty,
      waitingCashierCount: waitingCashierOrders.length,
      baristaQueueCount: baristaQueueCount,
      registeredCustomerCount: registeredCustomers.length,
      systemPrompt: buf.toString(),
      generatedAt: now,
    );
  }
}
