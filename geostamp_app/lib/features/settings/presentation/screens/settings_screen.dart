import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/app_constants.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/widgets/pinshot_logo.dart';
import '../../providers/settings_provider.dart';

/// Clean local settings screen for capture preferences and privacy transparency.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SettingsState settingsState = ref.watch(settingsProvider);
    final SettingsNotifier notifier = ref.read(settingsProvider.notifier);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Settings'),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: <Widget>[
          const _SectionHeader(title: 'Capture'),
          SwitchListTile(
            title: const Text('Shutter Sound & Haptics'),
            subtitle:
                const Text('Play subtle sound and vibration when capturing'),
            secondary: const Icon(
              Icons.volume_up_rounded,
              color: AppTheme.accentColor,
            ),
            value: settingsState.shutterSound,
            onChanged: (_) => notifier.toggleShutterSound(),
          ),
          SwitchListTile(
            title: const Text('Auto-Save to Gallery'),
            subtitle: Text(
              settingsState.previewAfterCapture
                  ? 'Save captured photos immediately before previewing'
                  : 'Always active while direct capture is enabled',
            ),
            secondary: const Icon(
              Icons.save_alt_rounded,
              color: AppTheme.accentColor,
            ),
            value: settingsState.shouldAutoSave,
            onChanged: settingsState.previewAfterCapture
                ? (_) => notifier.toggleAutoSave()
                : null,
          ),
          SwitchListTile(
            title: const Text('Preview After Capture'),
            subtitle: const Text(
              'Show photo or video preview instead of staying on camera',
            ),
            secondary: const Icon(
              Icons.preview_rounded,
              color: AppTheme.accentColor,
            ),
            value: settingsState.previewAfterCapture,
            onChanged: (_) => notifier.togglePreviewAfterCapture(),
          ),
          const Divider(height: 28),
          const _SectionHeader(title: 'Location Overlay'),
          SwitchListTile(
            title: const Text('Mini Map Thumbnail'),
            subtitle: const Text(
              'Show free OpenStreetMap view inside overlay when online',
            ),
            secondary: const Icon(
              Icons.map_outlined,
              color: AppTheme.accentColor,
            ),
            value: settingsState.showMapOverlay,
            onChanged: (_) => notifier.toggleShowMapOverlay(),
          ),
          const Divider(height: 28),
          const _SectionHeader(title: 'Privacy & Data'),
          const ListTile(
            leading: Icon(
              Icons.verified_user_outlined,
              color: AppTheme.accentColor,
            ),
            title: Text('100% On-Device Processing'),
            subtitle: Text(
              'Photos and videos are stamped locally and saved directly on your phone. '
              'No account required and no media is uploaded to any server.',
            ),
          ),
          const ListTile(
            leading: Icon(
              Icons.location_on_outlined,
              color: AppTheme.textSecondary,
            ),
            title: Text('Location Usage'),
            subtitle: Text(
              'GPS coordinates are used only to resolve your address via your '
              'device geocoder and optionally fetch nearby OpenStreetMap tiles.',
            ),
          ),
          const Divider(height: 28),
          const _SectionHeader(title: 'About'),
          const ListTile(
            leading: PinshotLogo(
              size: 42,
              borderRadius: 10,
            ),
            title: Text(AppConstants.appName),
            subtitle: Text('Version ${AppConstants.appVersion}'),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: AppTheme.accentColor,
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.1,
        ),
      ),
    );
  }
}
