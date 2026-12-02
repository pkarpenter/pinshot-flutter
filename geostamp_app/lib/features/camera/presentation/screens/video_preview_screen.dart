import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../services/media_service.dart';
import '../../../settings/providers/settings_provider.dart';

/// Result preview screen for a captured & stamped video.
///
/// Displays a frame thumbnail from the stamped video along with duration,
/// Save to Gallery, Open in Gallery, Share, Retake, and Delete actions.
class VideoPreviewScreen extends ConsumerStatefulWidget {
  const VideoPreviewScreen({
    super.key,
    required this.videoPath,
    this.thumbnailPath,
    this.duration = Duration.zero,
    this.initialSaved = true,
  });

  final String videoPath;
  final String? thumbnailPath;
  final Duration duration;
  final bool initialSaved;

  @override
  ConsumerState<VideoPreviewScreen> createState() => _VideoPreviewScreenState();
}

class _VideoPreviewScreenState extends ConsumerState<VideoPreviewScreen> {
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
      await _mediaService.saveVideoToGallery(widget.videoPath);
      if (widget.thumbnailPath != null &&
          File(widget.thumbnailPath!).existsSync()) {
        final String thumbCopy = await _mediaService
            .persistLatestThumbnailCopy(widget.thumbnailPath!);
        await ref.read(settingsProvider.notifier).setLastPhotoPath(thumbCopy);
      }

      if (!mounted) return;
      setState(() {
        _isSaved = true;
        _isSaving = false;
      });
      HapticFeedback.mediumImpact();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Video saved to gallery'),
          duration: Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save video: $e')),
      );
    }
  }

  Future<void> _openGallery() async {
    try {
      await _mediaService.openDeviceGallery();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open gallery: $e')),
      );
    }
  }

  Future<void> _done() async {
    if (_isSaved) {
      _deleteFileQuietly(widget.videoPath);
    }
    if (widget.thumbnailPath != null) {
      _deleteFileQuietly(widget.thumbnailPath!);
    }
    if (!mounted) return;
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
        <XFile>[XFile(widget.videoPath)],
        text: 'Recorded with Pinshot',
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
    _deleteFileQuietly(widget.videoPath);
    if (widget.thumbnailPath != null) {
      _deleteFileQuietly(widget.thumbnailPath!);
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

  String _fileSizeLabel() {
    try {
      final int bytes = File(widget.videoPath).lengthSync();
      final double mb = bytes / (1024 * 1024);
      return '${mb.toStringAsFixed(1)} MB';
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? thumb = widget.thumbnailPath;
    final bool hasThumb = thumb != null && File(thumb).existsSync();
    final String durationLabel =
        StampDateUtils.formatRecordingDuration(widget.duration);
    final String sizeLabel = _fileSizeLabel();

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Center(
            child: hasThumb
                ? GestureDetector(
                    onTap: _openGallery,
                    child: Stack(
                      alignment: Alignment.center,
                      children: <Widget>[
                        Image.file(
                          File(thumb),
                          fit: BoxFit.contain,
                        ),
                        Container(
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: const Color.fromRGBO(0, 0, 0, 0.62),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white70,
                              width: 2,
                            ),
                          ),
                          child: const Icon(
                            Icons.play_arrow_rounded,
                            color: Colors.white,
                            size: 38,
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      const Icon(
                        Icons.videocam_rounded,
                        color: AppTheme.accentColor,
                        size: 64,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Stamped Video Ready',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _openGallery,
                        icon: const Icon(Icons.play_circle_outline_rounded),
                        label: const Text('Play in Gallery'),
                      ),
                    ],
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
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: const Color.fromRGBO(0, 0, 0, 0.55),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(
                            Icons.videocam_rounded,
                            color: AppTheme.recordColor,
                            size: 16,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            sizeLabel.isNotEmpty
                                ? '$durationLabel • $sizeLabel'
                                : durationLabel,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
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
                    _VideoActionButton(
                      icon: Icons.videocam_outlined,
                      label: 'New Video',
                      onTap: _done,
                    ),
                    _VideoActionButton(
                      icon: _isSaved
                          ? Icons.play_arrow_rounded
                          : Icons.save_alt_rounded,
                      label: _isSaved
                          ? 'Open'
                          : (_isSaving ? 'Saving...' : 'Save'),
                      onTap:
                          _isSaving ? null : (_isSaved ? _openGallery : _save),
                      highlighted: true,
                    ),
                    Builder(
                      builder: (BuildContext btnContext) => _VideoActionButton(
                        icon: Icons.share_rounded,
                        label: 'Share',
                        onTap: () => _share(btnContext),
                      ),
                    ),
                    if (!_isSaved)
                      _VideoActionButton(
                        icon: Icons.delete_outline_rounded,
                        label: 'Discard',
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

class _VideoActionButton extends StatelessWidget {
  const _VideoActionButton({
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
