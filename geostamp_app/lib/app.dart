import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/constants/app_constants.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/pinshot_logo.dart';
import 'features/camera/presentation/screens/camera_screen.dart';
import 'features/permissions/presentation/screens/permission_screen.dart';
import 'services/permission_service.dart';

/// Root GeoStamp Camera application widget.
class GeoStampApp extends ConsumerWidget {
  const GeoStampApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: const PermissionGate(),
    );
  }
}

/// Checks critical runtime permissions before displaying [CameraScreen].
class PermissionGate extends ConsumerStatefulWidget {
  const PermissionGate({super.key});

  @override
  ConsumerState<PermissionGate> createState() => _PermissionGateState();
}

class _PermissionGateState extends ConsumerState<PermissionGate> {
  final PermissionService _permissionService = PermissionService();
  late final Future<bool> _criticalPermissionsFuture;

  @override
  void initState() {
    super.initState();
    _criticalPermissionsFuture = _permissionService.areAllCriticalGranted();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<bool>(
      future: _criticalPermissionsFuture,
      builder: (BuildContext context, AsyncSnapshot<bool> snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  PinshotLogo(size: 108, borderRadius: 24),
                  SizedBox(height: 20),
                  CircularProgressIndicator.adaptive(),
                ],
              ),
            ),
          );
        }

        final bool granted = snapshot.data ?? false;
        if (granted) {
          return const CameraScreen();
        }
        return const PermissionScreen();
      },
    );
  }
}
