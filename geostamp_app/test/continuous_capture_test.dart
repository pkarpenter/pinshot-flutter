import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geostamp_app/core/constants/app_constants.dart';
import 'package:geostamp_app/features/settings/presentation/screens/settings_screen.dart';
import 'package:geostamp_app/features/settings/providers/settings_provider.dart';
import 'package:geostamp_app/services/media_service.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SettingsNotifier continuous auto-save defaults', () {
    test('defaults to auto-save enabled and post-capture preview disabled',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final SettingsNotifier notifier = SettingsNotifier();
      await notifier.loadSettings();

      expect(notifier.state.autoSave, isTrue);
      expect(notifier.state.previewAfterCapture, isFalse);
      expect(notifier.state.shouldAutoSave, isTrue);
    });

    test(
        'legacy autoSave=false still enforces shouldAutoSave when preview is off',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppConstants.autoSaveKey: false,
      });
      final SettingsNotifier notifier = SettingsNotifier();
      await notifier.loadSettings();

      expect(notifier.state.previewAfterCapture, isFalse);
      expect(notifier.state.shouldAutoSave, isTrue);

      await notifier.togglePreviewAfterCapture();
      expect(notifier.state.previewAfterCapture, isTrue);
      expect(notifier.state.shouldAutoSave, isFalse);

      await notifier.toggleAutoSave();
      expect(notifier.state.autoSave, isTrue);
      expect(notifier.state.shouldAutoSave, isTrue);
    });
  });

  group('SettingsScreen capture toggles', () {
    testWidgets(
        'shows Auto-Save always active when Preview After Capture is off',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        AppConstants.autoSaveKey: false,
      });

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Auto-Save to Gallery'), findsOneWidget);
      expect(
        find.text('Always active while direct capture is enabled'),
        findsOneWidget,
      );
      expect(find.text('Preview After Capture'), findsOneWidget);

      await tester.tap(find.text('Preview After Capture'));
      await tester.pumpAndSettle();

      expect(
        find.text('Save captured photos immediately before previewing'),
        findsOneWidget,
      );
    });
  });

  group('MediaService rapid capture utilities', () {
    test('buildUniqueOutputPath avoids collisions within the same second',
        () async {
      final Directory tempDir =
          await Directory.systemTemp.createTemp('pinshot_unique_test_');
      try {
        final MediaService service = MediaService();
        final DateTime t1 = DateTime(2026, 12, 1, 11, 30, 15, 100);
        final DateTime t2 = DateTime(2026, 12, 1, 11, 30, 15, 500);
        final DateTime t3 = DateTime(2026, 12, 1, 11, 30, 16, 50);

        final String p1 = service.buildUniqueOutputPath(tempDir, t1, 'jpg');
        final String p2 = service.buildUniqueOutputPath(tempDir, t2, 'jpg');
        final String p3 = service.buildUniqueOutputPath(tempDir, t3, 'jpg');

        expect(p.basename(p1), 'pinshot_20261201_113015.jpg');
        expect(p.basename(p2), 'pinshot_20261201_113015_1.jpg');
        expect(p.basename(p3), 'pinshot_20261201_113016.jpg');
      } finally {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      }
    });

    test(
        'persistThumbnailCopyInDirectory creates unique paths and prunes old copies',
        () async {
      final Directory tempDir =
          await Directory.systemTemp.createTemp('pinshot_thumb_test_');
      try {
        final MediaService service = MediaService();
        final File source = File(p.join(tempDir.path, 'source.jpg'));
        await source.writeAsBytes(<int>[1, 2, 3, 4]);

        final Directory thumbDir = Directory(p.join(tempDir.path, 'thumbs'));
        await thumbDir.create();

        final String copy1 = await service.persistThumbnailCopyInDirectory(
            source.path, thumbDir);
        final String copy2 = await service.persistThumbnailCopyInDirectory(
            source.path, thumbDir);
        final String copy3 = await service.persistThumbnailCopyInDirectory(
            source.path, thumbDir);

        expect(copy1, isNot(equals(copy2)));
        expect(copy2, isNot(equals(copy3)));
        expect(File(copy3).existsSync(), isTrue);

        final List<File> remaining =
            thumbDir.listSync().whereType<File>().toList();
        expect(remaining.length, lessThanOrEqualTo(2));
      } finally {
        if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
      }
    });
  });
}
