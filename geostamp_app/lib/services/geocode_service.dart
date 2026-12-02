import 'dart:convert';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants/app_constants.dart';

/// Structured reverse-geocoded location data for stamping.
class GeocodeResult {
  const GeocodeResult({
    this.city,
    this.state,
    this.country,
    this.isoCountryCode,
    this.area,
    this.street,
    this.pincode,
    this.landmark,
    required this.lat,
    required this.lng,
    this.isOfflineFallback = false,
  });

  final String? city;
  final String? state;
  final String? country;
  final String? isoCountryCode;
  final String? area;
  final String? street;
  final String? pincode;
  final String? landmark;
  final double lat;
  final double lng;
  final bool isOfflineFallback;

  bool get hasAddress =>
      _clean(city) != null ||
      _clean(state) != null ||
      _clean(area) != null ||
      _clean(street) != null ||
      _clean(pincode) != null;

  /// Title line: e.g. `"Indore, Madhya Pradesh, India"`.
  String get locationTitle {
    final List<String> parts = _dedupeTokens(<String?>[city, state, country]);
    return parts.isNotEmpty
        ? parts.join(', ')
        : (isOfflineFallback ? 'Offline Location' : 'GPS Location');
  }

  /// Country flag emoji from ISO code (e.g. `"IN"` -> flag emoji).
  String get countryFlag {
    if (isoCountryCode == null || isoCountryCode!.length != 2) return '';
    final String code = isoCountryCode!.toUpperCase();
    if (!RegExp(r'^[A-Z]{2}$').hasMatch(code)) return '';
    final int first = code.codeUnitAt(0) - 0x41 + 0x1F1E6;
    final int second = code.codeUnitAt(1) - 0x41 + 0x1F1E6;
    return String.fromCharCode(first) + String.fromCharCode(second);
  }

  /// `"Indore, Madhya Pradesh, India 🇮🇳"`
  String get locationTitleWithFlag {
    final String title = locationTitle;
    final String flag = countryFlag;
    return flag.isNotEmpty ? '$title $flag' : title;
  }

  /// Clean, deduplicated address subtitle.
  String get locationSubtitle {
    final List<String> parts = _dedupeTokens(<String?>[
      landmark,
      street,
      area,
      city,
      if (_clean(state) != null && _clean(pincode) != null)
        '${_clean(state)!} ${_clean(pincode)!}'
      else ...<String?>[state, pincode],
      country,
    ]);
    if (parts.isNotEmpty) return parts.join(', ');
    if (lat != 0 || lng != 0) {
      return isOfflineFallback
          ? 'Saved locally with GPS coordinates'
          : coordinatesText;
    }
    return '';
  }

  /// `"Lat 22.740323° N  Long 75.892107° E"`
  String get coordinatesText {
    final String latDir = lat >= 0 ? 'N' : 'S';
    final String lngDir = lng >= 0 ? 'E' : 'W';
    return 'Lat ${lat.abs().toStringAsFixed(6)}\u00B0 $latDir  '
        'Long ${lng.abs().toStringAsFixed(6)}\u00B0 $lngDir';
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
        'city': city,
        'state': state,
        'country': country,
        'isoCountryCode': isoCountryCode,
        'area': area,
        'street': street,
        'pincode': pincode,
        'landmark': landmark,
        'lat': lat,
        'lng': lng,
      };

  factory GeocodeResult.fromJson(Map<String, dynamic> json) => GeocodeResult(
        city: json['city'] as String?,
        state: json['state'] as String?,
        country: json['country'] as String?,
        isoCountryCode: json['isoCountryCode'] as String?,
        area: json['area'] as String?,
        street: json['street'] as String?,
        pincode: json['pincode'] as String?,
        landmark: json['landmark'] as String?,
        lat: (json['lat'] as num?)?.toDouble() ?? 0.0,
        lng: (json['lng'] as num?)?.toDouble() ?? 0.0,
      );

