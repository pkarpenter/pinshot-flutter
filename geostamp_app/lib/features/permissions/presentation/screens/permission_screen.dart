import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../../core/router/app_router.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/pinshot_logo.dart';
import '../../../../services/permission_service.dart';

/// Minimal onboarding screen requesting Camera, Location, and Photos access.
class PermissionScreen extends ConsumerStatefulWidget {
  const PermissionScreen({super.key});

  @override
  ConsumerState<PermissionScreen> createState() => _PermissionScreenState();
}

class _PermissionScreenState extends ConsumerState<PermissionScreen>
    with WidgetsBindingObserver {
  final PermissionService _permissionService = PermissionService();
  bool _isRequesting = false;
  bool _hasPermanentlyDenied = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkCurrentStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkCurrentStatus();
    }
  }

  Future<void> _checkCurrentStatus() async {
    final bool criticalGranted =
        await _permissionService.areAllCriticalGranted();
    if (!mounted) return;

    if (criticalGranted) {
      await AppRouter.toCamera(context, replace: true);
      return;
    }

    final bool permDenied =
        await _permissionService.isAnyPermanentlyDenied();
    if (mounted) {
      setState(() {
        _hasPermanentlyDenied = permDenied;
      });
    }
  }

  Future<void> _grantPermissions() async {
    setState(() {
      _isRequesting = true;
    });

    await _permissionService.requestAllPermissions();
    final bool criticalGranted =
        await _permissionService.areAllCriticalGranted();
    final bool permDenied =
        await _permissionService.isAnyPermanentlyDenied();
    final List<Permission> denied =
        await _permissionService.getDeniedPermissions();

    if (!mounted) return;
    setState(() {
      _isRequesting = false;
      _hasPermanentlyDenied = permDenied;
    });

    if (criticalGranted) {
      await AppRouter.toCamera(context, replace: true);
    } else if (permDenied) {
      await AppRouter.toPermissionDenied(context, deniedPermissions: denied);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const SizedBox(height: 16),
              const PinshotLogo(
                size: 76,
                borderRadius: 18,
              ),
              const SizedBox(height: 16),
              Text(
                'Welcome to Pinshot',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 8),
              Text(
                'Pinshot processes photos and videos locally on your device — no account needed. '
                'Please allow these essential permissions to get started.',
                style: Theme.of(context).textTheme.bodyMedium,
              ),
              const SizedBox(height: 28),
              const Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: <Widget>[
                      _PermissionRow(
                        icon: Icons.camera_alt_rounded,
                        title: 'Camera',
                        description:
                            'Allow access to your camera to capture photos and videos.',
                      ),
                      SizedBox(height: 16),
                      _PermissionRow(
                        icon: Icons.mic_rounded,
                        title: 'Microphone',
                        description:
                            'Allow access to your microphone to record audio with videos.',
                      ),
                      SizedBox(height: 16),
                      _PermissionRow(
                        icon: Icons.my_location_rounded,
                        title: 'Location',
                        description:
                            'Allow access to your location to add accurate address '
                            'and coordinates to your photos and videos.',
                      ),
                      SizedBox(height: 16),
                      _PermissionRow(
                        icon: Icons.photo_library_rounded,
                        title: 'Photos & Videos',
                        description:
                            'Save your stamped photos and videos directly to your device gallery.',
                      ),
                    ],
                  ),
                ),
              ),
              if (_hasPermanentlyDenied) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color.fromRGBO(255, 59, 48, 0.14),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color.fromRGBO(255, 59, 48, 0.45),
                    ),
                  ),
                  child: const Row(
                    children: <Widget>[
                      Icon(
                        Icons.warning_amber_rounded,
                        color: AppTheme.recordColor,
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Permission denied permanently. Open system settings to enable access.',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _permissionService.openSettings,
                  icon: const Icon(Icons.settings),
                  label: const Text('Open Settings'),
                ),
                const SizedBox(height: 12),
              ],
              ElevatedButton(
                onPressed: _isRequesting ? null : _grantPermissions,
                child: _isRequesting
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.black,
                        ),
                      )
                    : const Text('Continue to Camera'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PermissionRow extends StatelessWidget {
  const _PermissionRow({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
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
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color.fromRGBO(0, 210, 255, 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: AppTheme.accentColor, size: 24),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
