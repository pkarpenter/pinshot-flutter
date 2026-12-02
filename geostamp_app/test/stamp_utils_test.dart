import 'package:flutter_test/flutter_test.dart';
import 'package:geostamp_app/core/utils/date_utils.dart';
import 'package:geostamp_app/services/geocode_service.dart';
import 'package:geostamp_app/services/map_tile_service.dart';
import 'package:geostamp_app/services/media_service.dart';

void main() {
  group('StampDateUtils', () {
    test('formats timestamp as dd MMM yyyy | HH:mm:ss', () {
      final DateTime dt = DateTime(2026, 11, 28, 16, 15, 9);
      expect(StampDateUtils.formatStampDateTime(dt), '28 Nov 2026 | 16:15:09');
      expect(StampDateUtils.formatStampDate(dt), '28 Nov 2026');
      expect(StampDateUtils.formatStampTime(dt), '16:15:09');
    });

    test('formats elapsed recording durations cleanly', () {
      expect(
        StampDateUtils.formatRecordingDuration(const Duration(seconds: 5)),
        '00:05',
      );
      expect(
        StampDateUtils.formatRecordingDuration(
          const Duration(hours: 1, minutes: 2, seconds: 3),
        ),
        '01:02:03',
      );
    });

    test('formats output photo filenames cleanly', () {
      final DateTime dt = DateTime(2026, 11, 28, 9, 5, 3);
      expect(
        StampDateUtils.formatFileName(dt, 'jpg'),
        'pinshot_20261128_090503.jpg',
      );
      expect(
        StampDateUtils.formatFileName(dt, '.jpg'),
        'pinshot_20261128_090503.jpg',
      );
    });
  });

  group('GeocodeResult & StampData', () {
    test('formats title, country flag, deduplicated subtitle, and coords', () {
      const GeocodeResult result = GeocodeResult(
        city: 'Indore',
        state: 'Madhya Pradesh',
        country: 'India',
        isoCountryCode: 'IN',
        area: 'Vijay Nagar',
        street: 'AB Road',
        pincode: '452010',
        landmark: 'Near Vijay Nagar',
        lat: 22.7533,
        lng: 75.8937,
      );

      expect(result.locationTitle, 'Indore, Madhya Pradesh, India');
      expect(result.locationTitleWithFlag, 'Indore, Madhya Pradesh, India 🇮🇳');
      expect(
        result.locationSubtitle,
        contains('Near Vijay Nagar, AB Road'),
      );
      expect(result.locationSubtitle, contains('Madhya Pradesh 452010'));
      expect(
        result.coordinatesText,
        'Lat 22.753300° N  Long 75.893700° E',
      );
    });

    test('deduplicates repeated address tokens and unnamed roads', () {
      const GeocodeResult result = GeocodeResult(
        city: 'Indore',
        state: 'Madhya Pradesh',
        country: 'India',
        area: 'Indore',
        street: 'Unnamed Road',
        landmark: 'Indore',
        lat: 22.7533,
        lng: 75.8937,
      );

      expect(result.locationSubtitle, 'Indore, Madhya Pradesh, India');
    });

    test('handles southern and western hemispheres properly', () {
      const GeocodeResult result = GeocodeResult(
        city: 'Buenos Aires',
        lat: -34.603722,
        lng: -58.381592,
      );
      expect(
        result.coordinatesText,
        'Lat 34.603722° S  Long 58.381592° W',
      );
    });

    test('StampData falls back gracefully when geocode missing', () {
      final StampData stamp = StampData(
        dateTime: DateTime(2026, 11, 28, 16, 15, 42),
        lat: 22.7533,
        lng: 75.8937,
      );
      expect(stamp.locationTitle, 'Location unavailable');
      expect(stamp.coordinatesText, 'Lat 22.753300° N  Long 75.893700° E');
      expect(stamp.dateTimeText, '28 Nov 2026 | 16:15:42');
    });
  });

  group('MapTileService math', () {
    test('computes fractional Slippy Map coordinates accurately for Indore', () {
      final MapCoordinate coord =
          MapTileService.toMapCoordinate(22.7533, 75.8937, zoom: 16);
      expect(coord.zoom, 16);
      expect(coord.tileX, greaterThan(46000));
      expect(coord.tileY, greaterThan(28000));
      expect(coord.xFloat - coord.tileX, inInclusiveRange(0.0, 1.0));
      expect(coord.yFloat - coord.tileY, inInclusiveRange(0.0, 1.0));
    });

    test('viewport tiles span exact unit box around center', () {
      final specs =
          MapTileService.computeViewportTiles(22.7533, 75.8937, zoom: 16);
      expect(specs, isNotEmpty);
      expect(specs.length, inInclusiveRange(1, 4));
    });
  });
}
