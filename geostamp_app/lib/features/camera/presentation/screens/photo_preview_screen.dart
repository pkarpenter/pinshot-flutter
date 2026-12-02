import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../services/media_service.dart';
import '../../../settings/providers/settings_provider.dart';

/// Full-screen result preview of a captured & stamped photo.
///
/// Supports immediate Save to Gallery, Retake, Share, and Delete.
class PhotoPreviewScreen extends ConsumerStatefulWidget {
  const PhotoPreviewScreen({
    super.key,
    required this.photoPath,
    this.initialSaved = false,
  });

  final String photoPath;
  final bool initialSaved;

  @override
  ConsumerState<PhotoPreviewScreen> createState() => _PhotoPreviewScreenState();
}

class _PhotoPreviewScreenState extends ConsumerState<PhotoPreviewScreen> {
  final MediaService _mediaService = MediaService();
  late bool _isSaved;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _isSaved = widget.initialSaved;
  }

  Future<void> _save() async {
    if (_isSaving || _isSaved) return;
    setState(() {
      _isSaving = true;
    });

    try {
      await _mediaService.saveToGallery(widget.photoPath);
      final String thumbPath =
          await _mediaService.persistLatestThumbnailCopy(widget.photoPath);
      await ref.read(settingsProvider.notifier).setLastPhotoPath(thumbPath);

      if (!mounted) return;
      setState(() {
        _isSaved = true;
        _isSaving = false;
      });
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Photo saved to gallery'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save: $e')),
      );
    }
  }

  void _retake() {
    if (!_isSaved) {
      _deleteFileQuietly(widget.photoPath);
    }
    Navigator.of(context).pop();
  }

  Future<void> _share(BuildContext buttonContext) async {
    try {
      final RenderObject? renderObject = buttonContext.findRenderObject();
      Rect? origin;
      if (renderObject is RenderBox && renderObject.hasSize) {
        origin = renderObject.localToGlobal(Offset.zero) & renderObject.size;
      }

      await Share.shareXFiles(
        <XFile>[XFile(widget.photoPath)],
        text: 'Captured with Pinshot',
        sharePositionOrigin: origin,
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Share failed: $e')),
      );
    }
  }

  Future<void> _delete() async {
    _deleteFileQuietly(widget.photoPath);

    final String? lastThumb = ref.read(settingsProvider).lastPhotoPath;
    if (lastThumb == widget.photoPath) {
      await ref.read(settingsProvider.notifier).setLastPhotoPath(null);
    }

    if (!mounted) return;
    Navigator.of(context).pop();
  }

  void _deleteFileQuietly(String path) {
    try {
      final File file = File(path);
      if (file.existsSync()) {
        file.deleteSync();
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          InteractiveViewer(
            minScale: 0.8,
            maxScale: 4.0,
            child: Center(
              child: Image.file(
                File(widget.photoPath),
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.broken_image_rounded,
                          color: Colors.white38,
                          size: 48,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Could not load photo',
                          style: TextStyle(color: Colors.white38),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),

          // Top bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                child: Row(
                  children: <Widget>[
                    Material(
                      color: const Color.fromRGBO(0, 0, 0, 0.45),
                      shape: const CircleBorder(),
                      child: IconButton(
                        icon: const Icon(
                          Icons.arrow_back_rounded,
                          color: Colors.white,
                        ),
                        tooltip: 'Back to Camera',
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                    const Spacer(),
                    if (_isSaved)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color.fromRGBO(46, 125, 50, 0.88),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Icon(
                              Icons.check_circle_rounded,
                              color: Colors.white,
                              size: 16,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Saved',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),

          // Bottom action bar
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[Colors.transparent, Colors.black87],
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: <Widget>[
                    _ActionButton(
                      icon: Icons.refresh_rounded,
                      label: 'Retake',
                      onTap: _retake,
                    ),
                    _ActionButton(
                      icon: _isSaved
                          ? Icons.check_rounded
                          : Icons.save_alt_rounded,
                      label: _isSaved
                          ? 'Saved'
                          : (_isSaving ? 'Saving...' : 'Save'),
                      onTap: (_isSaved || _isSaving) ? null : _save,
                      highlighted: !_isSaved,
                    ),
                    Builder(
                      builder: (BuildContext btnContext) => _ActionButton(
                        icon: Icons.share_rounded,
                        label: 'Share',
                        onTap: () => _share(btnContext),
                      ),
                    ),
                    _ActionButton(
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      onTap: _delete,
                      destructive: true,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    this.onTap,
    this.highlighted = false,
    this.destructive = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool highlighted;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final Color color = onTap == null
        ? Colors.white38
        : destructive
            ? AppTheme.recordColor
            : highlighted
                ? AppTheme.accentColor
                : Colors.white;

    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: highlighted
                  ? const Color.fromRGBO(0, 210, 255, 0.16)
                  : const Color.fromRGBO(255, 255, 255, 0.12),
              shape: BoxShape.circle,
              border: highlighted
                  ? Border.all(color: AppTheme.accentColor, width: 1.5)
                  : null,
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
