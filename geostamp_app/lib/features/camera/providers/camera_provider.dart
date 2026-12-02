import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:geolocator/geolocator.dart';

import '../../../core/constants/app_constants.dart';
import '../../../services/geocode_service.dart';
import '../../../services/location_service.dart';
import '../../../services/map_tile_service.dart';
import '../../../services/media_service.dart';

/// Active camera capture mode.
enum CaptureMode { photo, video }

/// Current GPS & geocoding readiness shown in the UI and used during capture.
enum LocationStatus {
  initializing,
  locating,
  poorAccuracy,
  ready,
  gpsDisabled,
  permissionDenied,
  unavailable,
}

/// Immutable live location + resolved address + optional map snapshot state.
class LocationState {
  const LocationState({
    this.status = LocationStatus.initializing,
    this.position,
    this.geocode,
    this.mapSnapshot,
  });

  final LocationStatus status;
  final Position? position;
  final GeocodeResult? geocode;
  final MapTileSnapshot? mapSnapshot;

  bool get hasCoordinates => position != null;
  double? get accuracyMeters => position?.accuracy;

  LocationState copyWith({
    LocationStatus? status,
    Position? position,
    GeocodeResult? geocode,
    MapTileSnapshot? mapSnapshot,
    bool clearMap = false,
  }) {
    return LocationState(
      status: status ?? this.status,
      position: position ?? this.position,
      geocode: geocode ?? this.geocode,
      mapSnapshot: clearMap ? null : (mapSnapshot ?? this.mapSnapshot),
    );
  }
}

/// Immutable state for the camera viewfinder, capture mode, flash, and zoom.
class CameraState {
  const CameraState({
    this.cameras = const <CameraDescription>[],
    this.selectedCameraIndex = 0,
    this.captureMode = CaptureMode.photo,
    this.flashMode = FlashMode.off,
    this.minZoom = 1.0,
    this.maxZoom = 1.0,
    this.currentZoom = 1.0,
    this.isFlashSupported = true,
    this.errorMessage,
  });

  final List<CameraDescription> cameras;
  final int selectedCameraIndex;
  final CaptureMode captureMode;
  final FlashMode flashMode;
  final double minZoom;
  final double maxZoom;
  final double currentZoom;
  final bool isFlashSupported;
  final String? errorMessage;

  CameraDescription? get selectedCamera {
    if (cameras.isEmpty ||
        selectedCameraIndex < 0 ||
        selectedCameraIndex >= cameras.length) {
      return null;
    }
    return cameras[selectedCameraIndex];
  }

