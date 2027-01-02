import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../services/image_picker_helper.dart';
import '../services/media_upload_service.dart';
import '../theme/pos_theme.dart';
import 'relation_blocked_dialog.dart';

typedef ImageBase64Picker = Future<String?> Function();

Future<String?> showPhotoNamePromptDialog(
  BuildContext context, {
  required String dataUri,
  String title = 'Simpan Foto ke Database',
  String initialName = '',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _PhotoNamePromptDialog(
      dataUri: dataUri,
      title: title,
      initialName: initialName,
    ),
  );
}

class _PhotoNamePromptDialog extends StatefulWidget {
  const _PhotoNamePromptDialog({
    required this.dataUri,
    required this.title,
    this.initialName = '',
  });

  final String dataUri;
  final String title;
  final String initialName;

  @override
  State<_PhotoNamePromptDialog> createState() => _PhotoNamePromptDialogState();
}

class _PhotoNamePromptDialogState extends State<_PhotoNamePromptDialog> {
  late final TextEditingController _nameCtrl = TextEditingController(
    text: widget.initialName,
  );

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: SizedBox(
              height: 130,
              width: 160,
              child: CafeImageView(source: widget.dataUri, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _nameCtrl,
            autofocus: true,
            inputFormatters: InputValidators.maxLength(60),
            decoration: const InputDecoration(
              labelText: 'Nama Foto',
              hintText: 'Mis. Es Kopi Susu Mayra',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _nameCtrl.text.trim().isEmpty
                ? 'Foto ${DateTime.now().millisecondsSinceEpoch}'
                : _nameCtrl.text.trim(),
          ),
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}

Future<String?> showMediaGalleryDialog(
  BuildContext context, {
  CafeSettings settings = const CafeSettings(),
  List<MenuItemModel> menus = const [],
  MediaRepository? mediaRepo,
  List<MediaImageItem>? initialMedia,
  String activeBranchId = '',
  bool pickerMode = true,
  String suggestedName = '',
  ImageBase64Picker? onPickImage,
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => MediaGalleryDialog(
      settings: settings,
      menus: menus,
      mediaRepo: mediaRepo,
      initialMedia: initialMedia,
      activeBranchId: activeBranchId,
      pickerMode: pickerMode,
      suggestedName: suggestedName,
      onPickImage: onPickImage,
    ),
  );
}

class MediaGalleryDialog extends StatefulWidget {
  const MediaGalleryDialog({
    super.key,
    this.settings = const CafeSettings(),
    this.menus = const [],
    this.mediaRepo,
    this.initialMedia,
    this.activeBranchId = '',
    this.pickerMode = true,
    this.suggestedName = '',
    this.onPickImage,
  });

  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final String activeBranchId;
  final bool pickerMode;
  final String suggestedName;
  final ImageBase64Picker? onPickImage;

  @override
  State<MediaGalleryDialog> createState() => _MediaGalleryDialogState();
}

class _MediaGalleryDialogState extends State<MediaGalleryDialog> {
  final _searchCtrl = TextEditingController();

  MediaRepository? _ownedRepo;
  late List<MediaImageItem> _localItems;
  bool _uploading = false;
  String? _errorMsg;

  MediaRepository? get _repo {
    if (widget.mediaRepo != null) return widget.mediaRepo;
    if (widget.initialMedia != null) return null;
    return _ownedRepo ??= MediaRepository();
  }

  @override
  void initState() {
    super.initState();
    _localItems = List<MediaImageItem>.from(widget.initialMedia ?? const []);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadNewPhoto() async {
    setState(() {
      _uploading = true;
      _errorMsg = null;
    });
    try {
      String? rawBase64;
      String pickedFileLabel = '';
      if (widget.onPickImage != null) {
        rawBase64 = await widget.onPickImage!();
      } else {
        final picked = await pickImageWithMeta(maxDimension: 640);
        rawBase64 = picked?.base64;
        pickedFileLabel = picked?.suggestedLabel ?? '';
      }
      if (rawBase64 == null || rawBase64.trim().isEmpty || !mounted) return;

      final dataUri = rawBase64.trim().startsWith('data:image/')
          ? rawBase64.trim()
          : 'data:image/jpeg;base64,${rawBase64.trim()}';

      final defaultLabel = widget.suggestedName.trim().isNotEmpty
          ? widget.suggestedName.trim()
          : pickedFileLabel;
      final label = await showPhotoNamePromptDialog(
        context,
        dataUri: dataUri,
        initialName: defaultLabel,
      );
      if (label == null || !mounted) return;

      final uploadEndpoint = widget.settings.mediaUploadUrl.trim().isNotEmpty
          ? widget.settings.mediaUploadUrl.trim()
          : CafeSettings.defaultMediaUploadUrl;
      final uploadedServerUrl = await MediaUploadService.uploadImage(
        uploadUrl: uploadEndpoint,
        fileName: label,
        base64Data: dataUri,
      );
      final storedUrl = uploadedServerUrl ?? dataUri;

      final item = MediaImageItem(
        imageId: '',
        nama: label,
        url: storedUrl,
        branchId: widget.activeBranchId.trim(),
        createdAt: DateTime.now(),
      );
      final repo = _repo;
      if (repo != null) {
        await repo.upsertMediaImage(item);
      } else {
        setState(() {
          _localItems.insert(
            0,
            item.copyWith(
              imageId: 'media_${DateTime.now().microsecondsSinceEpoch}',
            ),
          );
        });
      }
      if (!mounted) return;
      if (widget.pickerMode) {
        Navigator.pop(context, storedUrl);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = 'Gagal mengunggah foto: $e');
      }
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deleteImage(MediaImageItem item) async {
    final check = RelationGuards.checkMediaDelete(
      imageUrl: item.url,
      imageName: item.nama,
      menus: widget.menus,
      settings: widget.settings,
    );
    if (check.hasRelations) {
      await showRelationBlockedDialog(
        context,
        title: 'Foto Tidak Dapat Dihapus',
        message: check.message,
      );
      return;
    }

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus Foto dari Database?'),
        content: Text('Hapus "${item.nama}" dari daftar galeri database?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final uploadEndpoint = widget.settings.mediaUploadUrl.trim().isNotEmpty
          ? widget.settings.mediaUploadUrl.trim()
          : CafeSettings.defaultMediaUploadUrl;
      if (item.url.startsWith('http://') || item.url.startsWith('https://')) {
        await MediaUploadService.deleteImage(
          uploadUrl: uploadEndpoint,
          imageUrl: item.url,
        );
      }

      final repo = _repo;
      if (repo != null) {
        await repo.deleteMediaImage(item.imageId);
      } else if (mounted) {
        setState(() {
          _localItems.removeWhere((m) => m.imageId == item.imageId);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMsg = 'Gagal menghapus foto: $e');
      }
    }
  }

  Widget _buildGrid(List<MediaImageItem> items) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = items.where((item) {
      if (q.isEmpty) return true;
      return item.nama.toLowerCase().contains(q);
    }).toList();

    if (filtered.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            items.isEmpty
                ? 'Belum ada foto di database.\nKlik "Upload Foto Baru" untuk menambahkan foto dari perangkat.'
                : 'Tidak ada foto yang cocok dengan "$q".',
            textAlign: TextAlign.center,
            style: const TextStyle(color: PosColors.mutedText),
          ),
        ),
      );
    }

    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 185,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.88,
      ),
      itemCount: filtered.length,
      itemBuilder: (_, idx) {
        final item = filtered[idx];
        return Material(
          color: Colors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: PosColors.border),
          ),
          child: InkWell(
            onTap: widget.pickerMode
                ? () => Navigator.pop(context, item.url)
                : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      CafeImageView(
                        source: item.url,
                        fit: BoxFit.cover,
                        cacheWidth: 260,
                        fallback: Container(
                          color: PosColors.softCream,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.broken_image_outlined,
                            color: PosColors.mutedText,
                          ),
                        ),
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.55),
                          shape: const CircleBorder(),
                          child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: () => _deleteImage(item),
                            child: const Padding(
                              padding: EdgeInsets.all(5),
                              child: Icon(
                                Icons.delete_outline,
                                size: 15,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
                  child: Text(
                    item.nama,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = _repo;

    return Dialog(
      backgroundColor: const Color(0xFFFBF7F2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 740, maxHeight: 650),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.photo_library_outlined,
                    color: PosColors.caramel,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.pickerMode
                          ? 'Pilih Foto dari Database'
                          : 'Lihat Semua Foto',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: PosColors.espresso,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: _uploading ? null : _uploadNewPhoto,
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: Text(
                      _uploading ? 'Mengunggah...' : 'Upload Foto Baru',
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: const TextStyle(
                    fontSize: 12,
                    color: PosColors.danger,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: _searchCtrl,
                inputFormatters: InputValidators.searchQuery(maxLength: 80),
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Cari nama foto...',
                  prefixIcon: Icon(Icons.search),
                  filled: true,
                  fillColor: Colors.white,
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: repo != null
                    ? StreamBuilder<List<MediaImageItem>>(
                        stream: repo.watchMediaImages(),
                        builder: (context, snap) {
                          if (snap.connectionState == ConnectionState.waiting &&
                              !snap.hasData) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          return _buildGrid(snap.data ?? const []);
                        },
                      )
                    : _buildGrid(_localItems),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
