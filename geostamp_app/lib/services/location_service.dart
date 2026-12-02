import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';

/// Provides device GPS coordinates, continuous position stream, and settings helpers.
class LocationService {
  /// Returns whether device-wide location services are enabled.
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();

  /// Returns a stream of device GPS service status changes (enabled/disabled).
  Stream<ServiceStatus> getServiceStatusStream() =>
      Geolocator.getServiceStatusStream();

  /// Checks and optionally requests location permission via Geolocator.
  Future<LocationPermission> ensurePermission() async {
    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission;
  }

  /// Returns the last cached position from the OS if available.
  Future<Position?> getLastKnownPosition() => Geolocator.getLastKnownPosition();

  /// Continuous stream of high-accuracy GPS positions.
  Stream<Position> getPositionStream() {
    return Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.best,
        distanceFilter: 5,
      ),
    );
  }

  /// Fetches the best current position with timeout and last-known fallback.
  Future<Position?> getCurrentPositionBestEffort({
    Duration timeout = AppConstants.locationTimeout,
  }) async {
    final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    final LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }

    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: timeout,
        ),
      );
    } catch (_) {
      return Geolocator.getLastKnownPosition();
    }
  }

  /// Opens OS Location settings.
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}
