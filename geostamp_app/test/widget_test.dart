import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geostamp_app/core/constants/app_constants.dart';
import 'package:geostamp_app/core/widgets/pinshot_logo.dart';
import 'package:geostamp_app/features/camera/presentation/widgets/camera_controls.dart';
import 'package:geostamp_app/features/camera/presentation/widgets/stamp_overlay.dart';
import 'package:geostamp_app/features/camera/providers/camera_provider.dart';
import 'package:geostamp_app/services/geocode_service.dart';
import 'package:geostamp_app/services/map_tile_service.dart';

void main() {
  testWidgets(
      'StampOverlay renders detailed location info without map when offline',
      (WidgetTester tester) async {
    final DateTime dt = DateTime(2026, 11, 28, 16, 15, 9);
    const GeocodeResult geocode = GeocodeResult(
      city: 'Indore',
      state: 'Madhya Pradesh',
      country: 'India',
      isoCountryCode: 'IN',
      area: 'Vijay Nagar',
      pincode: '452010',
      lat: 22.7533,
      lng: 75.8937,
    );

    final LocationState state = LocationState(
      status: LocationStatus.ready,
      position: Position(
        longitude: 75.8937,
        latitude: 22.7533,
        timestamp: dt,
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
      geocode: geocode,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StampOverlay(
            dateTime: dt,
            locationState: state,
            showMap: true,
          ),
        ),
      ),
    );

    expect(find.text('Indore, Madhya Pradesh, India 🇮🇳'), findsOneWidget);
    expect(find.text('Lat 22.753300° N  Long 75.893700° E'), findsOneWidget);
    expect(find.text('28 Nov 2026 | 16:15:09'), findsOneWidget);
    expect(find.text('© OSM'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StampOverlay(
            dateTime: DateTime(2026, 11, 28, 16, 15, 10),
            locationState: state,
            showMap: true,
          ),
        ),
      ),
    );
    expect(find.text('28 Nov 2026 | 16:15:10'), findsOneWidget);
  });

  testWidgets('StampOverlay renders GPS-off recovery notice when disabled',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StampOverlay(
            dateTime: DateTime(2026, 11, 28, 16, 15),
            locationState: const LocationState(
              status: LocationStatus.gpsDisabled,
            ),
          ),
        ),
      ),
    );

    expect(
      find.text(
        'Location unavailable. Please enable location services and try again.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('ZoomControls displays supported stops and invokes callback',
      (WidgetTester tester) async {
    double selectedZoom = 1.0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ZoomControls(
            minZoom: 1.0,
            maxZoom: 4.0,
            currentZoom: 1.0,
            onSelectZoom: (double z) => selectedZoom = z,
          ),
        ),
      ),
    );

    expect(find.text('1x'), findsOneWidget);
    expect(find.text('2x'), findsOneWidget);
    expect(find.text('3x'), findsOneWidget);

    await tester.tap(find.text('2x'));
    expect(selectedZoom, 2.0);
  });

  testWidgets(
      'CameraControls fires capture, gallery, and mode switch callbacks',
      (WidgetTester tester) async {
    bool captured = false;
    bool galleryOpened = false;
    CaptureMode? selectedMode;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CameraControls(
            captureMode: CaptureMode.photo,
            onModeChanged: (CaptureMode m) => selectedMode = m,
            onCapture: () => captured = true,
            onGalleryTap: () => galleryOpened = true,
            onFlipCamera: () {},
          ),
        ),
      ),
    );

    expect(find.text('Photo'), findsOneWidget);
    expect(find.text('Video'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('mode_video_chip')));
    expect(selectedMode, CaptureMode.video);

    await tester.tap(find.byIcon(Icons.photo_library_rounded));
    expect(galleryOpened, isTrue);

    await tester
        .tap(find.byKey(const ValueKey<String>('capture_shutter_button')));
    expect(captured, isTrue);
  });

  test('CameraNotifier toggles between photo and video capture modes', () {
    final CameraNotifier notifier = CameraNotifier();
    expect(notifier.state.captureMode, CaptureMode.photo);
    notifier.setCaptureMode(CaptureMode.video);
    expect(notifier.state.captureMode, CaptureMode.video);
    notifier.setCaptureMode(CaptureMode.photo);
    expect(notifier.state.captureMode, CaptureMode.photo);
  });

  test('MapTileSnapshot reports ready only when tiles exist', () {
    const MapTileSnapshot emptySnapshot = MapTileSnapshot(
      lat: 22.7533,
      lng: 75.8937,
      zoom: 16,
      tiles: <PositionedMapTile>[],
    );
    expect(emptySnapshot.isReady, isFalse);

    final MapTileSnapshot populatedSnapshot = MapTileSnapshot(
      lat: 22.7533,
      lng: 75.8937,
      zoom: 16,
      tiles: <PositionedMapTile>[
        PositionedMapTile(
          bytes: Uint8List.fromList(<int>[1, 2, 3]),
          dx: 0,
          dy: 0,
          tileDrawSize: 1.42,
        ),
      ],
    );
    expect(populatedSnapshot.isReady, isTrue);
  });

  testWidgets('PinshotLogo uses single canonical logoAssetPath',
      (WidgetTester tester) async {
    expect(AppConstants.logoAssetPath, 'assets/images/pinshot_logo.jpg');
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: PinshotLogo(size: 64),
        ),
      ),
    );
    expect(find.byType(PinshotLogo), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });
}
