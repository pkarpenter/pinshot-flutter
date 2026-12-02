import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/date_utils.dart';
import '../../../../core/widgets/pinshot_logo.dart';
import '../../../../services/geocode_service.dart';
import '../../../../services/map_tile_service.dart';
import '../../providers/camera_provider.dart';

/// Displays the live semi-transparent location card inspired by the reference design.
///
/// Includes an accurate centered OpenStreetMap thumbnail only when tiles are
/// loaded and reliable; otherwise gracefully shows detailed address + coords.
class StampOverlay extends StatelessWidget {
  const StampOverlay({
    super.key,
    required this.dateTime,
    required this.locationState,
    this.showMap = true,
    this.onEnableGpsTap,
  });

  final DateTime dateTime;
  final LocationState locationState;
  final bool showMap;
  final VoidCallback? onEnableGpsTap;

  @override
  Widget build(BuildContext context) {
    final GeocodeResult? geocode = locationState.geocode;
    final double? lat = locationState.position?.latitude ?? geocode?.lat;
    final double? lng = locationState.position?.longitude ?? geocode?.lng;
    final bool hasCoords = lat != null && lng != null && (lat != 0 || lng != 0);
    final MapTileSnapshot? snapshot = locationState.mapSnapshot;
    final bool renderMap = showMap && snapshot != null && snapshot.isReady;

    return Stack(
      clipBehavior: Clip.none,
      children: <Widget>[
        Container(
          decoration: BoxDecoration(
            color: const Color.fromRGBO(16, 16, 21, 0.78),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: const Color.fromRGBO(255, 255, 255, 0.14),
            ),
          ),
          padding: const EdgeInsets.all(10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              if (renderMap) ...<Widget>[
                _AccurateMapThumbnail(snapshot: snapshot),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    if (_statusNotice() != null) ...<Widget>[
                      _statusNotice()!,
                      const SizedBox(height: 4),
                    ],
                    Text(
                      geocode?.locationTitleWithFlag ??
                          (hasCoords ? 'Resolving address...' : 'Locating...'),
                      style: AppTheme.stampLocationTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (geocode != null &&
                        geocode.locationSubtitle.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 2),
                      Text(
                        geocode.locationSubtitle,
                        style: AppTheme.stampLocationSubtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    if (hasCoords) ...<Widget>[
                      const SizedBox(height: 3),
                      Text(
                        geocode?.coordinatesText ??
                            'Lat ${lat.abs().toStringAsFixed(6)}\u00B0 ${lat >= 0 ? 'N' : 'S'}  '
                                'Long ${lng.abs().toStringAsFixed(6)}\u00B0 ${lng >= 0 ? 'E' : 'W'}',
                        style: AppTheme.stampCoordinates,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      StampDateUtils.formatStampDateTime(dateTime),
                      style: AppTheme.stampDateTime,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          top: -11,
          right: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: const Color.fromRGBO(16, 16, 21, 0.90),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: const Color.fromRGBO(255, 255, 255, 0.14),
              ),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                PinshotLogo(size: 16, borderRadius: 4),
                SizedBox(width: 5),
                Text(
                  'Pinshot',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget? _statusNotice() {
    switch (locationState.status) {
      case LocationStatus.gpsDisabled:
        return GestureDetector(
          onTap: onEnableGpsTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: const Color.fromRGBO(255, 59, 48, 0.20),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              'Location unavailable. Please enable location services and try again.',
              style: TextStyle(
                color: Color(0xFFFF8A80),
                fontSize: 10,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        );
      case LocationStatus.permissionDenied:
        return GestureDetector(
          onTap: onEnableGpsTap,
          child: const Text(
            'Location permission required — tap to enable',
            style: TextStyle(
              color: Color(0xFFFF8A80),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      case LocationStatus.locating:
      case LocationStatus.initializing:
        return const Text(
          'Getting accurate location...',
          style: TextStyle(
            color: AppTheme.stampAmber,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        );
      case LocationStatus.poorAccuracy:
        final int acc = locationState.accuracyMeters?.round() ?? 0;
        return Text(
          'Getting accurate location... (±${acc}m)',
          style: const TextStyle(
            color: AppTheme.stampAmber,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        );
      case LocationStatus.unavailable:
        return const Text(
          'GPS signal weak — retrying...',
          style: TextStyle(
            color: AppTheme.stampAmber,
            fontSize: 10,
            fontWeight: FontWeight.w500,
          ),
        );
      case LocationStatus.ready:
        return null;
    }
  }
}

/// Renders sub-tile aligned OpenStreetMap PNG tiles centered exactly on GPS coords.
class _AccurateMapThumbnail extends StatelessWidget {
  const _AccurateMapThumbnail({required this.snapshot});

  final MapTileSnapshot snapshot;
  static const double _size = 80.0;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: _size,
        height: _size,
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A22),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: const Color.fromRGBO(255, 255, 255, 0.16),
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            for (final PositionedMapTile tile in snapshot.tiles)
              Positioned(
                left: tile.dx * _size,
                top: tile.dy * _size,
                width: tile.tileDrawSize * _size,
                height: tile.tileDrawSize * _size,
                child: Image.memory(
                  tile.bytes,
                  fit: BoxFit.fill,
                  gaplessPlayback: true,
                ),
              ),
            const Center(
              child: Icon(
                Icons.location_on,
                color: Color(0xFFE53935),
                size: 24,
                shadows: <Shadow>[
                  Shadow(color: Colors.black87, blurRadius: 4),
                ],
              ),
            ),
            Positioned(
              right: 2,
              bottom: 2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 1),
                color: const Color.fromRGBO(255, 255, 255, 0.72),
                child: const Text(
                  '© OSM',
                  style: TextStyle(
                    color: Colors.black87,
                    fontSize: 7,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
