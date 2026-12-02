import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../services/permission_service.dart';

/// Screen displayed when required permissions are denied or permanently denied.
class PermissionDeniedScreen extends StatefulWidget {
  const PermissionDeniedScreen({
    super.key,
    this.deniedPermissions = const <Permission>[],
  });

  final List<Permission> deniedPermissions;

  @override
  State<PermissionDeniedScreen> createState() =>
      _PermissionDeniedScreenState();
}

class _PermissionDeniedScreenState extends State<PermissionDeniedScreen>
    with WidgetsBindingObserver {
  final PermissionService _permissionService = PermissionService();
  late List<Permission> _deniedPermissions;
  bool _isChecking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _deniedPermissions = widget.deniedPermissions;
    if (_deniedPermissions.isEmpty) {
      _refreshDeniedList();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAgain(silent: true);
    }
  }

  Future<void> _refreshDeniedList() async {
    final List<Permission> denied =
        await _permissionService.getDeniedPermissions();
    if (mounted) {
      setState(() {
        _deniedPermissions = denied;
      });
    }
  }

  Future<void> _checkAgain({bool silent = false}) async {
    setState(() {
      _isChecking = true;
    });

    final bool criticalGranted =
        await _permissionService.areAllCriticalGranted();
    final List<Permission> denied =
        await _permissionService.getDeniedPermissions();

    if (!mounted) return;
    setState(() {
      _isChecking = false;
      _deniedPermissions = denied;
    });

    if (criticalGranted) {
      await AppRouter.toCamera(context, replace: true);
    } else if (!silent) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Camera and Location permissions are still required.'),
        ),
      );
    }
  }

  IconData _iconForPermission(Permission permission) {
    if (permission == Permission.camera) return Icons.camera_alt_rounded;
    if (permission == Permission.locationWhenInUse ||
        permission == Permission.location) {
      return Icons.location_on_rounded;
    }
    return Icons.photo_library_rounded;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Permissions Required')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.lock_outline_rounded,
                color: AppTheme.recordColor,
                size: 48,
              ),
              const SizedBox(height: 16),
              Text(
                'Enable Permissions in Settings',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Pinshot needs Camera and Location access to capture and stamp photos:',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 24),
              Expanded(
                child: _deniedPermissions.isEmpty
                    ? const Center(
                        child: Text(
                          'Camera and Location access must be enabled in system settings.',
                          textAlign: TextAlign.center,
                        ),
                      )
                    : ListView.separated(
                        itemCount: _deniedPermissions.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (BuildContext context, int index) {
                          final Permission permission =
                              _deniedPermissions[index];
                          return Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceColor,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: AppTheme.borderColor),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Icon(
                                  _iconForPermission(permission),
                                  color: AppTheme.recordColor,
                                  size: 26,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      Text(
                                        PermissionService.permissionTitle(
                                          permission,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        PermissionService.permissionDescription(
                                          permission,
                                        ),
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodyMedium,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _permissionService.openSettings,
                icon: const Icon(Icons.settings),
                label: const Text('Open Settings'),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _isChecking ? null : () => _checkAgain(),
                icon: _isChecking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: const Text('Try Again'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
