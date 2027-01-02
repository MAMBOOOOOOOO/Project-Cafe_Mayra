import 'package:cafe_mayra_core/cafe_mayra_core.dart';
import 'package:flutter/material.dart';
import '../services/image_picker_helper.dart';
import '../services/media_upload_service.dart';
import '../theme/pos_theme.dart';
import '../widgets/media_gallery_dialog.dart';
import '../widgets/relation_blocked_dialog.dart';

class MediaGalleryPage extends StatefulWidget {
  const MediaGalleryPage({
    super.key,
    required this.settings,
    required this.menus,
    this.activeBranchId = '',
    this.mediaRepo,
    this.initialMedia,
    this.onPickImage,
  });

  final CafeSettings settings;
  final List<MenuItemModel> menus;
  final String activeBranchId;
  final MediaRepository? mediaRepo;
  final List<MediaImageItem>? initialMedia;
  final ImageBase64Picker? onPickImage;

  @override
  State<MediaGalleryPage> createState() => _MediaGalleryPageState();
}

class _MediaGalleryPageState extends State<MediaGalleryPage> {
  final _searchCtrl = TextEditingController();
  MediaRepository? _ownedRepo;
  late List<MediaImageItem> _localItems;
  bool _uploading = false;
  MediaImageItem? _selectedPreview;

  MediaRepository? get _repo {
    if (widget.mediaRepo != null) return widget.mediaRepo;
    if (widget.initialMedia != null) return null;
    return _ownedRepo ??= MediaRepository();
  }

  @override
  void initState() {
    super.initState();
    _localItems = List<MediaImageItem>.from(widget.initialMedia ?? const []);
    if (_localItems.isNotEmpty) {
      _selectedPreview = _localItems.first;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _uploadOrReplacePhoto([MediaImageItem? existing]) async {
    setState(() => _uploading = true);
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

      final label = await showPhotoNamePromptDialog(
        context,
        dataUri: dataUri,
        title: existing == null ? 'Simpan Foto Baru' : 'Perbarui Foto',
        initialName: existing?.nama ?? pickedFileLabel,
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

      final nextItem = MediaImageItem(
        imageId: existing?.imageId ?? '',
        nama: label,
        url: storedUrl,
        branchId: existing?.branchId ?? widget.activeBranchId.trim(),
        createdAt: existing?.createdAt ?? DateTime.now(),
      );

      final repo = _repo;
      if (repo != null) {
        final saved = await repo.upsertMediaImage(nextItem);
        if (mounted) setState(() => _selectedPreview = saved);
      } else {
        setState(() {
          if (existing == null) {
            final created = nextItem.copyWith(
              imageId: 'media_${DateTime.now().microsecondsSinceEpoch}',
            );
            _localItems.insert(0, created);
            _selectedPreview = created;
          } else {
            final idx =
                _localItems.indexWhere((i) => i.imageId == existing.imageId);
            if (idx >= 0) _localItems[idx] = nextItem;
            _selectedPreview = nextItem;
          }
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.sage,
          content: Text('Foto "$label" tersimpan di database.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal mengunggah foto: $e'),
        ),
      );
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _deletePhoto(MediaImageItem item) async {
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
        title: const Text('Hapus Foto?'),
        content: Text('Hapus "${item.nama}" dari database foto?'),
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
          if (_selectedPreview?.imageId == item.imageId) {
            _selectedPreview =
                _localItems.isNotEmpty ? _localItems.first : null;
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: PosColors.danger,
          content: Text('Gagal menghapus foto: $e'),
        ),
      );
    }
  }

  Widget _buildTopUploadCard(MediaImageItem? featured) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: PosColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final narrow = c.maxWidth < 600;
          final preview = Container(
            width: narrow ? double.infinity : 220,
            height: 148,
            decoration: BoxDecoration(
              color: PosColors.softCream,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: PosColors.border),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(13),
              child: featured != null
                  ? CafeImageView(
                      source: featured.url,
                      fit: BoxFit.cover,
                      cacheWidth: 320,
                    )
                  : const Center(
                      child: Icon(
                        Icons.photo_camera_outlined,
                        size: 44,
                        color: PosColors.caramel,
                      ),
                    ),
            ),
          );

          final infoAndActions = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Foto',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: PosColors.espresso,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Gunakan PNG atau JPG yang jelas. Foto yang di-upload tersimpan di database sehingga Anda bisa langsung memilihnya di Katalog Menu dan Layar ke-2 tanpa menggunakan URL.',
                style: TextStyle(
                  fontSize: 13,
                  color: PosColors.mutedText,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed:
                        _uploading ? null : () => _uploadOrReplacePhoto(),
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: Text(_uploading ? 'Mengunggah...' : 'Upload Foto'),
                  ),
                  if (featured != null) ...[
                    OutlinedButton(
                      onPressed: _uploading
                          ? null
                          : () => _uploadOrReplacePhoto(featured),
                      child: const Text('Ubah'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosColors.danger,
                      ),
                      onPressed: () => _deletePhoto(featured),
                      child: const Text('Hapus'),
                    ),
                  ],
                ],
              ),
            ],
          );

          if (narrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [preview, const SizedBox(height: 14), infoAndActions],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              preview,
              const SizedBox(width: 20),
              Expanded(child: infoAndActions),
            ],
          );
        },
      ),
    );
  }

  Widget _buildContent(List<MediaImageItem> items) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = items.where((item) {
      if (q.isEmpty) return true;
      return item.nama.toLowerCase().contains(q);
    }).toList();
    final featured = _selectedPreview != null &&
            items.any((i) => i.imageId == _selectedPreview!.imageId)
        ? items.firstWhere((i) => i.imageId == _selectedPreview!.imageId)
        : (items.isNotEmpty ? items.first : null);

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Lihat Foto & Galeri Database',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          _buildTopUploadCard(featured),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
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
              ),
              const SizedBox(width: 12),
              Text(
                '${filtered.length} Foto',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: PosColors.mutedText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      items.isEmpty
                          ? 'Belum ada foto. Klik "Upload Foto" di atas untuk menambahkan.'
                          : 'Foto tidak ditemukan.',
                      style: const TextStyle(color: PosColors.mutedText),
                    ),
                  )
                : GridView.builder(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 220,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.85,
                    ),
                    itemCount: filtered.length,
                    itemBuilder: (_, idx) {
                      final item = filtered[idx];
                      final isSelected = featured?.imageId == item.imageId;
                      return Material(
                        color: Colors.white,
                        clipBehavior: Clip.antiAlias,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: isSelected
                                ? PosColors.caramel
                                : PosColors.border,
                            width: isSelected ? 1.8 : 1,
                          ),
                        ),
                        child: InkWell(
                          onTap: () => setState(() => _selectedPreview = item),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: CafeImageView(
                                  source: item.url,
                                  fit: BoxFit.cover,
                                  cacheWidth: 320,
                                ),
                              ),
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(10, 8, 10, 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        item.nama,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Ubah',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.edit_outlined,
                                        size: 17,
                                      ),
                                      onPressed: () =>
                                          _uploadOrReplacePhoto(item),
                                    ),
                                    IconButton(
                                      tooltip: 'Hapus',
                                      visualDensity: VisualDensity.compact,
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 17,
                                        color: PosColors.danger,
                                      ),
                                      onPressed: () => _deletePhoto(item),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = _repo;
    if (repo == null) {
      return _buildContent(_localItems);
    }
    return StreamBuilder<List<MediaImageItem>>(
      stream: repo.watchMediaImages(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        return _buildContent(snap.data ?? const []);
      },
    );
  }
}
