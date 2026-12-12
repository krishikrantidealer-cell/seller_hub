import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:http/http.dart' as http;
import '../../../core/constants/api_endpoints.dart';
import '../../../core/network/api_exception.dart';
import '../../../logic/auth/auth_bloc.dart';
import '../../../logic/order/order_bloc.dart';

class BannersView extends StatefulWidget {
  final bool isWide;

  const BannersView({super.key, this.isWide = true});

  @override
  State<BannersView> createState() => _BannersViewState();
}

class _BannersViewState extends State<BannersView> {
  bool _isLoading = true;
  bool _isReordering = false;
  String? _errorMessage;
  List<Map<String, dynamic>> _banners = const [];

  @override
  void initState() {
    super.initState();
    _loadBanners();
  }

  Future<void> _loadBanners() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final api = context.read<OrderBloc>().apiClient;
      final res = await api.get(ApiEndpoints.adminBanners, requiresAuth: true);
      final data = res['data'];
      final list = data is List
          ? data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
          : <Map<String, dynamic>>[];
      if (mounted) {
        setState(() {
          _banners = list;
          _isLoading = false;
        });
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = e.toString();
        });
      }
    }
  }

  Future<void> _applyReorder(int oldIndex, int newIndex) async {
    if (_isReordering || _banners.length < 2) return;
    if (oldIndex < newIndex) newIndex -= 1;
    if (oldIndex == newIndex ||
        oldIndex < 0 ||
        oldIndex >= _banners.length ||
        newIndex < 0 ||
        newIndex >= _banners.length) {
      return;
    }

    final previous = _banners.map((e) => Map<String, dynamic>.from(e)).toList();
    final updated = _banners.map((e) => Map<String, dynamic>.from(e)).toList();
    final moved = updated.removeAt(oldIndex);
    updated.insert(newIndex, moved);
    for (var i = 0; i < updated.length; i++) {
      updated[i]['sortOrder'] = i + 1;
    }

    setState(() {
      _banners = updated;
      _isReordering = true;
    });

    try {
      final api = context.read<OrderBloc>().apiClient;
      final orderedIds = updated.map((b) => b['id'].toString()).toList();
      final res = await api.put(
        ApiEndpoints.adminBannersReorder,
        body: {'orderedIds': orderedIds},
        requiresAuth: true,
      );
      final data = res['data'];
      if (mounted && data is List) {
        setState(() {
          _banners = data.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        });
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 2),
            content: Text('Banner order saved & synced live to website!'),
            backgroundColor: Color(0xFF059669),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _banners = previous);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save banner order: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isReordering = false);
    }
  }

  bool _isVideoName(String? name) {
    if (name == null) return false;
    final lower = name.toLowerCase();
    return lower.endsWith('.mp4') || lower.endsWith('.webm') || lower.endsWith('.mov');
  }

  String _mediaContentType(String name) {
    final lower = name.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.mp4')) return 'video/mp4';
    if (lower.endsWith('.webm')) return 'video/webm';
    if (lower.endsWith('.mov')) return 'video/quicktime';
    return 'image/jpeg';
  }

  Future<void> _uploadBannerMedia(
    dynamic api,
    String bannerId,
    Uint8List bytes,
    String fileName,
  ) async {
    final ct = _mediaContentType(fileName);
    final isVideo = _isVideoName(fileName);
    // Cloud Run has a 32 MB HTTP request body limit; upload videos and large files directly to GCS.
    if (isVideo || bytes.length > 10 * 1024 * 1024) {
      final urlRes = await api.post(
        ApiEndpoints.adminBannerUploadUrl(bannerId),
        body: {'fileName': fileName, 'contentType': ct},
        requiresAuth: true,
      );
      final data = Map<String, dynamic>.from(urlRes['data'] as Map);
      final uploadUrl = data['uploadUrl'].toString();
      final storageUri = data['storageUri'].toString();
      final resolvedCt = (data['contentType'] ?? ct).toString();
      final mediaType = (data['mediaType'] ?? (isVideo ? 'VIDEO' : 'IMAGE')).toString();

      final putRes = await http.put(
        Uri.parse(uploadUrl),
        headers: {'Content-Type': resolvedCt},
        body: bytes,
      );
      if (putRes.statusCode < 200 || putRes.statusCode >= 300) {
        throw Exception('Direct storage upload failed (HTTP ${putRes.statusCode})');
      }

      await api.post(
        ApiEndpoints.adminBannerConfirmMedia(bannerId),
        body: {'storageUri': storageUri, 'mediaType': mediaType},
        requiresAuth: true,
      );
      return;
    }

    await api.postMultipart(
      ApiEndpoints.adminBannerImage(bannerId),
      fileFieldName: 'file',
      fileBytes: bytes,
      fileName: fileName,
      contentType: ct,
      requiresAuth: true,
    );
  }

  Future<void> _pickAndUploadImage(String bannerId) async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'mp4', 'webm', 'mov'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      final Uint8List bytes = await file.readAsBytes();
      if (bytes.isEmpty) return;

      final isVideo = _isVideoName(file.name);

      if (!mounted) return;
      final api = context.read<OrderBloc>().apiClient;
      await _uploadBannerMedia(api, bannerId, bytes, file.name);
      await _loadBanners();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            duration: const Duration(seconds: 3),
            content: Text(isVideo
                ? 'Banner video uploaded & pushed live to website!'
                : 'Banner image uploaded & pushed live to website!'),
            backgroundColor: const Color(0xFF059669),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Media upload failed: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Future<void> _toggleBanner(String bannerId) async {
    try {
      final api = context.read<OrderBloc>().apiClient;
      await api.patch(ApiEndpoints.adminBannerToggle(bannerId), requiresAuth: true);
      await _loadBanners();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to toggle banner: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Future<void> _deleteBanner(String bannerId) async {
    try {
      final api = context.read<OrderBloc>().apiClient;
      await api.delete(ApiEndpoints.adminBannerById(bannerId), requiresAuth: true);
      await _loadBanners();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            duration: Duration(seconds: 3),
            content: Text('Banner deleted & removed from website!'),
            backgroundColor: Color(0xFF059669),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Delete failed: $e'),
            backgroundColor: const Color(0xFFDC2626),
          ),
        );
      }
    }
  }

  Future<void> _openBannerDialog({Map<String, dynamic>? existing}) async {
    final titleCtrl = TextEditingController(text: existing?['title']?.toString() ?? '');
    final subtitleCtrl = TextEditingController(text: existing?['subtitle']?.toString() ?? '');
    final tagCtrl = TextEditingController(text: existing?['tag']?.toString() ?? '');
    final ctaCtrl = TextEditingController(text: existing?['buttonText']?.toString() ?? '');
    final sortCtrl = TextEditingController(text: (existing?['sortOrder'] ?? _banners.length).toString());
    bool isActive = existing?['active'] ?? true;
    bool isMuted = existing?['muted'] ?? true;
    Uint8List? pickedBytes;
    String? pickedFileName;
    bool saving = false;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF161E2E) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dlgCtx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          title: Text(
            existing == null ? 'Create Hero Carousel Banner' : 'Edit Hero Carousel Banner',
            style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w800, color: textPrimary),
          ),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  OutlinedButton.icon(
                    onPressed: saving
                        ? null
                        : () async {
                            final files = await FilePicker.pickFiles(
                              type: FileType.custom,
                              allowedExtensions: ['png', 'jpg', 'jpeg', 'webp', 'mp4', 'webm', 'mov'],
                            );
                            if (files.isNotEmpty) {
                              final f = files.first;
                              final b = await f.readAsBytes();
                              if (b.isNotEmpty) {
                                setDlgState(() {
                                  pickedBytes = b;
                                  pickedFileName = f.name;
                                });
                              }
                            }
                          },
                    icon: Icon(
                      _isVideoName(pickedFileName) ? Icons.videocam_outlined : Icons.perm_media_outlined,
                      size: 18,
                    ),
                    label: Text(
                      pickedFileName != null
                          ? 'Selected: $pickedFileName'
                          : (existing?['imageUrl'] != null
                              ? 'Replace Banner Image / Video (MP4, WebM, PNG, JPG)'
                              : 'Upload Banner Image or Video * (MP4, WebM, PNG, JPG)'),
                    ),
                  ),
                  if (pickedBytes != null) ...[
                    const SizedBox(height: 10),
                    if (_isVideoName(pickedFileName))
                      Container(
                        height: 90,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0F172A),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 34),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Video ready to upload: ${pickedFileName ?? ''}\n(${(pickedBytes!.length / (1024 * 1024)).toStringAsFixed(1)} MB)',
                                style: const TextStyle(color: Colors.white, fontSize: 12),
                              ),
                            ),
                            IconButton(
                              tooltip: isMuted ? 'Muted by default (click to unmute)' : 'Sound on by default (click to mute)',
                              onPressed: () => setDlgState(() => isMuted = !isMuted),
                              icon: Icon(
                                isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.memory(pickedBytes!, height: 110, fit: BoxFit.cover),
                      ),
                  ],
                  if (_isVideoName(pickedFileName) || (pickedFileName == null && existing?['mediaType'] == 'VIDEO')) ...[
                    const SizedBox(height: 6),
                    SwitchListTile(
                      value: isMuted,
                      onChanged: saving ? null : (v) => setDlgState(() => isMuted = v),
                      title: const Text('Mute Video by Default (recommended for autoplay)', style: TextStyle(fontSize: 13)),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Headline Title (optional if image has text)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: subtitleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Subtitle / Offer Text',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: tagCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Badge Tag (e.g. SPECIAL OFFER)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: ctaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Button Text (e.g. Shop Now)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: sortCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Sort Order',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: SwitchListTile(
                          value: isActive,
                          onChanged: (v) => setDlgState(() => isActive = v),
                          title: const Text('Active on Website'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.of(dlgCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setDlgState(() => saving = true);
                      try {
                        final api = context.read<OrderBloc>().apiClient;
                        final payload = {
                          'title': titleCtrl.text.trim(),
                          'subtitle': subtitleCtrl.text.trim(),
                          'tag': tagCtrl.text.trim(),
                          'buttonText': ctaCtrl.text.trim(),
                          'sortOrder': int.tryParse(sortCtrl.text.trim()) ?? 0,
                          'active': isActive,
                          'muted': isMuted,
                        };
                        String bannerId;
                        if (existing == null) {
                          final created = await api.post(
                            ApiEndpoints.adminBanners,
                            body: payload,
                            requiresAuth: true,
                          );
                          bannerId = (created['data'] as Map)['id'].toString();
                        } else {
                          bannerId = existing['id'].toString();
                          await api.put(
                            ApiEndpoints.adminBannerById(bannerId),
                            body: payload,
                            requiresAuth: true,
                          );
                        }
                        if (pickedBytes != null && pickedFileName != null) {
                          await _uploadBannerMedia(api, bannerId, pickedBytes!, pickedFileName!);
                        }
                        if (dlgCtx.mounted) Navigator.of(dlgCtx).pop();
                        await _loadBanners();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              duration: Duration(seconds: 3),
                              content: Text('Banner saved & synced live to website!'),
                              backgroundColor: Color(0xFF059669),
                            ),
                          );
                        }
                      } catch (e) {
                        setDlgState(() => saving = false);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Save failed: $e'),
                              backgroundColor: const Color(0xFFDC2626),
                            ),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF059669),
                foregroundColor: Colors.white,
              ),
              child: Text(saving ? 'Saving...' : 'Save & Publish Live'),
            ),
          ],
        ),
      ),
    );
    titleCtrl.dispose();
    subtitleCtrl.dispose();
    tagCtrl.dispose();
    ctaCtrl.dispose();
    sortCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF161E2E) : Colors.white;
    final border = isDark ? const Color(0xFF1F2937) : const Color(0xFFE2E8F0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF0F172A);
    final textSecondary = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final session = context.watch<AuthBloc>().state.session;
    final canManage = session != null && (session.isAdmin || session.hasPermission('CATALOG_MANAGE'));

    return SingleChildScrollView(
      padding: EdgeInsets.symmetric(horizontal: widget.isWide ? 32 : 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Home Carousel Banners',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Changes sync instantly to ebskrishidukaan.com over WebSocket',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      color: textSecondary,
                    ),
                  ),
                ],
              ),
              if (canManage)
                ElevatedButton.icon(
                  onPressed: () => _openBannerDialog(),
                  icon: const Icon(Icons.add_photo_alternate_rounded, size: 17),
                  label: const Text('Add Banner'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF059669),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_errorMessage != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(_errorMessage!, style: const TextStyle(color: Color(0xFF991B1B))),
            )
          else if (_banners.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(36),
              decoration: BoxDecoration(
                color: surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: border),
              ),
              child: Column(
                children: [
                  Icon(Icons.view_carousel_outlined, size: 42, color: textSecondary),
                  const SizedBox(height: 10),
                  Text(
                    'No dynamic banners uploaded yet',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Add your first banner image to replace the default website carousel slides.',
                    style: GoogleFonts.plusJakartaSans(fontSize: 12.5, color: textSecondary),
                  ),
                ],
              ),
            )
          else
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: _banners.length,
              onReorder: (oldIndex, newIndex) {
                if (canManage) _applyReorder(oldIndex, newIndex);
              },
              proxyDecorator: (child, index, animation) {
                return Material(
                  color: Colors.transparent,
                  elevation: 8,
                  borderRadius: BorderRadius.circular(12),
                  child: child,
                );
              },
              itemBuilder: (context, index) {
                final b = _banners[index];
                final id = b['id'].toString();
                final active = b['active'] == true;
                final imageUrl = b['imageUrl']?.toString() ?? '';
                final isVideo = (b['mediaType']?.toString().toUpperCase() == 'VIDEO') || _isVideoName(imageUrl);
                final isMuted = b['muted'] != false;
                final title = b['title']?.toString() ?? '';
                final subtitle = b['subtitle']?.toString() ?? '';
                final displayPos = index + 1;

                return Container(
                  key: ValueKey(id),
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      if (canManage)
                        ReorderableDragStartListener(
                          index: index,
                          enabled: !_isReordering,
                          child: MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: Tooltip(
                              message: 'Drag to reorder',
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Icon(
                                  Icons.drag_indicator_rounded,
                                  color: textSecondary,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: isVideo
                            ? Container(
                                width: 180,
                                height: 82,
                                color: const Color(0xFF0F172A),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 34),
                                    Positioned(
                                      top: 6,
                                      left: 6,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.black54,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: const Text(
                                          'VIDEO',
                                          style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      bottom: 6,
                                      right: 6,
                                      child: Icon(
                                        isMuted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                                        color: Colors.white70,
                                        size: 16,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : (imageUrl.isNotEmpty
                                ? Image.network(
                                    imageUrl,
                                    width: 180,
                                    height: 82,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => Container(
                                      width: 180,
                                      height: 82,
                                      color: const Color(0xFFF1F5F9),
                                      child: const Icon(Icons.broken_image_outlined),
                                    ),
                                  )
                                : Container(
                                    width: 180,
                                    height: 82,
                                    color: const Color(0xFFECFDF5),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.image_outlined, color: Color(0xFF059669)),
                                  )),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: (active ? const Color(0xFF059669) : const Color(0xFF64748B))
                                        .withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    active ? 'LIVE • #$displayPos' : 'HIDDEN • #$displayPos',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: active ? const Color(0xFF059669) : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              title.isNotEmpty ? title : 'Image Banner #$displayPos',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                              ),
                            ),
                            if (subtitle.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: textSecondary),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (canManage) ...[
                        IconButton(
                          tooltip: 'Move Up',
                          onPressed: (_isReordering || index == 0)
                              ? null
                              : () => _applyReorder(index, index - 1),
                          icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                        ),
                        IconButton(
                          tooltip: 'Move Down',
                          onPressed: (_isReordering || index == _banners.length - 1)
                              ? null
                              : () => _applyReorder(index, index + 2),
                          icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                        ),
                        const SizedBox(width: 4),
                        Switch(
                          value: active,
                          onChanged: (_) => _toggleBanner(id),
                          activeThumbColor: const Color(0xFF059669),
                        ),
                        IconButton(
                          tooltip: 'Upload / Replace Image or Video',
                          onPressed: () => _pickAndUploadImage(id),
                          icon: const Icon(Icons.upload_file_rounded, color: Color(0xFF0284C7)),
                        ),
                        IconButton(
                          tooltip: 'Edit Banner',
                          onPressed: () => _openBannerDialog(existing: b),
                          icon: const Icon(Icons.edit_outlined),
                        ),
                        IconButton(
                          tooltip: 'Delete Banner',
                          onPressed: () => _deleteBanner(id),
                          icon: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626)),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}
