import 'dart:async';
import 'dart:collection';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../services/media_service.dart';
import '../../../../services/permission_service.dart';
import '../../../settings/providers/settings_provider.dart';
import '../../providers/camera_provider.dart';
import '../widgets/camera_controls.dart';
import '../widgets/processing_dialog.dart';
import '../widgets/stamp_overlay.dart';

/// Main full-screen photo & video camera with live location stamp, zoom, flash, and gallery.
class CameraScreen extends ConsumerStatefulWidget {
  const CameraScreen({super.key});

  @override
  ConsumerState<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends ConsumerState<CameraScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final PermissionService _permissionService = PermissionService();

  CameraController? _controller;
  Timer? _clockTimer;
  Timer? _recordingTimer;
  Timer? _zoomIndicatorTimer;
  Timer? _focusRingTimer;
  Timer? _saveStatusTimer;
  Timer? _shutterFlashTimer;

  AnimationController? _zoomAnimController;
  Animation<double>? _zoomAnimation;

  DateTime _currentTime = DateTime.now();
  bool _isInitializingCamera = true;
  bool _isCapturing = false;
  bool _isRecording = false;
  bool _isProcessingVideo = false;
  bool _hasAudioEnabled = false;
  bool _showZoomBadge = false;
  bool _showShutterFlash = false;

  final Queue<_PendingPhotoSave> _photoSaveQueue = Queue<_PendingPhotoSave>();
  bool _isDrainingPhotoQueue = false;
  int _pendingPhotoSaves = 0;
  String? _saveStatusMessage;
  bool _saveStatusIsPending = false;

  DateTime? _recordingStartTime;
  Duration _recordingElapsed = Duration.zero;
  StampData? _recordingStampData;

  // Pinch zoom state & non-blocking platform call coalescing.
  double _baseZoom = 1.0;
  bool _zoomCallInFlight = false;
  double? _queuedZoom;

