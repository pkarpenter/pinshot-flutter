import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:geolocator/geolocator.dart';

import '../core/constants/app_constants.dart';

/// Fractional Slippy Map coordinate for a `(lat, lng)` at a specific zoom level.
class MapCoordinate {
  const MapCoordinate({
    required this.zoom,
    required this.xFloat,
    required this.yFloat,
  });

  final int zoom;
  final double xFloat;
  final double yFloat;

  int get tileX => xFloat.floor();
  int get tileY => yFloat.floor();
}

/// A single fetched map tile positioned relative to a square map viewport.
class PositionedMapTile {
  const PositionedMapTile({
    required this.bytes,
    required this.dx,
    required this.dy,
    required this.tileDrawSize,
  });

  final Uint8List bytes;

  /// Top-left X offset inside the unit-normalized `(0..1)` viewport.
  final double dx;

  /// Top-left Y offset inside the unit-normalized `(0..1)` viewport.
  final double dy;

  /// Rendered size of one full 256px tile in unit-normalized viewport space.
  final double tileDrawSize;
}

/// Accurate, offline-resilient OpenStreetMap snapshot centered strictly on `(lat, lng)`.
class MapTileSnapshot {
  const MapTileSnapshot({
    required this.lat,
    required this.lng,
    required this.zoom,
    required this.tiles,
  });

  final double lat;
  final double lng;
  final int zoom;
  final List<PositionedMapTile> tiles;

  bool get isReady => tiles.isNotEmpty;
}

/// Lightweight, free OpenStreetMap Slippy Map tile fetcher with in-memory caching.
class MapTileService {
  MapTileService();

  static const int _tilePixelSize = 256;

  /// Portion of one 256x256 tile spanned by the thumbnail square (`180px` at z16 ≈ ~150m across).
  static const double _viewportTileSpan = 180.0 / _tilePixelSize;
  static const int _maxCacheEntries = 24;

  final Map<String, Uint8List> _tileCache = <String, Uint8List>{};
  double? _lastFetchLat;
  double? _lastFetchLng;
  MapTileSnapshot? _lastSnapshot;

  /// Computes exact fractional Slippy Map coordinates (clamped safely to Web Mercator limits).
  static MapCoordinate toMapCoordinate(
    double lat,
    double lng, {
    int zoom = AppConstants.mapTileZoom,
  }) {
    final double clampedLat = lat.clamp(-85.05112878, 85.05112878);
    final double wrappedLng = ((lng + 180.0) % 360.0 + 360.0) % 360.0 - 180.0;

    final int n = 1 << zoom;
    final double xFloat = (wrappedLng + 180.0) / 360.0 * n;
    final double latRad = clampedLat * math.pi / 180.0;
    final double yFloat = (1.0 -
            math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
        2.0 *
        n;

    return MapCoordinate(zoom: zoom, xFloat: xFloat, yFloat: yFloat);
  }

  /// Computes which `(tx, ty)` tiles intersect the viewport centered on `(lat, lng)`.
  static List<({int tx, int ty, double dx, double dy, double tileDrawSize})>
      computeViewportTiles(
    double lat,
    double lng, {
    int zoom = AppConstants.mapTileZoom,
  }) {
    final MapCoordinate center = toMapCoordinate(lat, lng, zoom: zoom);
    final int n = 1 << zoom;
    const double halfSpan = _viewportTileSpan / 2.0;

    final int minTx = (center.xFloat - halfSpan).floor();
    final int maxTx = (center.xFloat + halfSpan).floor();
    final int minTy = (center.yFloat - halfSpan).floor();
    final int maxTy = (center.yFloat + halfSpan).floor();

    const double tileDrawSize = 1.0 / _viewportTileSpan;
    final List<({int tx, int ty, double dx, double dy, double tileDrawSize})>
        specs = <({int tx, int ty, double dx, double dy, double tileDrawSize})>[];

    for (int ty = minTy; ty <= maxTy; ty++) {
      if (ty < 0 || ty >= n) continue;
      for (int tx = minTx; tx <= maxTx; tx++) {
        final int wrappedTx = ((tx % n) + n) % n;
        final double dx = (tx - center.xFloat + halfSpan) * tileDrawSize;
        final double dy = (ty - center.yFloat + halfSpan) * tileDrawSize;
        specs.add((
          tx: wrappedTx,
          ty: ty,
          dx: dx,
          dy: dy,
          tileDrawSize: tileDrawSize,
        ));
      }
    }
    return specs;
  }

  /// Fetches the accurate centered map snapshot for [lat], [lng].
  ///
  /// Returns `null` if offline or if any required tile cannot be fetched so
  /// callers never display an inaccurate or broken map placeholder.
  Future<MapTileSnapshot?> getSnapshot(
    double lat,
    double lng, {
    int zoom = AppConstants.mapTileZoom,
  }) async {
    if (_lastSnapshot != null &&
        _lastFetchLat != null &&
        _lastFetchLng != null) {
      final double moved = Geolocator.distanceBetween(
        _lastFetchLat!,
        _lastFetchLng!,
        lat,
        lng,
      );
      if (moved < AppConstants.mapTileRefreshDistanceMeters) {
        return _lastSnapshot;
      }
    }

    final specs = computeViewportTiles(lat, lng, zoom: zoom);
    if (specs.isEmpty) return null;

    final List<Uint8List?> fetched = await Future.wait<Uint8List?>(
      specs.map((spec) => _fetchTile(zoom, spec.tx, spec.ty)),
    );

    if (fetched.any((Uint8List? bytes) => bytes == null || bytes.isEmpty)) {
      return null;
    }

    final List<PositionedMapTile> tiles = <PositionedMapTile>[
      for (int i = 0; i < specs.length; i++)
        PositionedMapTile(
          bytes: fetched[i]!,
          dx: specs[i].dx,
          dy: specs[i].dy,
          tileDrawSize: specs[i].tileDrawSize,
        ),
    ];

    final MapTileSnapshot snapshot = MapTileSnapshot(
      lat: lat,
      lng: lng,
      zoom: zoom,
      tiles: tiles,
    );
    _lastSnapshot = snapshot;
    _lastFetchLat = lat;
    _lastFetchLng = lng;
    return snapshot;
  }

  Future<Uint8List?> _fetchTile(int zoom, int tx, int ty) async {
    final String key = '$zoom/$tx/$ty';
    final Uint8List? cached = _tileCache[key];
    if (cached != null) return cached;

    final HttpClient client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 3);
    try {
      final Uri uri = Uri.https(
        'tile.openstreetmap.org',
        '/$zoom/$tx/$ty.png',
      );
      final HttpClientRequest request = await client.getUrl(uri);
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'PinshotCameraApp/1.0 (https://github.com/pinshot)',
      );
      final HttpClientResponse response = await request.close().timeout(
            const Duration(seconds: 4),
          );
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        return null;
      }

      final BytesBuilder builder = BytesBuilder(copy: false);
      await for (final List<int> chunk in response) {
        builder.add(chunk);
      }
      final Uint8List bytes = builder.takeBytes();
      if (bytes.isEmpty) return null;

      if (_tileCache.length >= _maxCacheEntries) {
        _tileCache.remove(_tileCache.keys.first);
      }
      _tileCache[key] = bytes;
      return bytes;
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }
}
