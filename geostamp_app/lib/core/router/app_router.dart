import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../features/camera/presentation/screens/camera_screen.dart';
import '../../features/camera/presentation/screens/photo_preview_screen.dart';
import '../../features/camera/presentation/screens/video_preview_screen.dart';
import '../../features/permissions/presentation/screens/permission_denied_screen.dart';
import '../../features/settings/presentation/screens/settings_screen.dart';

/// Simple imperative Navigator helper using [MaterialPageRoute].
class AppRouter {
  AppRouter._();

  static Future<T?> toCamera<T>(
    BuildContext context, {
    bool replace = false,
  }) {
    final MaterialPageRoute<T> route = MaterialPageRoute<T>(
      builder: (_) => const CameraScreen(),
    );
    if (replace) {
      return Navigator.of(context).pushReplacement<T, dynamic>(route);
    }
    return Navigator.of(context).push<T>(route);
  }

  static Future<T?> toSettings<T>(BuildContext context) {
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(builder: (_) => const SettingsScreen()),
    );
  }

  static Future<T?> toPhotoPreview<T>(
    BuildContext context,
    String photoPath, {
    bool initialSaved = false,
  }) {
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(
        builder: (_) => PhotoPreviewScreen(
          photoPath: photoPath,
          initialSaved: initialSaved,
        ),
      ),
    );
  }

  static Future<T?> toVideoPreview<T>(
    BuildContext context,
    String videoPath, {
    String? thumbnailPath,
    Duration duration = Duration.zero,
    bool initialSaved = true,
  }) {
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(
        builder: (_) => VideoPreviewScreen(
          videoPath: videoPath,
          thumbnailPath: thumbnailPath,
          duration: duration,
          initialSaved: initialSaved,
        ),
      ),
    );
  }

  static Future<T?> toPermissionDenied<T>(
    BuildContext context, {
    List<Permission> deniedPermissions = const <Permission>[],
  }) {
    return Navigator.of(context).push<T>(
      MaterialPageRoute<T>(
        builder: (_) => PermissionDeniedScreen(
          deniedPermissions: deniedPermissions,
        ),
      ),
    );
  }

  static void back<T>(BuildContext context, [T? result]) {
    Navigator.of(context).pop<T>(result);
  }
}