  static String? _clean(String? value) {
    if (value == null) return null;
    final String trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.toLowerCase() == 'unnamed road') return null;
    return trimmed;
  }

  static List<String> _dedupeTokens(List<String?> rawTokens) {
    final List<String> result = <String>[];
    for (final String? raw in rawTokens) {
      final String? token = _clean(raw);
      if (token == null) continue;
      final String lowerToken = token.toLowerCase();
      final bool alreadyIncluded = result.any((String existing) {
        final String lowerExisting = existing.toLowerCase();
        return lowerExisting == lowerToken ||
            lowerExisting.contains(lowerToken);
      });
      if (!alreadyIncluded) {
        result.add(token);
      }
    }
    return result;
  }
}

/// Reverse geocodes coordinates using the device geocoder with 50 m caching and
/// safe nearby-only offline fallback.
class GeocodeService {
  GeocodeService({Geocoding? geocoding})
      : _geocoding = geocoding ?? Geocoding();

  final Geocoding _geocoding;

  GeocodeResult? _lastValidResult;
  double? _lastLat;
  double? _lastLng;

  /// Reverse geocodes [lat] and [lng].
  ///
  /// Only caches lookups that successfully resolved an address so subsequent
  /// refreshes retry immediately if connectivity returns.
  Future<GeocodeResult> getGeocode(double lat, double lng) async {
    if (_lastValidResult != null &&
        _lastLat != null &&
        _lastLng != null &&
        Geolocator.distanceBetween(_lastLat!, _lastLng!, lat, lng) <
            AppConstants.geocodeCacheDistanceMeters) {
      return _lastValidResult!;
    }

    try {
      final List<Placemark> placemarks =
          await _geocoding.placemarkFromCoordinates(lat, lng);
      if (placemarks.isNotEmpty) {
        final Placemark place = placemarks.first;
        final GeocodeResult result = GeocodeResult(
          city: _nonEmpty(place.locality) ??
              _nonEmpty(place.subAdministrativeArea),
          state: _nonEmpty(place.administrativeArea),
          country: _nonEmpty(place.country),
          isoCountryCode: _nonEmpty(place.isoCountryCode),
          area: _nonEmpty(place.subLocality),
          street: _nonEmpty(place.thoroughfare) ?? _nonEmpty(place.street),
          pincode: _nonEmpty(place.postalCode),
          landmark: _nonEmpty(place.name),
          lat: lat,
          lng: lng,
        );
        if (result.hasAddress) {
          _lastValidResult = result;
          _lastLat = lat;
          _lastLng = lng;
          await _persistValidResult(result);
          return result;
        }
      }
    } catch (_) {
      // Geocoder unavailable or offline.
    }

    // Reuse cached/persisted address ONLY if user is still nearby (< 500 m).
    final GeocodeResult? nearby = await _findNearbyCachedResult(lat, lng);
    if (nearby != null) {
      return GeocodeResult(
        city: nearby.city,
        state: nearby.state,
        country: nearby.country,
        isoCountryCode: nearby.isoCountryCode,
        area: nearby.area,
        street: nearby.street,
        pincode: nearby.pincode,
        landmark: nearby.landmark,
        lat: lat,
        lng: lng,
        isOfflineFallback: true,
      );
    }

    return GeocodeResult(lat: lat, lng: lng, isOfflineFallback: true);
  }

  Future<GeocodeResult?> _findNearbyCachedResult(double lat, double lng) async {
    if (_lastValidResult != null && _lastLat != null && _lastLng != null) {
      final double dist =
          Geolocator.distanceBetween(_lastLat!, _lastLng!, lat, lng);
      if (dist <= AppConstants.offlineAddressMaxDistanceMeters) {
        return _lastValidResult;
      }
    }

    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? rawJson = prefs.getString(AppConstants.lastGeocodeKey);
      if (rawJson == null || rawJson.isEmpty) return null;
      final GeocodeResult stored =
          GeocodeResult.fromJson(jsonDecode(rawJson) as Map<String, dynamic>);
      if (!stored.hasAddress) return null;
      final double dist =
          Geolocator.distanceBetween(stored.lat, stored.lng, lat, lng);
      if (dist <= AppConstants.offlineAddressMaxDistanceMeters) {
        return stored;
      }
    } catch (_) {}
    return null;
  }

  Future<void> _persistValidResult(GeocodeResult result) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        AppConstants.lastGeocodeKey,
        jsonEncode(result.toJson()),
      );
    } catch (_) {}
  }

  String? _nonEmpty(String? value) {
    if (value == null) return null;
    final String trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
