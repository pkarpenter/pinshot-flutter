/// Application-wide constants for Pinshot Camera.
class AppConstants {
  AppConstants._();

  static const String appName = 'Pinshot';
  static const String appVersion = '1.0.0';

  /// Minimum displacement (in meters) before reverse geocoding refreshes.
  static const double geocodeCacheDistanceMeters = 50.0;

  /// Maximum displacement (in meters) to reuse cached valid address when offline.
  static const double offlineAddressMaxDistanceMeters = 500.0;

  /// Accuracy threshold (in meters) beyond which location is treated as coarse.
  static const double poorAccuracyThresholdMeters = 50.0;

  /// Minimum displacement (in meters) before fetching a new map tile snapshot.
  static const double mapTileRefreshDistanceMeters = 20.0;

  /// OpenStreetMap tile zoom level used for the location thumbnail.
  static const int mapTileZoom = 16;

  /// Interval at which the live overlay timestamp updates.
  static const Duration overlayUpdateInterval = Duration(seconds: 1);

  /// Maximum wait duration when querying high-accuracy GPS position.
  static const Duration locationTimeout = Duration(seconds: 10);

  /// Asset paths (single canonical logo path shared across the app).
  static const String stampFontFamily = 'RobotoMono';
  static const String fontAssetPath = 'assets/fonts/RobotoMono-Bold.ttf';
  static const String logoAssetPath = 'assets/images/pinshot_logo.jpg';

  /// SharedPreferences keys.
  static const String shutterSoundKey = 'pinshot_shutter_sound';
  static const String showMapKey = 'pinshot_show_map';
  static const String autoSaveKey = 'pinshot_auto_save';
  static const String previewAfterCaptureKey = 'pinshot_preview_after_capture';
  static const String lastPhotoPathKey = 'pinshot_last_photo_path';
  static const String lastGeocodeKey = 'pinshot_last_valid_geocode';
}
