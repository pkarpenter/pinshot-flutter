import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/constants/app_constants.dart';

/// Local-only application preferences and latest captured photo state.
class SettingsState {
  const SettingsState({
    this.shutterSound = true,
    this.showMapOverlay = true,
    this.autoSave = true,
    this.previewAfterCapture = false,
    this.lastPhotoPath,
  });

  final bool shutterSound;
  final bool showMapOverlay;
  final bool autoSave;
  final bool previewAfterCapture;
  final String? lastPhotoPath;

  /// When post-capture preview is disabled (default), media is always auto-saved
  /// directly to the gallery so no shot can be lost.
  bool get shouldAutoSave => !previewAfterCapture || autoSave;

  SettingsState copyWith({
    bool? shutterSound,
    bool? showMapOverlay,
    bool? autoSave,
    bool? previewAfterCapture,
    String? lastPhotoPath,
    bool clearLastPhoto = false,
  }) {
    return SettingsState(
      shutterSound: shutterSound ?? this.shutterSound,
      showMapOverlay: showMapOverlay ?? this.showMapOverlay,
      autoSave: autoSave ?? this.autoSave,
      previewAfterCapture: previewAfterCapture ?? this.previewAfterCapture,
      lastPhotoPath:
          clearLastPhoto ? null : (lastPhotoPath ?? this.lastPhotoPath),
    );
  }
}

/// Manages local camera preferences backed exclusively by [SharedPreferences].
class SettingsNotifier extends StateNotifier<SettingsState> {
  SettingsNotifier() : super(const SettingsState()) {
    loadSettings();
  }

  Future<void>? _inFlightLoad;
  int _mutationEpoch = 0;

  /// Loads persisted settings and verifies whether the cached thumbnail exists.
  ///
  /// Concurrent calls share the active load future so an unawaited constructor
  /// load can never overwrite subsequent user toggles.
  Future<void> loadSettings() {
    return _inFlightLoad ??= _performLoadSettings().whenComplete(() {
      _inFlightLoad = null;
    });
  }

  Future<void> _performLoadSettings() async {
    final int loadEpoch = _mutationEpoch;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final bool shutter = prefs.getBool(AppConstants.shutterSoundKey) ?? true;
    final bool showMap = prefs.getBool(AppConstants.showMapKey) ?? true;
    final bool autoSave = prefs.getBool(AppConstants.autoSaveKey) ?? true;
    final bool previewAfterCapture =
        prefs.getBool(AppConstants.previewAfterCaptureKey) ?? false;
    final String? storedPath = prefs.getString(AppConstants.lastPhotoPathKey);

    String? validPath;
    if (storedPath != null && storedPath.isNotEmpty) {
      if (await File(storedPath).exists()) {
        validPath = storedPath;
      } else {
        await prefs.remove(AppConstants.lastPhotoPathKey);
      }
    }

    if (!mounted || loadEpoch != _mutationEpoch) return;
    state = SettingsState(
      shutterSound: shutter,
      showMapOverlay: showMap,
      autoSave: autoSave,
      previewAfterCapture: previewAfterCapture,
      lastPhotoPath: validPath,
    );
  }

  Future<void> toggleShutterSound() async {
    _mutationEpoch++;
    state = state.copyWith(shutterSound: !state.shutterSound);
    await _saveBool(AppConstants.shutterSoundKey, state.shutterSound);
  }

  Future<void> toggleShowMapOverlay() async {
    _mutationEpoch++;
    state = state.copyWith(showMapOverlay: !state.showMapOverlay);
    await _saveBool(AppConstants.showMapKey, state.showMapOverlay);
  }

  Future<void> toggleAutoSave() async {
    _mutationEpoch++;
    state = state.copyWith(autoSave: !state.autoSave);
    await _saveBool(AppConstants.autoSaveKey, state.autoSave);
  }

  Future<void> togglePreviewAfterCapture() async {
    _mutationEpoch++;
    state = state.copyWith(previewAfterCapture: !state.previewAfterCapture);
    await _saveBool(
      AppConstants.previewAfterCaptureKey,
      state.previewAfterCapture,
    );
  }

  Future<void> setLastPhotoPath(String? path) async {
    _mutationEpoch++;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (path == null || path.isEmpty) {
      await prefs.remove(AppConstants.lastPhotoPathKey);
      if (!mounted) return;
      state = state.copyWith(clearLastPhoto: true);
    } else {
      await prefs.setString(AppConstants.lastPhotoPathKey, path);
      if (!mounted) return;
      state = state.copyWith(lastPhotoPath: path);
    }
  }

  Future<void> _saveBool(String key, bool value) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }
}

final StateNotifierProvider<SettingsNotifier, SettingsState> settingsProvider =
    StateNotifierProvider<SettingsNotifier, SettingsState>(
  (Ref ref) => SettingsNotifier(),
);