  CameraState copyWith({
    List<CameraDescription>? cameras,
    int? selectedCameraIndex,
    CaptureMode? captureMode,
    FlashMode? flashMode,
    double? minZoom,
    double? maxZoom,
    double? currentZoom,
    bool? isFlashSupported,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CameraState(
      cameras: cameras ?? this.cameras,
      selectedCameraIndex: selectedCameraIndex ?? this.selectedCameraIndex,
      captureMode: captureMode ?? this.captureMode,
      flashMode: flashMode ?? this.flashMode,
      minZoom: minZoom ?? this.minZoom,
      maxZoom: maxZoom ?? this.maxZoom,
      currentZoom: currentZoom ?? this.currentZoom,
      isFlashSupported: isFlashSupported ?? this.isFlashSupported,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

/// Manages camera selection, capture mode, zoom bounds/level, flash mode, and errors.
class CameraNotifier extends StateNotifier<CameraState> {
  CameraNotifier() : super(const CameraState());

  void setCaptureMode(CaptureMode mode) {
    if (state.captureMode == mode) return;
    state = state.copyWith(captureMode: mode);
  }

  Future<void> initCameras() async {
    try {
      final List<CameraDescription> cameras = await availableCameras();
      if (cameras.isEmpty) {
        state = state.copyWith(
          cameras: const <CameraDescription>[],
          errorMessage: 'No cameras found on this device.',
        );
        return;
      }

      final int backIndex = cameras.indexWhere(
        (CameraDescription cam) =>
            cam.lensDirection == CameraLensDirection.back,
      );

      state = state.copyWith(
        cameras: cameras,
        selectedCameraIndex: backIndex >= 0 ? backIndex : 0,
        clearError: true,
      );
    } catch (e) {
      state = state.copyWith(
        errorMessage: 'Failed to initialize cameras: $e',
      );
    }
  }

  void switchCamera() {
    if (state.cameras.length < 2) return;

    final CameraDescription? current = state.selectedCamera;
    int nextIndex = (state.selectedCameraIndex + 1) % state.cameras.length;

    if (current != null) {
      final CameraLensDirection targetDirection =
          current.lensDirection == CameraLensDirection.back
              ? CameraLensDirection.front
              : CameraLensDirection.back;
      final int matchingIndex = state.cameras.indexWhere(
        (CameraDescription cam) => cam.lensDirection == targetDirection,
      );
      if (matchingIndex >= 0) {
        nextIndex = matchingIndex;
      }
    }

    state = state.copyWith(
      selectedCameraIndex: nextIndex,
      flashMode: FlashMode.off,
      currentZoom: 1.0,
      clearError: true,
    );
  }

  void updateZoomCapabilities({
    required double minZoom,
    required double maxZoom,
    bool? flashSupported,
  }) {
    final double clampedZoom =
        state.currentZoom.clamp(minZoom, maxZoom < minZoom ? minZoom : maxZoom);
    state = state.copyWith(
      minZoom: minZoom,
      maxZoom: maxZoom < minZoom ? minZoom : maxZoom,
      currentZoom: clampedZoom,
      isFlashSupported: flashSupported,
    );
  }

  void setCurrentZoom(double zoom) {
    state = state.copyWith(
      currentZoom: zoom.clamp(state.minZoom, state.maxZoom),
    );
  }

  void toggleFlash() {
    if (!state.isFlashSupported) return;
    const List<FlashMode> cycle = <FlashMode>[
      FlashMode.off,
      FlashMode.auto,
      FlashMode.always,
      FlashMode.torch,
    ];
    final int currentIndex = cycle.indexOf(state.flashMode);
    final FlashMode nextMode = cycle[(currentIndex + 1) % cycle.length];
    state = state.copyWith(flashMode: nextMode);
  }

  void setFlashSupported(bool supported) {
    state = state.copyWith(
      isFlashSupported: supported,
      flashMode: supported ? state.flashMode : FlashMode.off,
    );
  }

  void setError(String? message) {
    if (message == null) {
      state = state.copyWith(clearError: true);
    } else {
      state = state.copyWith(errorMessage: message);
    }
  }
}

/// Manages live high-accuracy GPS streaming, address lookup, and map tiles.
class LocationNotifier extends StateNotifier<LocationState> {
  LocationNotifier({
    required LocationService locationService,
    required GeocodeService geocodeService,
    required MapTileService mapTileService,
  })  : _locationService = locationService,
        _geocodeService = geocodeService,
        _mapTileService = mapTileService,
        super(const LocationState());

  final LocationService _locationService;
  final GeocodeService _geocodeService;
  final MapTileService _mapTileService;

  StreamSubscription<Position>? _positionSub;
  StreamSubscription<ServiceStatus>? _serviceStatusSub;
  bool _started = false;
  int _lookupGeneration = 0;

  Future<void> start() async {
    if (_started) {
      await refreshNow();
      return;
    }
    _started = true;

    _serviceStatusSub?.cancel();
    _serviceStatusSub =
        _locationService.getServiceStatusStream().listen((ServiceStatus s) {
      if (s == ServiceStatus.disabled) {
        state = state.copyWith(status: LocationStatus.gpsDisabled);
      } else {
        refreshNow();
      }
    });

    await refreshNow();
  }

  Future<void> refreshNow() async {
    final bool serviceEnabled = await _locationService.isServiceEnabled();
    if (!serviceEnabled) {
      state = state.copyWith(status: LocationStatus.gpsDisabled);
      return;
    }

    final LocationPermission permission =
        await _locationService.ensurePermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      state = state.copyWith(status: LocationStatus.permissionDenied);
      return;
    }

    if (state.position == null) {
      state = state.copyWith(status: LocationStatus.locating);
      final Position? lastKnown = await _locationService.getLastKnownPosition();
      if (lastKnown != null && mounted) {
        await _handleNewPosition(lastKnown);
      }
    }

    _subscribePositionStream();

    final Position? current = await _locationService.getCurrentPositionBestEffort(
      timeout: const Duration(seconds: 6),
    );
    if (current != null && mounted) {
      await _handleNewPosition(current);
    } else if (state.position == null && mounted) {
      state = state.copyWith(status: LocationStatus.unavailable);
    }
  }

  void _subscribePositionStream() {
    if (_positionSub != null) return;
    _positionSub = _locationService.getPositionStream().listen(
      (Position pos) {
        unawaited(_handleNewPosition(pos));
      },
      onError: (_) {
        if (mounted && state.position == null) {
          state = state.copyWith(status: LocationStatus.unavailable);
        }
      },
    );
  }

  Future<void> _handleNewPosition(Position pos) async {
    if (!mounted) return;

    final bool poorAcc = pos.accuracy > AppConstants.poorAccuracyThresholdMeters;
    state = state.copyWith(
      position: pos,
      status: poorAcc ? LocationStatus.poorAccuracy : LocationStatus.ready,
    );

    final int generation = ++_lookupGeneration;
    final Future<GeocodeResult> geocodeFuture =
        _geocodeService.getGeocode(pos.latitude, pos.longitude);
    final Future<MapTileSnapshot?> mapFuture =
        _mapTileService.getSnapshot(pos.latitude, pos.longitude);

    final GeocodeResult geocode = await geocodeFuture;
    final MapTileSnapshot? mapSnapshot = await mapFuture;

    if (!mounted || generation != _lookupGeneration) return;
    state = state.copyWith(
      geocode: geocode,
      mapSnapshot: mapSnapshot,
      clearMap: mapSnapshot == null,
    );
  }

  /// Prepares the freshest possible [StampData] at the moment of shutter capture.
  Future<StampData> captureStampData({
    required bool showMap,
    DateTime? captureTime,
  }) async {
    Position? pos = state.position;
    GeocodeResult? geocode = state.geocode;
    MapTileSnapshot? snapshot = state.mapSnapshot;

    // If no position yet or accuracy is very coarse (> 50m), attempt a quick
    // high-accuracy refresh (capped at 1.8s so camera shutter stays responsive).
    if (pos == null || pos.accuracy > AppConstants.poorAccuracyThresholdMeters) {
      final Position? fresh =
          await _locationService.getCurrentPositionBestEffort(
        timeout: const Duration(milliseconds: 1800),
      );
      if (fresh != null) {
        pos = fresh;
      }
    }

    if (pos != null) {
      final double lat = pos.latitude;
      final double lng = pos.longitude;
      final Future<GeocodeResult> geocodeFuture = (geocode == null ||
              Geolocator.distanceBetween(geocode.lat, geocode.lng, lat, lng) >=
                  20.0)
          ? _geocodeService.getGeocode(lat, lng)
          : Future<GeocodeResult>.value(geocode);

      final Future<MapTileSnapshot?> mapFuture = showMap &&
              (snapshot == null ||
                  Geolocator.distanceBetween(
                        snapshot.lat,
                        snapshot.lng,
                        lat,
                        lng,
                      ) >=
                      AppConstants.mapTileRefreshDistanceMeters)
          ? _mapTileService
              .getSnapshot(lat, lng)
              .timeout(const Duration(milliseconds: 1500), onTimeout: () => null)
          : Future<MapTileSnapshot?>.value(showMap ? snapshot : null);

      geocode = await geocodeFuture;
      snapshot = await mapFuture;
    }

    return StampData(
      dateTime: captureTime ?? DateTime.now(),
      geocode: geocode,
      lat: pos?.latitude,
      lng: pos?.longitude,
      mapSnapshot: showMap ? snapshot : null,
      showMap: showMap,
    );
  }

  Future<void> openLocationSettings() => _locationService.openLocationSettings();

  @override
  void dispose() {
    _positionSub?.cancel();
    _serviceStatusSub?.cancel();
    super.dispose();
  }
}

// ── Providers ───────────────────────────────────────────────────────────

final StateNotifierProvider<CameraNotifier, CameraState> cameraStateProvider =
    StateNotifierProvider<CameraNotifier, CameraState>(
  (Ref ref) => CameraNotifier(),
);

final Provider<LocationService> locationServiceProvider =
    Provider<LocationService>((Ref ref) => LocationService());

final Provider<GeocodeService> geocodeServiceProvider =
    Provider<GeocodeService>((Ref ref) => GeocodeService());

final Provider<MapTileService> mapTileServiceProvider =
    Provider<MapTileService>((Ref ref) => MapTileService());

final Provider<MediaService> mediaServiceProvider =
    Provider<MediaService>((Ref ref) => MediaService());

final StateNotifierProvider<LocationNotifier, LocationState>
    locationNotifierProvider =
    StateNotifierProvider<LocationNotifier, LocationState>(
  (Ref ref) => LocationNotifier(
    locationService: ref.read(locationServiceProvider),
    geocodeService: ref.read(geocodeServiceProvider),
    mapTileService: ref.read(mapTileServiceProvider),
  ),
);