  // Tap-to-focus indicator state.
  Offset? _focusPoint;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startClockTimer();
    Future<void>.microtask(_initializeScreen);
  }

  Future<void> _initializeScreen() async {
    await ref.read(settingsProvider.notifier).loadSettings();
    if (!mounted) return;

    unawaited(ref.read(locationNotifierProvider.notifier).start());

    await ref.read(cameraStateProvider.notifier).initCameras();
    if (!mounted) return;
    await _initControllerForCurrentCamera();
  }

  void _startClockTimer() {
    _clockTimer?.cancel();
    _clockTimer = Timer.periodic(AppConstants.overlayUpdateInterval, (_) {
      if (!mounted) return;
      setState(() {
        _currentTime = DateTime.now();
      });
    });
  }

  Future<void> _initControllerForCurrentCamera() async {
    final CameraState camState = ref.read(cameraStateProvider);
    final CameraDescription? description = camState.selectedCamera;
    if (description == null) {
      if (mounted) {
        setState(() {
          _isInitializingCamera = false;
        });
      }
      return;
    }

    if (mounted) {
      setState(() {
        _isInitializingCamera = true;
      });
    }

    bool enableAudio = false;
    if (camState.captureMode == CaptureMode.video) {
      enableAudio = await _permissionService.ensureMicrophonePermission();
      if (!mounted) return;
      if (!enableAudio) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Microphone permission denied — video will record without audio.',
            ),
            duration: Duration(seconds: 3),
          ),
        );
      }
    }

    final CameraController? previousController = _controller;
    _controller = null;
    await previousController?.dispose();

    final CameraController newController = CameraController(
      description,
      ResolutionPreset.high,
      enableAudio: enableAudio,
      imageFormatGroup: ImageFormatGroup.jpeg,
    );

    try {
      await newController.initialize();
      if (camState.captureMode == CaptureMode.video && Platform.isIOS) {
        unawaited(newController.prepareForVideoRecording().catchError((_) {}));
      }

      final double minZoom = await newController.getMinZoomLevel();
      final double maxZoom = await newController.getMaxZoomLevel();

      bool flashSupported = description.lensDirection != CameraLensDirection.front;
      if (flashSupported) {
        try {
          await newController
              .setFlashMode(ref.read(cameraStateProvider).flashMode);
        } catch (_) {
          flashSupported = false;
        }
      } else {
        try {
          await newController.setFlashMode(FlashMode.off);
        } catch (_) {
          flashSupported = false;
        }
      }

      if (!mounted) {
        await newController.dispose();
        return;
      }

      ref.read(cameraStateProvider.notifier).updateZoomCapabilities(
            minZoom: minZoom,
            maxZoom: maxZoom,
            flashSupported: flashSupported,
          );
      ref.read(cameraStateProvider.notifier).setError(null);

      setState(() {
        _controller = newController;
        _hasAudioEnabled = enableAudio;
        _isInitializingCamera = false;
      });
    } on CameraException catch (e) {
      await newController.dispose();
      if (mounted) {
        setState(() {
          _isInitializingCamera = false;
        });
        ref
            .read(cameraStateProvider.notifier)
            .setError(e.description ?? 'Camera unavailable. Please retry.');
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final CameraController? controller = _controller;

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _recordingTimer?.cancel();
      if (_isRecording && mounted) {
        setState(() {
          _isRecording = false;
          _recordingElapsed = Duration.zero;
        });
      }
      if (controller != null && controller.value.isInitialized) {
        _controller = null;
        controller.dispose();
      }
    } else if (state == AppLifecycleState.resumed) {
      if (mounted) {
        setState(() {
          _currentTime = DateTime.now();
        });
      }
      _startClockTimer();
      unawaited(ref.read(locationNotifierProvider.notifier).refreshNow());
      if (_controller == null) {
        _initControllerForCurrentCamera();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _clockTimer?.cancel();
    _recordingTimer?.cancel();
    _zoomIndicatorTimer?.cancel();
    _focusRingTimer?.cancel();
    _saveStatusTimer?.cancel();
    _shutterFlashTimer?.cancel();
    _zoomAnimController?.dispose();
    _controller?.dispose();
    super.dispose();
  }

  // ── Zoom handling (pinch + smooth button transition) ────────────────────

  void _onScaleStart(ScaleStartDetails details) {
    _zoomAnimController?.stop();
    _baseZoom = ref.read(cameraStateProvider).currentZoom;
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    final CameraState camState = ref.read(cameraStateProvider);
    if (camState.maxZoom <= camState.minZoom + 0.05) return;
    if (details.pointerCount < 2 && (details.scale - 1.0).abs() < 0.01) return;

    final double target = (_baseZoom * details.scale)
        .clamp(camState.minZoom, camState.maxZoom);
    _applyZoom(target, showHud: true);
  }

  void _animateToZoom(double targetZoom) {
    final CameraState camState = ref.read(cameraStateProvider);
    final double clampedTarget =
        targetZoom.clamp(camState.minZoom, camState.maxZoom);
    final double startZoom = camState.currentZoom;
    if ((clampedTarget - startZoom).abs() < 0.01) return;

    _zoomAnimController?.dispose();
    _zoomAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _zoomAnimation = Tween<double>(begin: startZoom, end: clampedTarget).animate(
      CurvedAnimation(
        parent: _zoomAnimController!,
        curve: Curves.easeOutCubic,
      ),
    )..addListener(() {
        if (_zoomAnimation != null) {
          _applyZoom(_zoomAnimation!.value, showHud: false);
        }
      });

    HapticFeedback.selectionClick();
    _zoomAnimController!.forward();
  }

  void _applyZoom(double target, {required bool showHud}) {
    ref.read(cameraStateProvider.notifier).setCurrentZoom(target);

    if (showHud) {
      if (!_showZoomBadge && mounted) {
        setState(() {
          _showZoomBadge = true;
        });
      }
      _zoomIndicatorTimer?.cancel();
      _zoomIndicatorTimer = Timer(const Duration(milliseconds: 900), () {
        if (mounted) {
          setState(() {
            _showZoomBadge = false;
          });
        }
      });
    }

    _sendZoomToController(target);
  }

  void _sendZoomToController(double zoom) {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    if (_zoomCallInFlight) {
      _queuedZoom = zoom;
      return;
    }

    _zoomCallInFlight = true;
    controller.setZoomLevel(zoom).catchError((_) {}).whenComplete(() {
      _zoomCallInFlight = false;
      final double? next = _queuedZoom;
      _queuedZoom = null;
      if (next != null && mounted) {
        _sendZoomToController(next);
      }
    });
  }

  Future<void> _onTapFocus(
    TapUpDetails details,
    BoxConstraints constraints,
  ) async {
    final CameraController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    final Offset localPos = details.localPosition;
    final double nx = (localPos.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final double ny = (localPos.dy / constraints.maxHeight).clamp(0.0, 1.0);

    setState(() {
      _focusPoint = localPos;
    });
    _focusRingTimer?.cancel();
    _focusRingTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() {
          _focusPoint = null;
        });
      }
    });

    try {
      await controller.setFocusPoint(Offset(nx, ny));
      await controller.setExposurePoint(Offset(nx, ny));
    } catch (_) {
      // Focus/exposure point not supported on all devices.
    }
  }

  // ── Capture & Gallery ───────────────────────────────────────────────────

  Future<void> _onModeChanged(CaptureMode newMode) async {
    if (_isCapturing ||
        _isRecording ||
        _isProcessingVideo ||
        _isInitializingCamera) {
      return;
    }
    if (ref.read(cameraStateProvider).captureMode == newMode) return;

    ref.read(cameraStateProvider.notifier).setCaptureMode(newMode);
    HapticFeedback.selectionClick();

    final bool wantsAudio = newMode == CaptureMode.video;
    if (wantsAudio != _hasAudioEnabled) {
      await _initControllerForCurrentCamera();
    }
  }

  Future<void> _onCapturePressed() async {
    if (ref.read(cameraStateProvider).captureMode == CaptureMode.video) {
      if (_isRecording) {
        await _stopVideoRecording();
      } else {
        await _startVideoRecording();
      }
      return;
    }
    await _takePhoto();
  }

  void _triggerShutterFlash() {
    _shutterFlashTimer?.cancel();
    setState(() {
      _showShutterFlash = true;
    });
    _shutterFlashTimer = Timer(const Duration(milliseconds: 110), () {
      if (!mounted) return;
      setState(() {
        _showShutterFlash = false;
      });
    });
  }

  void _showPendingSaveStatus() {
    _saveStatusTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _saveStatusIsPending = true;
      _saveStatusMessage = _pendingPhotoSaves <= 1
          ? 'Saving photo...'
          : 'Saving $_pendingPhotoSaves photos...';
    });
  }

  void _showCompletedSaveStatus(String message) {
    _saveStatusTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _saveStatusIsPending = false;
      _saveStatusMessage = message;
    });
    _saveStatusTimer = Timer(const Duration(milliseconds: 1600), () {
      if (!mounted || _pendingPhotoSaves > 0) return;
      setState(() {
        _saveStatusMessage = null;
      });
    });
  }

  void _clearSaveStatus() {
    _saveStatusTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _saveStatusIsPending = false;
      _saveStatusMessage = null;
    });
  }

  void _deleteFileQuietly(String path) {
    try {
      final File file = File(path);
      if (file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  void _enqueuePhotoSave(_PendingPhotoSave item) {
    _photoSaveQueue.add(item);
    _pendingPhotoSaves++;
    _showPendingSaveStatus();
    if (!_isDrainingPhotoQueue) {
      unawaited(_drainPhotoSaveQueue());
    }
  }

  Future<void> _drainPhotoSaveQueue() async {
    if (_isDrainingPhotoQueue) return;
    _isDrainingPhotoQueue = true;

    final LocationNotifier locationNotifier =
        ref.read(locationNotifierProvider.notifier);
    final MediaService mediaService = ref.read(mediaServiceProvider);
    final SettingsNotifier settingsNotifier =
        ref.read(settingsProvider.notifier);

    try {
      while (_photoSaveQueue.isNotEmpty) {
        final _PendingPhotoSave item = _photoSaveQueue.removeFirst();
        String? stampedPath;
        bool savedOk = false;
        try {
          final StampData stamp = await locationNotifier.captureStampData(
            showMap: item.showMap,
            captureTime: item.captureTime,
          );
          stampedPath = await mediaService.burnStampOnPhoto(
            item.rawPath,
            stamp,
          );
          await mediaService.saveToGallery(stampedPath);
          savedOk = true;
          final String thumbPath =
              await mediaService.persistLatestThumbnailCopy(stampedPath);
          if (settingsNotifier.mounted) {
            await settingsNotifier.setLastPhotoPath(thumbPath);
          }
        } catch (e) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Failed to save photo: $e')),
            );
          }
        } finally {
          _deleteFileQuietly(item.rawPath);
          if (stampedPath != null) {
            _deleteFileQuietly(stampedPath);
          }
          if (_pendingPhotoSaves > 0) {
            _pendingPhotoSaves--;
          }
          if (mounted) {
            if (_pendingPhotoSaves > 0) {
              _showPendingSaveStatus();
            } else if (savedOk) {
              _showCompletedSaveStatus('Photo saved to gallery');
            } else {
              _clearSaveStatus();
            }
          }
        }
      }
    } finally {
      _isDrainingPhotoQueue = false;
    }
  }

  Future<void> _takePhoto() async {
    final CameraController? controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing ||
        _isRecording ||
        _isProcessingVideo) {
      return;
    }

    setState(() {
      _isCapturing = true;
    });

    String? rawCapturePath;
    try {
      final SettingsState settings = ref.read(settingsProvider);
      if (settings.shutterSound) {
        unawaited(SystemSound.play(SystemSoundType.click));
        unawaited(HapticFeedback.mediumImpact());
      }

      final DateTime captureTime = DateTime.now();
      final XFile captured = await controller.takePicture();
      rawCapturePath = captured.path;

      if (!settings.previewAfterCapture) {
        if (mounted) {
          _triggerShutterFlash();
          setState(() {
            _isCapturing = false;
          });
        }
        _enqueuePhotoSave(
          _PendingPhotoSave(
            rawPath: rawCapturePath,
            captureTime: captureTime,
            showMap: settings.showMapOverlay,
          ),
        );
        rawCapturePath = null;
        return;
      }

      final StampData stamp = await ref
          .read(locationNotifierProvider.notifier)
          .captureStampData(
            showMap: settings.showMapOverlay,
            captureTime: captureTime,
          );

      final MediaService mediaService = ref.read(mediaServiceProvider);
      final String stampedPath = await mediaService.burnStampOnPhoto(
        captured.path,
        stamp,
      );

      if (settings.shouldAutoSave) {
        await mediaService.saveToGallery(stampedPath);
        final String thumbPath =
            await mediaService.persistLatestThumbnailCopy(stampedPath);
        await ref.read(settingsProvider.notifier).setLastPhotoPath(thumbPath);
      }

      if (!mounted) return;
      setState(() {
        _isCapturing = false;
      });

      await AppRouter.toPhotoPreview(
        context,
        stampedPath,
        initialSaved: settings.shouldAutoSave,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isCapturing = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to capture photo: $e')),
        );
      }
    } finally {
      if (rawCapturePath != null) {
        _deleteFileQuietly(rawCapturePath);
      }
    }
  }

  Future<void> _startVideoRecording() async {
    final CameraController? controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isRecording ||
        _isCapturing ||
        _isProcessingVideo) {
      return;
    }

    try {
      final SettingsState settings = ref.read(settingsProvider);
      if (settings.shutterSound) {
        unawaited(SystemSound.play(SystemSoundType.click));
        unawaited(HapticFeedback.mediumImpact());
        await Future<void>.delayed(const Duration(milliseconds: 120));
      }

      if (!mounted || !controller.value.isInitialized) return;

      final DateTime startTime = DateTime.now();
      await controller.startVideoRecording();

      if (!mounted) return;
      _recordingTimer?.cancel();
      setState(() {
        _isRecording = true;
        _recordingStartTime = startTime;
        _recordingElapsed = Duration.zero;
        _recordingStampData = null;
      });

      _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted || !_isRecording || _recordingStartTime == null) return;
        setState(() {
          _recordingElapsed = DateTime.now().difference(_recordingStartTime!);
        });
      });

      unawaited(_captureRecordingStampSnapshot(settings.showMapOverlay, startTime));
    } catch (e) {
      if (mounted) {
        _recordingTimer?.cancel();
        setState(() {
          _isRecording = false;
          _recordingElapsed = Duration.zero;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to start recording: $e')),
        );
      }
    }
  }

  Future<void> _captureRecordingStampSnapshot(
    bool showMap,
    DateTime startTime,
  ) async {
    try {
      final StampData data = await ref
          .read(locationNotifierProvider.notifier)
          .captureStampData(showMap: showMap);
      if (mounted) {
        _recordingStampData = data.copyWith(dateTime: startTime);
      }
    } catch (_) {}
  }

  Future<void> _stopVideoRecording() async {
    final CameraController? controller = _controller;
    if (controller == null || !_isRecording || _isProcessingVideo) {
      return;
    }

    _recordingTimer?.cancel();
    final DateTime startTime = _recordingStartTime ?? DateTime.now();
    final Duration elapsed = DateTime.now().difference(startTime);

    setState(() {
      _isRecording = false;
      _isProcessingVideo = true;
      _recordingElapsed = Duration.zero;
    });

    final ValueNotifier<double> progressNotifier = ValueNotifier<double>(0.0);
    String? rawVideoPath;
    String? stampedVideoPath;
    String? videoThumbPath;
    bool dialogVisible = false;
    bool keepOutputsForPreview = false;

    try {
      final SettingsState settings = ref.read(settingsProvider);
      if (settings.shutterSound) {
        unawaited(HapticFeedback.mediumImpact());
      }

      final XFile recordedFile = await controller.stopVideoRecording();
      rawVideoPath = recordedFile.path;

      if (settings.shutterSound) {
        unawaited(SystemSound.play(SystemSoundType.click));
      }

      if (!mounted) return;
      final MediaService mediaService = ref.read(mediaServiceProvider);

      dialogVisible = true;
      unawaited(
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => ProcessingDialog(
            progressListenable: progressNotifier,
            onCancel: () {
              unawaited(mediaService.cancelVideoProcessing());
            },
          ),
        ),
      );

      StampData? stamp = _recordingStampData;
      if (stamp == null || stamp.geocode == null) {
        final StampData refreshed = await ref
            .read(locationNotifierProvider.notifier)
            .captureStampData(
              showMap: settings.showMapOverlay,
              captureTime: startTime,
            );
        stamp = refreshed.copyWith(dateTime: startTime);
      } else {
        stamp = stamp.copyWith(dateTime: startTime);
      }

      stampedVideoPath = await mediaService.burnStampOnVideo(
        rawVideoPath,
        stamp,
        fallbackDuration: elapsed,
        onProgress: (double p) {
          progressNotifier.value = p;
        },
      );

      await mediaService.saveVideoToGallery(stampedVideoPath);

      videoThumbPath =
          await mediaService.extractVideoThumbnail(stampedVideoPath);
      if (videoThumbPath != null) {
        final String savedThumb =
            await mediaService.persistLatestThumbnailCopy(videoThumbPath);
        await ref.read(settingsProvider.notifier).setLastPhotoPath(savedThumb);
      }

      if (dialogVisible && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogVisible = false;
      }

      if (!mounted) return;
      if (!settings.previewAfterCapture) {
        _showCompletedSaveStatus('Video saved to gallery');
        return;
      }

      keepOutputsForPreview = true;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Video stamped & saved to gallery'),
          duration: Duration(seconds: 2),
        ),
      );

      await AppRouter.toVideoPreview(
        context,
        stampedVideoPath,
        thumbnailPath: videoThumbPath,
        duration: elapsed,
        initialSaved: true,
      );
    } on VideoProcessingCancelledException {
      if (dialogVisible && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogVisible = false;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Video processing cancelled')),
        );
      }
    } catch (e) {
      if (dialogVisible && mounted) {
        Navigator.of(context, rootNavigator: true).pop();
        dialogVisible = false;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to process video: $e')),
        );
      }
    } finally {
      progressNotifier.dispose();
      if (rawVideoPath != null) {
        _deleteFileQuietly(rawVideoPath);
      }
      if (!keepOutputsForPreview) {
        if (stampedVideoPath != null) {
          _deleteFileQuietly(stampedVideoPath);
        }
        if (videoThumbPath != null) {
          _deleteFileQuietly(videoThumbPath);
        }
      }
      if (mounted) {
        setState(() {
          _isProcessingVideo = false;
          _recordingStartTime = null;
          _recordingStampData = null;
        });
      }
    }
  }

  Future<void> _openGallery() async {
    try {
      await ref.read(mediaServiceProvider).openDeviceGallery();
    } catch (_) {
      if (!mounted) return;
      final String? latest = ref.read(settingsProvider).lastPhotoPath;
      if (latest != null && File(latest).existsSync()) {
        await AppRouter.toPhotoPreview(context, latest, initialSaved: true);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not open device gallery')),
        );
      }
    }
  }

  Future<void> _openLatestPhoto() async {
    final String? latest = ref.read(settingsProvider).lastPhotoPath;
    if (latest != null && File(latest).existsSync()) {
      await AppRouter.toPhotoPreview(context, latest, initialSaved: true);
    }
  }

  Future<void> _onToggleFlash() async {
    final CameraController? controller = _controller;
    final CameraNotifier notifier = ref.read(cameraStateProvider.notifier);
    if (!ref.read(cameraStateProvider).isFlashSupported) return;

    notifier.toggleFlash();
    final FlashMode newMode = ref.read(cameraStateProvider).flashMode;

    if (controller != null && controller.value.isInitialized) {
      try {
        await controller.setFlashMode(newMode);
      } catch (_) {
        notifier.setFlashSupported(false);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Flash not supported on this camera'),
            ),
          );
        }
      }
    }
  }

  Future<void> _onSwitchCamera() async {
    if (_isRecording || _isCapturing || _isProcessingVideo) return;
    ref.read(cameraStateProvider.notifier).switchCamera();
    await _initControllerForCurrentCamera();
  }

  // ── UI Helpers ──────────────────────────────────────────────────────────

  IconData _flashIcon(FlashMode mode) {
    switch (mode) {
      case FlashMode.off:
        return Icons.flash_off_rounded;
      case FlashMode.auto:
        return Icons.flash_auto_rounded;
      case FlashMode.always:
        return Icons.flash_on_rounded;
      case FlashMode.torch:
        return Icons.highlight_rounded;
    }
  }

  String _flashLabel(FlashMode mode) {
    switch (mode) {
      case FlashMode.off:
        return 'Off';
      case FlashMode.auto:
        return 'Auto';
      case FlashMode.always:
        return 'On';
      case FlashMode.torch:
        return 'Torch';
    }
  }

  Widget _buildCameraPreview(CameraController controller) {
    final Size? previewSize = controller.value.previewSize;
    if (previewSize == null) {
      return Center(child: CameraPreview(controller));
    }

    final bool isPortrait =
        MediaQuery.orientationOf(context) == Orientation.portrait;
    final double width = isPortrait ? previewSize.height : previewSize.width;
    final double height = isPortrait ? previewSize.width : previewSize.height;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onScaleStart: _onScaleStart,
          onScaleUpdate: _onScaleUpdate,
          onTapUp: (TapUpDetails details) => _onTapFocus(details, constraints),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: width,
                    height: height,
                    child: CameraPreview(controller),
                  ),
                ),
              ),
              if (_focusPoint != null)
                Positioned(
                  left: _focusPoint!.dx - 28,
                  top: _focusPoint!.dy - 28,
                  child: IgnorePointer(
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppTheme.accentColor,
                          width: 2,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final CameraState cameraState = ref.watch(cameraStateProvider);
    final LocationState locationState = ref.watch(locationNotifierProvider);
    final SettingsState settingsState = ref.watch(settingsProvider);

    final CameraController? controller = _controller;
    final bool hasReadyPreview =
        !_isInitializingCamera && controller != null && controller.value.isInitialized;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          if (hasReadyPreview)
            _buildCameraPreview(controller)
          else if (cameraState.errorMessage != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    const Icon(
                      Icons.no_photography_rounded,
                      color: AppTheme.recordColor,
                      size: 48,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      cameraState.errorMessage!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _initializeScreen,
                      child: const Text('Retry Camera'),
                    ),
                  ],
                ),
              ),
            )
          else
            const Center(child: CircularProgressIndicator.adaptive()),

          // Brief shutter flash feedback during continuous capture
          IgnorePointer(
            child: AnimatedOpacity(
              opacity: _showShutterFlash ? 0.30 : 0.0,
              duration: const Duration(milliseconds: 100),
              child: const ColoredBox(color: Colors.white),
            ),
          ),

          // Top bar: Flash (left), GPS status & Settings (right)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    _FlashButton(
                      icon: _flashIcon(cameraState.flashMode),
                      label: _flashLabel(cameraState.flashMode),
                      enabled: cameraState.isFlashSupported,
                      active: cameraState.flashMode != FlashMode.off,
                      onPressed: _onToggleFlash,
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        _GpsStatusPill(
                          status: locationState.status,
                          accuracyMeters: locationState.accuracyMeters,
                          onTap: () {
                            if (locationState.status ==
                                LocationStatus.gpsDisabled) {
                              ref
                                  .read(locationNotifierProvider.notifier)
                                  .openLocationSettings();
                            } else {
                              ref
                                  .read(locationNotifierProvider.notifier)
                                  .refreshNow();
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: const Color.fromRGBO(0, 0, 0, 0.45),
                          shape: const CircleBorder(),
                          child: IconButton(
                            icon: Icon(
                              Icons.settings_rounded,
                              color: (_isRecording || _isProcessingVideo)
                                  ? Colors.white30
                                  : Colors.white,
                              size: 22,
                            ),
                            tooltip: 'Settings',
                            onPressed: (_isRecording || _isProcessingVideo)
                                ? null
                                : () => AppRouter.toSettings(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Live recording duration indicator
          if (_isRecording)
            Positioned(
              top: 66,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Center(
                  child: _RecordingBadge(duration: _recordingElapsed),
                ),
              ),
            ),

          // Non-blocking save status pill (keeps camera unobstructed)
          if (_saveStatusMessage != null)
            Positioned(
              top: _isRecording ? 106 : 66,
              left: 0,
              right: 0,
              child: SafeArea(
                child: IgnorePointer(
                  child: Center(
                    child: _SaveStatusPill(
                      message: _saveStatusMessage!,
                      isPending: _saveStatusIsPending,
                    ),
                  ),
                ),
              ),
            ),

          // Live floating zoom indicator when pinching
          if (_showZoomBadge)
            Positioned(
              top: 100,
              left: 0,
              right: 0,
              child: Center(
                child: IgnorePointer(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color.fromRGBO(0, 0, 0, 0.65),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      '${cameraState.currentZoom.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        color: AppTheme.accentColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // Bottom section: StampOverlay, ZoomControls, CameraControls
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: SafeArea(
              top: false,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[
                      Colors.transparent,
                      Color.fromRGBO(0, 0, 0, 0.72),
                    ],
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                      child: StampOverlay(
                        dateTime: _currentTime,
                        locationState: locationState,
                        showMap: settingsState.showMapOverlay,
                        onEnableGpsTap: () {
                          ref
                              .read(locationNotifierProvider.notifier)
                              .openLocationSettings();
                        },
                      ),
                    ),
                    ZoomControls(
                      minZoom: cameraState.minZoom,
                      maxZoom: cameraState.maxZoom,
                      currentZoom: cameraState.currentZoom,
                      onSelectZoom: _animateToZoom,
                    ),
                    CameraControls(
                      captureMode: cameraState.captureMode,
                      onModeChanged: _onModeChanged,
                      isCapturing: _isCapturing || _isProcessingVideo,
                      isRecording: _isRecording,
                      lastPhotoPath: settingsState.lastPhotoPath,
                      onCapture: _onCapturePressed,
                      onGalleryTap: _openGallery,
                      onLatestPhotoTap: _openLatestPhoto,
                      onFlipCamera: cameraState.cameras.length > 1
                          ? _onSwitchCamera
                          : null,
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

class _FlashButton extends StatelessWidget {
  const _FlashButton({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final Color fg = !enabled
        ? Colors.white30
        : active
            ? AppTheme.stampAmber
            : Colors.white;

    return Material(
      color: const Color.fromRGBO(0, 0, 0, 0.45),
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: enabled ? onPressed : null,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, color: fg, size: 20),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  color: fg,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GpsStatusPill extends StatelessWidget {
  const _GpsStatusPill({
    required this.status,
    required this.onTap,
    this.accuracyMeters,
  });

  final LocationStatus status;
  final double? accuracyMeters;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    late Color dotColor;
    late String text;

    switch (status) {
      case LocationStatus.ready:
        dotColor = const Color(0xFF4CAF50);
        text = accuracyMeters != null
            ? 'GPS ±${accuracyMeters!.round()}m'
            : 'GPS Ready';
      case LocationStatus.locating:
      case LocationStatus.initializing:
      case LocationStatus.poorAccuracy:
        dotColor = AppTheme.stampAmber;
        text = 'Locating...';
      case LocationStatus.gpsDisabled:
        dotColor = AppTheme.recordColor;
        text = 'GPS Off';
      case LocationStatus.permissionDenied:
      case LocationStatus.unavailable:
        dotColor = AppTheme.recordColor;
        text = 'No GPS';
    }

    return Material(
      color: const Color.fromRGBO(0, 0, 0, 0.48),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: dotColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                text,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecordingBadge extends StatelessWidget {
  const _RecordingBadge({required this.duration});

  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: const Color.fromRGBO(0, 0, 0, 0.65),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color.fromRGBO(255, 59, 48, 0.55),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 9,
            height: 9,
            decoration: const BoxDecoration(
              color: AppTheme.recordColor,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 7),
          Text(
            'REC  ${StampDateUtils.formatRecordingDuration(duration)}',
            style: const TextStyle(
              fontFamily: AppConstants.stampFontFamily,
              fontFamilyFallback: <String>['monospace'],
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _PendingPhotoSave {
  const _PendingPhotoSave({
    required this.rawPath,
    required this.captureTime,
    required this.showMap,
  });

  final String rawPath;
  final DateTime captureTime;
  final bool showMap;
}

class _SaveStatusPill extends StatelessWidget {
  const _SaveStatusPill({
    required this.message,
    required this.isPending,
  });

  final String message;
  final bool isPending;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: isPending
            ? const Color.fromRGBO(16, 16, 21, 0.78)
            : const Color.fromRGBO(46, 125, 50, 0.88),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPending
              ? const Color.fromRGBO(255, 255, 255, 0.16)
              : const Color.fromRGBO(255, 255, 255, 0.24),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (isPending)
            const SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppTheme.accentColor,
              ),
            )
          else
            const Icon(
              Icons.check_circle_rounded,
              color: Colors.white,
              size: 15,
            ),
          const SizedBox(width: 7),
          Text(
            message,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
