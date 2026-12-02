import 'dart:io';

import 'package:permission_handler/permission_handler.dart';

/// Manages runtime permissions for camera, microphone, location, and gallery saving.
class PermissionService {
  List<Permission> get _mediaPermissions {
    if (Platform.isIOS) {
      return <Permission>[Permission.photos];
    }
    return <Permission>[
      Permission.photos,
      Permission.videos,
      Permission.storage,
    ];
  }

  List<Permission> get _allTrackedPermissions => <Permission>[
        Permission.camera,
        Permission.microphone,
        Permission.locationWhenInUse,
        ..._mediaPermissions,
      ];

  /// Requests camera, microphone, location, and gallery permissions.
  Future<Map<Permission, PermissionStatus>> requestAllPermissions() async {
    final Map<Permission, PermissionStatus> results =
        <Permission, PermissionStatus>{};

    final Map<Permission, PermissionStatus> coreStatuses =
        await <Permission>[
      Permission.camera,
      Permission.microphone,
      Permission.locationWhenInUse,
    ].request();
    results.addAll(coreStatuses);

    if (Platform.isIOS) {
      results[Permission.photos] = await Permission.photos.request();
    } else {
      final PermissionStatus photosStatus = await Permission.photos.request();
      final PermissionStatus videosStatus = await Permission.videos.request();
      results[Permission.photos] = photosStatus;
      results[Permission.videos] = videosStatus;

      if (!_isGrantedOrLimited(photosStatus) ||
          !_isGrantedOrLimited(videosStatus)) {
        results[Permission.storage] = await Permission.storage.request();
      } else {
        results[Permission.storage] = PermissionStatus.granted;
      }
    }

    return results;
  }

  /// Ensures microphone permission for video audio; returns true when granted.
  Future<bool> ensureMicrophonePermission() async {
    PermissionStatus status = await Permission.microphone.status;
    if (status.isGranted) return true;
    if (status.isPermanentlyDenied || status.isRestricted) return false;
    status = await Permission.microphone.request();
    return status.isGranted;
  }

  /// Checks current statuses of tracked permissions without prompting.
  Future<Map<Permission, PermissionStatus>> checkAllPermissions() async {
    final Map<Permission, PermissionStatus> statuses =
        <Permission, PermissionStatus>{};
    for (final Permission permission in _allTrackedPermissions) {
      statuses[permission] = await permission.status;
    }
    return statuses;
  }

  /// Returns true when critical permissions (camera & location) are granted.
  Future<bool> areAllCriticalGranted() async {
    final PermissionStatus cameraStatus = await Permission.camera.status;
    final PermissionStatus locationStatus =
        await Permission.locationWhenInUse.status;
    return cameraStatus.isGranted && locationStatus.isGranted;
  }

  /// Returns true if a critical required permission is permanently denied.
  Future<bool> isAnyPermanentlyDenied() async {
    final Map<Permission, PermissionStatus> statuses =
        await checkAllPermissions();

    if ((statuses[Permission.camera]?.isPermanentlyDenied ?? false) ||
        (statuses[Permission.locationWhenInUse]?.isPermanentlyDenied ??
            false)) {
      return true;
    }

    if (Platform.isIOS) {
      return statuses[Permission.photos]?.isPermanentlyDenied ?? false;
    }

    final bool storageGranted = statuses[Permission.storage]?.isGranted ?? false;
    if (storageGranted) return false;
    return statuses[Permission.photos]?.isPermanentlyDenied ?? false;
  }

  /// Returns the list of currently denied permissions.
  Future<List<Permission>> getDeniedPermissions() async {
    final Map<Permission, PermissionStatus> statuses =
        await checkAllPermissions();
    final List<Permission> denied = <Permission>[];

    if (!_isGrantedOrLimited(statuses[Permission.camera])) {
      denied.add(Permission.camera);
    }
    if (!_isGrantedOrLimited(statuses[Permission.locationWhenInUse])) {
      denied.add(Permission.locationWhenInUse);
    }
    if (!_isMediaGranted(statuses)) {
      denied.add(Permission.photos);
    }
    return denied;
  }

  /// Opens the OS application settings screen.
  Future<bool> openSettings() => openAppSettings();

  bool _isGrantedOrLimited(PermissionStatus? status) {
    if (status == null) return false;
    return status.isGranted || status.isLimited;
  }

  bool _isMediaGranted(Map<Permission, PermissionStatus> statuses) {
    if (Platform.isIOS) {
      return _isGrantedOrLimited(statuses[Permission.photos]);
    }
    return _isGrantedOrLimited(statuses[Permission.photos]) ||
        (statuses[Permission.storage]?.isGranted ?? false);
  }

  /// Human-readable title for a permission.
  static String permissionTitle(Permission permission) {
    if (permission == Permission.camera) return 'Camera';
    if (permission == Permission.microphone) return 'Microphone';
    if (permission == Permission.locationWhenInUse ||
        permission == Permission.location) {
      return 'Location';
    }
    if (permission == Permission.photos ||
        permission == Permission.videos ||
        permission == Permission.storage) {
      return 'Photos & Videos';
    }
    return permission.toString();
  }

  /// Clear explanation of why a permission is needed.
  static String permissionDescription(Permission permission) {
    if (permission == Permission.camera) {
      return 'Allow access to your camera to capture photos and videos.';
    }
    if (permission == Permission.microphone) {
      return 'Allow access to your microphone to record audio during video capture.';
    }
    if (permission == Permission.locationWhenInUse ||
        permission == Permission.location) {
      return 'Allow access to your location to add accurate location information to your photos and videos.';
    }
    if (permission == Permission.photos ||
        permission == Permission.videos ||
        permission == Permission.storage) {
      return 'Allow access to save stamped photos and videos directly to your device gallery.';
    }
    return 'Required for camera functionality.';
  }
}
