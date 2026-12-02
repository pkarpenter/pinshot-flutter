import 'dart:io';

import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../providers/camera_provider.dart';

/// Sleek on-screen zoom selector (e.g. `1x`, `2x`, `3x`) plus live zoom readout.
class ZoomControls extends StatelessWidget {
  const ZoomControls({
    super.key,
    required this.minZoom,
    required this.maxZoom,
    required this.currentZoom,
    required this.onSelectZoom,
  });

  final double minZoom;
  final double maxZoom;
  final double currentZoom;
  final ValueChanged<double> onSelectZoom;

  @override
  Widget build(BuildContext context) {
    if (maxZoom <= minZoom + 0.05) {
      return const SizedBox.shrink();
    }

    final List<double> stops = <double>[
      if (minZoom <= 0.7) 0.6,
      1.0,
      if (maxZoom >= 2.0) 2.0,
      if (maxZoom >= 3.0) 3.0,
    ];

    final bool matchesPreset = stops.any(
      (double s) => (s - currentZoom).abs() < 0.08,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(0, 0, 0, 0.50),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color.fromRGBO(255, 255, 255, 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          for (final double stop in stops)
            _ZoomChip(
              label: _formatStop(stop),
              selected: (currentZoom - stop).abs() < 0.08,
              onTap: () => onSelectZoom(stop.clamp(minZoom, maxZoom)),
            ),
          if (!matchesPreset)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Text(
                '${currentZoom.toStringAsFixed(1)}x',
                style: const TextStyle(
                  color: AppTheme.accentColor,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _formatStop(double stop) {
    if (stop == stop.roundToDouble()) {
      return '${stop.toInt()}x';
    }
    return '${stop.toStringAsFixed(1)}x';
  }
}

class _ZoomChip extends StatelessWidget {
  const _ZoomChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accentColor : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Bottom camera controls: Photo/Video mode switch + `[Thumbnail] [Gallery] [ Capture ] [Flip]`.
///
/// The Capture button stays horizontally centered while the Gallery button sits
/// immediately to its left per UX layout requirements.
class CameraControls extends StatelessWidget {
  const CameraControls({
    super.key,
    required this.onCapture,
    this.captureMode = CaptureMode.photo,
    this.onModeChanged,
    this.onFlipCamera,
    this.onGalleryTap,
    this.onLatestPhotoTap,
    this.lastPhotoPath,
    this.isCapturing = false,
    this.isRecording = false,
  });

  final VoidCallback onCapture;
  final CaptureMode captureMode;
  final ValueChanged<CaptureMode>? onModeChanged;
  final VoidCallback? onFlipCamera;
  final VoidCallback? onGalleryTap;
  final VoidCallback? onLatestPhotoTap;
  final String? lastPhotoPath;
  final bool isCapturing;
  final bool isRecording;

  @override
  Widget build(BuildContext context) {
    final bool controlsLocked = isCapturing || isRecording;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ModeSelector(
            mode: captureMode,
            enabled: !controlsLocked,
            onModeChanged: onModeChanged,
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: isRecording ? 0.0 : 1.0,
                  child: IgnorePointer(
                    ignoring: controlsLocked,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: <Widget>[
                        if (lastPhotoPath != null) ...<Widget>[
                          _LatestPhotoThumbnail(
                            photoPath: lastPhotoPath!,
                            onTap: onLatestPhotoTap,
                          ),
                          const SizedBox(width: 10),
                        ],
                        _GalleryIconButton(onTap: onGalleryTap),
                        const SizedBox(width: 22),
                      ],
                    ),
                  ),
                ),
              ),
              _ShutterButton(
                captureMode: captureMode,
                onPressed: isCapturing ? null : onCapture,
                isCapturing: isCapturing,
                isRecording: isRecording,
              ),
              Expanded(
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 160),
                  opacity: isRecording ? 0.0 : 1.0,
                  child: IgnorePointer(
                    ignoring: controlsLocked,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.start,
                      children: <Widget>[
                        const SizedBox(width: 22),
                        _FlipCameraButton(onPressed: onFlipCamera),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({
    required this.mode,
    required this.enabled,
    this.onModeChanged,
  });

  final CaptureMode mode;
  final bool enabled;
  final ValueChanged<CaptureMode>? onModeChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(0, 0, 0, 0.52),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: const Color.fromRGBO(255, 255, 255, 0.14)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _ModeChip(
            key: const ValueKey<String>('mode_photo_chip'),
            label: 'Photo',
            icon: Icons.photo_camera_rounded,
            selected: mode == CaptureMode.photo,
            activeColor: AppTheme.accentColor,
            onTap: enabled ? () => onModeChanged?.call(CaptureMode.photo) : null,
          ),
          _ModeChip(
            key: const ValueKey<String>('mode_video_chip'),
            label: 'Video',
            icon: Icons.videocam_rounded,
            selected: mode == CaptureMode.video,
            activeColor: AppTheme.recordColor,
            onTap: enabled ? () => onModeChanged?.call(CaptureMode.video) : null,
          ),
        ],
      ),
    );
  }
}

class _ModeChip extends StatelessWidget {
  const _ModeChip({
    super.key,
    required this.label,
    required this.icon,
    required this.selected,
    required this.activeColor,
    this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color activeColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color fg = selected
        ? (activeColor == AppTheme.recordColor ? Colors.white : Colors.black)
        : Colors.white70;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? activeColor : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 15, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GalleryIconButton extends StatelessWidget {
  const _GalleryIconButton({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Open Gallery',
      child: Material(
        color: const Color.fromRGBO(255, 255, 255, 0.14),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color.fromRGBO(255, 255, 255, 0.26),
              ),
            ),
            child: const Icon(
              Icons.photo_library_rounded,
              color: Colors.white,
              size: 22,
            ),
          ),
        ),
      ),
    );
  }
}

class _LatestPhotoThumbnail extends StatelessWidget {
  const _LatestPhotoThumbnail({
    required this.photoPath,
    this.onTap,
  });

  final String photoPath;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Latest Photo',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppTheme.accentColor, width: 1.8),
            color: Colors.black38,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.file(
              File(photoPath),
              fit: BoxFit.cover,
              cacheWidth: 120,
              errorBuilder: (_, __, ___) => const Icon(
                Icons.image_rounded,
                color: Colors.white54,
                size: 20,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  const _ShutterButton({
    required this.captureMode,
    required this.onPressed,
    this.isCapturing = false,
    this.isRecording = false,
  });

  final CaptureMode captureMode;
  final VoidCallback? onPressed;
  final bool isCapturing;
  final bool isRecording;

  @override
  Widget build(BuildContext context) {
    final bool isVideo = captureMode == CaptureMode.video;
    final double innerSize = isRecording
        ? 30
        : isCapturing
            ? 52
            : 60;
    final Color innerColor = isVideo
        ? AppTheme.recordColor
        : (isCapturing ? Colors.white70 : Colors.white);

    return GestureDetector(
      key: const ValueKey<String>('capture_shutter_button'),
      onTap: onPressed,
      child: Container(
        width: 78,
        height: 78,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: isRecording ? AppTheme.recordColor : Colors.white,
            width: 4,
          ),
        ),
        child: Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            width: innerSize,
            height: innerSize,
            decoration: BoxDecoration(
              color: innerColor,
              borderRadius: BorderRadius.circular(isRecording ? 8 : 30),
            ),
            child: isCapturing
                ? const Padding(
                    padding: EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      strokeWidth: 2.5,
                      color: AppTheme.accentColor,
                    ),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

class _FlipCameraButton extends StatelessWidget {
  const _FlipCameraButton({this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: Material(
        color: const Color.fromRGBO(255, 255, 255, 0.14),
        shape: const CircleBorder(),
        child: IconButton(
          icon: Icon(
            Icons.cameraswitch_rounded,
            color: onPressed != null ? Colors.white : Colors.white30,
            size: 22,
          ),
          tooltip: 'Switch Camera',
          onPressed: onPressed,
        ),
      ),
    );
  }
}
