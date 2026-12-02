import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/media_information.dart';
import 'package:ffmpeg_kit_flutter_new/media_information_session.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:ffmpeg_kit_flutter_new/statistics.dart';
import 'package:ffmpeg_kit_flutter_new/stream_information.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/constants/app_constants.dart';
import '../core/utils/date_utils.dart';
import 'geocode_service.dart';
import 'map_tile_service.dart';

/// Thrown when the user cancels in-flight video stamp processing.
class VideoProcessingCancelledException implements Exception {
  const VideoProcessingCancelledException();

  @override
  String toString() => 'Video processing cancelled';
}

/// Combined timestamp, coordinates, address, and optional map data stamped on media.
class StampData {
  const StampData({
    required this.dateTime,
    this.geocode,
    this.lat,
    this.lng,
    this.mapSnapshot,
    this.showMap = true,
  });

  final DateTime dateTime;
  final GeocodeResult? geocode;
  final double? lat;
  final double? lng;
  final MapTileSnapshot? mapSnapshot;
  final bool showMap;

  /// Title: `"Indore, Madhya Pradesh, India 🇮🇳"`.
  String get locationTitle =>
      geocode?.locationTitleWithFlag ?? 'Location unavailable';

  /// Subtitle: full street/area/city/pincode address.
  String get locationSubtitle => geocode?.locationSubtitle ?? '';

  /// Coordinates line: `"Lat 22.740323° N  Long 75.892107° E"`.
  String get coordinatesText {
    final double la = lat ?? geocode?.lat ?? 0;
    final double lo = lng ?? geocode?.lng ?? 0;
    if (la == 0 && lo == 0) return '';
    final String latDir = la >= 0 ? 'N' : 'S';
    final String lngDir = lo >= 0 ? 'E' : 'W';
    return 'Lat ${la.abs().toStringAsFixed(6)}\u00B0 $latDir  '
        'Long ${lo.abs().toStringAsFixed(6)}\u00B0 $lngDir';
  }

  /// Date & time: `"28 Nov 2026 | 16:15:09"`.
  String get dateTimeText => StampDateUtils.formatStampDateTime(dateTime);

  StampData copyWith({DateTime? dateTime}) {
    return StampData(
      dateTime: dateTime ?? this.dateTime,
      geocode: geocode,
      lat: lat,
      lng: lng,
      mapSnapshot: mapSnapshot,
      showMap: showMap,
    );
  }
}

class _OverlayAssets {
  _OverlayAssets({this.logoImage, required this.decodedTiles});

  final ui.Image? logoImage;
  final List<({ui.Image image, PositionedMapTile tile})> decodedTiles;

  bool get hasMap => decodedTiles.isNotEmpty;

  void dispose() {
    logoImage?.dispose();
    for (final item in decodedTiles) {
      item.image.dispose();
    }
  }
}

class _StampCardLayout {
  _StampCardLayout({
    required this.scale,
    required this.margin,
    required this.cardPadding,
    required this.cardRadius,
    required this.cardWidth,
    required this.cardHeight,
    required this.hasMap,
    required this.mapSize,
    required this.mapGap,
    required this.textMaxWidth,
    required this.lineGap,
    required this.textBlockHeight,
    required this.titlePainter,
    required this.subtitlePainter,
    required this.coordsPainter,
    required this.datePainter,
    required this.badgeLabel,
    required this.badgeIconSize,
    required this.badgeWidth,
    required this.badgeHeight,
    required this.badgeGap,
  });

  final double scale;
  final double margin;
  final double cardPadding;
  final double cardRadius;
  final double cardWidth;
  final double cardHeight;
  final bool hasMap;
  final double mapSize;
  final double mapGap;
  final double textMaxWidth;
  final double lineGap;
  final double textBlockHeight;
  final TextPainter titlePainter;
  final TextPainter? subtitlePainter;
  final TextPainter? coordsPainter;
  final TextPainter datePainter;
  final TextPainter badgeLabel;
  final double badgeIconSize;
  final double badgeWidth;
  final double badgeHeight;
  final double badgeGap;
}

class _VideoProbeInfo {
  const _VideoProbeInfo({
    required this.width,
    required this.height,
    required this.durationSeconds,
    required this.startTimeSeconds,
  });

  final int width;
  final int height;
  final double durationSeconds;
  final double startTimeSeconds;
}

/// Renders crisp location & real-time clock cards onto photos and videos locally,
/// and saves results to the device gallery.
class MediaService {
  static const int _maxDynamicStampSeconds = 900;

  String? _lastGeneratedBaseName;
  int _sameSecondSequence = 0;

  /// Generates a collision-free output file path in [directory] for [dateTime]
  /// and [ext], preserving `pinshot_YYYYMMDD_HHMMSS.ext` when unique and
  /// appending `_1`, `_2`, ... when multiple captures occur in the same second.
  @visibleForTesting
  String buildUniqueOutputPath(
    Directory directory,
    DateTime dateTime,
    String ext,
  ) {
    final String baseFileName = StampDateUtils.formatFileName(dateTime, ext);
    if (_lastGeneratedBaseName == baseFileName) {
      _sameSecondSequence++;
    } else {
      _lastGeneratedBaseName = baseFileName;
      _sameSecondSequence = 0;
    }

    final String stem = p.basenameWithoutExtension(baseFileName);
    final String extension = p.extension(baseFileName);
    int suffix = _sameSecondSequence;

    while (true) {
      final String candidateName =
          suffix == 0 ? baseFileName : '${stem}_$suffix$extension';
      final String candidatePath = p.join(directory.path, candidateName);
      if (!File(candidatePath).existsSync()) {
        _sameSecondSequence = suffix;
        return candidatePath;
      }
      suffix++;
    }
  }

  /// Burns the location card (with optional accurate OpenStreetMap thumbnail)
  /// onto the captured JPEG at [imagePath].
  Future<String> burnStampOnPhoto(String imagePath, StampData stamp) async {
    final File inputFile = File(imagePath);
    final Uint8List bytes = await inputFile.readAsBytes();

    final ui.Image photoImage = await _decodeUiImage(bytes);
    final _OverlayAssets assets = await _loadOverlayAssets(stamp);

    ui.Image? composited;
    try {
      final int w = photoImage.width;
      final int h = photoImage.height;

      composited = await _renderPhotoComposite(
        photoImage: photoImage,
        width: w,
        height: h,
        stamp: stamp,
        assets: assets,
      );

      final ByteData? rgbaByteData = await composited.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      );
      if (rgbaByteData == null) {
        throw Exception('Failed to extract composited image pixels');
      }

      final Uint8List rgbaBytes = Uint8List.fromList(
        rgbaByteData.buffer.asUint8List(
          rgbaByteData.offsetInBytes,
          rgbaByteData.lengthInBytes,
        ),
      );
      final Uint8List jpgBytes = await Isolate.run<Uint8List>(() {
        final img.Image rawImage = img.Image.fromBytes(
          width: w,
          height: h,
          bytes: rgbaBytes.buffer,
          numChannels: 4,
          order: img.ChannelOrder.rgba,
        );
        return Uint8List.fromList(img.encodeJpg(rawImage, quality: 92));
      });

      final Directory tempDir = await getTemporaryDirectory();
      final String outputPath =
          buildUniqueOutputPath(tempDir, stamp.dateTime, 'jpg');
      await File(outputPath).writeAsBytes(jpgBytes, flush: true);
      return outputPath;
    } finally {
      photoImage.dispose();
      composited?.dispose();
      assets.dispose();
    }
  }

  /// Burns the Pinshot location card with a real-time ticking `HH:MM:SS` clock
  /// onto the recorded video at [videoPath].
  Future<String> burnStampOnVideo(
    String videoPath,
    StampData stamp, {
    Duration? fallbackDuration,
    void Function(double progress)? onProgress,
  }) async {
    final _VideoProbeInfo probe = await _probeVideo(
      videoPath,
      fallbackDuration: fallbackDuration,
    );
    final double durationSec = probe.durationSeconds > 0
        ? probe.durationSeconds
        : ((fallbackDuration?.inMilliseconds ?? 0) / 1000.0);
    final int effectiveDurationMs = (durationSec * 1000).round();

    final _OverlayAssets assets = await _loadOverlayAssets(stamp);
    final Directory tempDir = await getTemporaryDirectory();
    final Directory workDir = Directory(
      p.join(
        tempDir.path,
        'pinshot_video_stamp_${DateTime.now().millisecondsSinceEpoch}',
      ),
    );
    await workDir.create(recursive: true);

    try {
      final _StampCardLayout layout = _computeCardLayout(
        frameWidth: probe.width,
        frameHeight: probe.height,
        stamp: stamp,
        hasMap: assets.hasMap,
      );

      final int totalSeconds = durationSec > 0 ? durationSec.ceil() : 0;
      final bool useTickingClock =
          totalSeconds > 0 && totalSeconds <= _maxDynamicStampSeconds;

      final ({
        String cardPath,
        int overlayWidth,
        int overlayHeight,
        int timeRelX,
        int timeRelY,
        int timeWidth,
        int timeHeight,
      }) cardAssets = await _renderVideoCardPng(
        workDir: workDir,
        layout: layout,
        stamp: stamp,
        assets: assets,
        includeDateText: !useTickingClock,
      );

      final String outputPath =
          buildUniqueOutputPath(tempDir, stamp.dateTime, 'mp4');

      if (useTickingClock) {
        final int frameCount = totalSeconds + 2;
        for (int sec = 0; sec < frameCount; sec++) {
          final DateTime frameTime =
              stamp.dateTime.add(Duration(seconds: sec));
          final String frameName =
              'time_${sec.toString().padLeft(4, '0')}.png';
          await _renderVideoTimeFramePng(
            outputPath: p.join(workDir.path, frameName),
            text: StampDateUtils.formatStampDateTime(frameTime),
            layout: layout,
            width: cardAssets.timeWidth,
            height: cardAssets.timeHeight,
          );
          if (sec % 15 == 0) {
            await Future<void>.delayed(Duration.zero);
          }
        }
      }

      onProgress?.call(0.05);

      final int marginInt = layout.margin.round();
      final String timePattern = p.join(workDir.path, 'time_%04d.png');

      List<String> buildArgs({required bool reencodeAudio}) {
        final String filterComplex;
        final List<String> inputs = <String>[
          '-y',
          '-i',
          videoPath,
          '-i',
          cardAssets.cardPath,
        ];

        if (useTickingClock) {
          inputs.addAll(<String>[
            '-framerate',
            '1',
            '-start_number',
            '0',
            '-i',
            timePattern,
          ]);
          final String startShift = probe.startTimeSeconds >= 0.001
              ? 'setpts=PTS+${probe.startTimeSeconds.toStringAsFixed(3)}/TB'
              : 'null';
          filterComplex = '[0:v]scale=trunc(iw/2)*2:trunc(ih/2)*2[base];'
              '[base][1:v]overlay=(W-w)/2:H-h-$marginInt:eof_action=repeat[with_card];'
              '[2:v]$startShift[times];'
              '[with_card][times]overlay='
              '(W-${cardAssets.overlayWidth})/2+${cardAssets.timeRelX}:'
              'H-${cardAssets.overlayHeight}-$marginInt+${cardAssets.timeRelY}:'
              'eof_action=repeat:shortest=1[out]';
        } else {
          filterComplex = '[0:v]scale=trunc(iw/2)*2:trunc(ih/2)*2[base];'
              '[base][1:v]overlay=(W-w)/2:H-h-$marginInt:eof_action=repeat[out]';
        }

        return <String>[
          ...inputs,
          '-filter_complex',
          filterComplex,
          '-map',
          '[out]',
          '-map',
          '0:a?',
          '-c:v',
          'libx264',
          '-preset',
          'ultrafast',
          '-crf',
          '23',
          '-pix_fmt',
          'yuv420p',
          '-c:a',
          reencodeAudio ? 'aac' : 'copy',
          '-movflags',
          '+faststart',
          outputPath,
        ];
      }

      ReturnCode? rc = await _runFfmpeg(
        buildArgs(reencodeAudio: false),
        effectiveDurationMs: effectiveDurationMs,
        onProgress: onProgress,
      );

      if (ReturnCode.isCancel(rc)) {
        _deleteFileQuietly(outputPath);
        throw const VideoProcessingCancelledException();
      }

      if (!ReturnCode.isSuccess(rc)) {
        _deleteFileQuietly(outputPath);
        rc = await _runFfmpeg(
          buildArgs(reencodeAudio: true),
          effectiveDurationMs: effectiveDurationMs,
          onProgress: onProgress,
        );
        if (ReturnCode.isCancel(rc)) {
          _deleteFileQuietly(outputPath);
          throw const VideoProcessingCancelledException();
        }
        if (!ReturnCode.isSuccess(rc)) {
          throw Exception('Video processing failed (exit code ${rc?.getValue()})');
        }
      }

      onProgress?.call(1.0);
      return outputPath;
    } finally {
      assets.dispose();
      try {
        if (workDir.existsSync()) {
          workDir.deleteSync(recursive: true);
        }
      } catch (_) {}
    }
  }

  /// Extracts a single JPEG frame thumbnail from [videoPath] for previews/gallery.
  Future<String?> extractVideoThumbnail(String videoPath) async {
    final Directory tempDir = await getTemporaryDirectory();
    final String thumbPath = p.join(
      tempDir.path,
      'pinshot_vthumb_${DateTime.now().millisecondsSinceEpoch}.jpg',
    );
    final ReturnCode? rc = await _runFfmpeg(<String>[
      '-y',
      '-i',
      videoPath,
      '-vframes',
      '1',
      '-q:v',
      '3',
      thumbPath,
    ]);
    if (ReturnCode.isSuccess(rc) && File(thumbPath).existsSync()) {
      return thumbPath;
    }
    _deleteFileQuietly(thumbPath);
    return null;
  }

  /// Cancels any active FFmpeg processing session.
  Future<void> cancelVideoProcessing() => FFmpegKit.cancel();

  /// Copies the latest saved photo/video thumbnail into app storage using a
  /// unique path so Flutter's [ImageCache] updates the thumbnail immediately.
  Future<String> persistLatestThumbnailCopy(String sourcePath) async {
    final Directory supportDir = await getApplicationSupportDirectory();
    return persistThumbnailCopyInDirectory(sourcePath, supportDir);
  }

  /// Writes a uniquely named thumbnail copy inside [directory] and prunes
  /// older thumbnail files beyond the two most recent copies.
  @visibleForTesting
  Future<String> persistThumbnailCopyInDirectory(
    String sourcePath,
    Directory directory,
  ) async {
    final int micros = DateTime.now().microsecondsSinceEpoch;
    String destPath = p.join(directory.path, 'latest_pinshot_$micros.jpg');
    int collision = 1;
    while (File(destPath).existsSync()) {
      destPath =
          p.join(directory.path, 'latest_pinshot_${micros}_$collision.jpg');
      collision++;
    }
    final File copied = await File(sourcePath).copy(destPath);
    await _cleanupStaleThumbnails(directory, keepPath: copied.path);
    return copied.path;
  }

  Future<void> _cleanupStaleThumbnails(
    Directory directory, {
    required String keepPath,
  }) async {
    try {
      final List<File> thumbs = directory
          .listSync()
          .whereType<File>()
          .where((File f) {
            final String name = p.basename(f.path);
            return name == 'latest_pinshot.jpg' ||
                (name.startsWith('latest_pinshot_') && name.endsWith('.jpg'));
          })
          .toList();

      // Keep the newly created thumbnail plus at most one previous thumbnail so
      // an in-flight widget frame never reads a deleted file mid-transition.
      thumbs.sort((File a, File b) {
        if (a.path == keepPath) return -1;
        if (b.path == keepPath) return 1;
        final int byTime =
            b.statSync().modified.compareTo(a.statSync().modified);
        if (byTime != 0) return byTime;
        return p.basename(b.path).compareTo(p.basename(a.path));
      });

      for (int i = 2; i < thumbs.length; i++) {
        _deleteFileQuietly(thumbs[i].path);
      }
    } catch (_) {}
  }

  /// Saves a photo at [filePath] into the device's native gallery.
  Future<void> saveToGallery(String filePath) async {
    await Gal.putImage(filePath);
  }

  /// Saves a video at [filePath] into the device's native gallery.
  Future<void> saveVideoToGallery(String filePath) async {
    await Gal.putVideo(filePath);
  }

  /// Opens the device's native Photos / Gallery app.
  Future<void> openDeviceGallery() async {
    await Gal.open();
  }

  Future<ReturnCode?> _runFfmpeg(
    List<String> args, {
    int effectiveDurationMs = 0,
    void Function(double progress)? onProgress,
  }) async {
    final Completer<ReturnCode?> completer = Completer<ReturnCode?>();
    await FFmpegKit.executeWithArgumentsAsync(
      args,
      (FFmpegSession session) async {
        final ReturnCode? rc = await session.getReturnCode();
        if (!completer.isCompleted) {
          completer.complete(rc);
        }
      },
      null,
      (Statistics stats) {
        if (effectiveDurationMs > 0 && onProgress != null) {
          final int timeMs = stats.getTime();
          if (timeMs > 0) {
            onProgress((timeMs / effectiveDurationMs).clamp(0.05, 0.98));
          }
        }
      },
    );
    return completer.future;
  }

  Future<_VideoProbeInfo> _probeVideo(
    String videoPath, {
    Duration? fallbackDuration,
  }) async {
    int width = 1080;
    int height = 1920;
    double durationSeconds =
        (fallbackDuration?.inMilliseconds ?? 0) / 1000.0;
    double startTimeSeconds = 0.0;

    try {
      final MediaInformationSession session =
          await FFprobeKit.getMediaInformation(videoPath);
      final MediaInformation? info = session.getMediaInformation();
      if (info != null) {
        final double? parsedDuration =
            double.tryParse(info.getDuration() ?? '');
        if (parsedDuration != null && parsedDuration > 0) {
          durationSeconds = parsedDuration;
        }
        final double? formatStart =
            double.tryParse(info.getStartTime() ?? '');
        if (formatStart != null && formatStart > 0) {
          startTimeSeconds = formatStart;
        }

        for (final StreamInformation stream in info.getStreams()) {
          if (stream.getType() == 'video') {
            final int? w = stream.getWidth();
            final int? h = stream.getHeight();
            final double? streamStart = double.tryParse(
              stream.getStringProperty('start_time') ?? '',
            );
            if (streamStart != null && streamStart > 0) {
              startTimeSeconds = streamStart;
            }
            if (w != null && h != null && w > 0 && h > 0) {
              final int? rotation = _extractStreamRotation(stream);
              final bool swap = rotation != null &&
                  (rotation.abs() == 90 || rotation.abs() == 270);
              width = swap ? h : w;
              height = swap ? w : h;
            }
            break;
          }
        }
      }
    } catch (_) {
      // Fallback to default portrait 1080x1920 & fallbackDuration.
    }

    return _VideoProbeInfo(
      width: width,
      height: height,
      durationSeconds: durationSeconds,
      startTimeSeconds: startTimeSeconds,
    );
  }

  int? _extractStreamRotation(StreamInformation stream) {
    final Map<dynamic, dynamic>? tags = stream.getTags();
    final dynamic rotateTag = tags?['rotate'];
    if (rotateTag != null) {
      final int? parsed = int.tryParse(rotateTag.toString());
      if (parsed != null) return parsed % 360;
    }

    final dynamic sideData = stream.getProperty('side_data_list');
    if (sideData is List<dynamic>) {
      for (final dynamic entry in sideData) {
        if (entry is Map<dynamic, dynamic>) {
          final dynamic rot = entry['rotation'];
          if (rot != null) {
            final num? parsed = rot is num ? rot : num.tryParse(rot.toString());
            if (parsed != null) return parsed.round() % 360;
          }
        }
      }
    }
    return null;
  }

  Future<_OverlayAssets> _loadOverlayAssets(StampData stamp) async {
    ui.Image? logoImage;
    try {
      final ByteData logoData =
          await rootBundle.load(AppConstants.logoAssetPath);
      logoImage = await _decodeUiImage(
        logoData.buffer.asUint8List(
          logoData.offsetInBytes,
          logoData.lengthInBytes,
        ),
      );
    } catch (_) {
      // Asset bundle may be unavailable in pure unit tests.
    }

    final List<({ui.Image image, PositionedMapTile tile})> decodedTiles =
        <({ui.Image image, PositionedMapTile tile})>[];
    if (stamp.showMap &&
        stamp.mapSnapshot != null &&
        stamp.mapSnapshot!.isReady) {
      for (final PositionedMapTile tile in stamp.mapSnapshot!.tiles) {
        try {
          final ui.Image tileImg = await _decodeUiImage(tile.bytes);
          decodedTiles.add((image: tileImg, tile: tile));
        } catch (_) {
          // Skip failed tile; partial tiles fall back cleanly.
        }
      }
    }

    final bool completeMap = decodedTiles.isNotEmpty &&
        decodedTiles.length == (stamp.mapSnapshot?.tiles.length ?? 0);
    if (!completeMap) {
      for (final item in decodedTiles) {
        item.image.dispose();
      }
      decodedTiles.clear();
    }

    return _OverlayAssets(
      logoImage: logoImage,
      decodedTiles: decodedTiles,
    );
  }

  Future<ui.Image> _decodeUiImage(Uint8List bytes) async {
    final ui.Codec codec = await ui.instantiateImageCodec(bytes);
    final ui.FrameInfo frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  }

  _StampCardLayout _computeCardLayout({
    required int frameWidth,
    required int frameHeight,
    required StampData stamp,
    required bool hasMap,
  }) {
    final double scale =
        (math.min(frameWidth, frameHeight) / 1080.0).clamp(0.55, 3.8);
    final double margin = 24.0 * scale;
    final double cardPadding = 20.0 * scale;
    final double cardRadius = 22.0 * scale;
    final double cardWidth = math.max(240.0, frameWidth - (margin * 2));

    final double mapSize = 164.0 * scale;
    final double mapGap = hasMap ? 20.0 * scale : 0.0;
    final double textMaxWidth = math.max(
      120.0 * scale,
      cardWidth - (cardPadding * 2) - (hasMap ? mapSize + mapGap : 0.0),
    );

    final TextPainter titlePainter = _buildPainter(
      text: stamp.locationTitle,
      fontSize: 30.0 * scale,
      fontWeight: FontWeight.w700,
      color: Colors.white,
      maxWidth: textMaxWidth,
      maxLines: 2,
    );

    final TextPainter? subtitlePainter = stamp.locationSubtitle.isNotEmpty
        ? _buildPainter(
            text: stamp.locationSubtitle,
            fontSize: 22.0 * scale,
            fontWeight: FontWeight.w400,
            color: const Color(0xFFDCDCE2),
            maxWidth: textMaxWidth,
            maxLines: 3,
          )
        : null;

    final TextPainter? coordsPainter = stamp.coordinatesText.isNotEmpty
        ? _buildPainter(
            text: stamp.coordinatesText,
            fontSize: 21.0 * scale,
            fontWeight: FontWeight.w600,
            color: const Color(0xFFFFD54F),
            maxWidth: textMaxWidth,
            maxLines: 1,
            fontFamily: 'RobotoMono',
          )
        : null;

    final TextPainter datePainter = _buildPainter(
      text: stamp.dateTimeText,
      fontSize: 21.0 * scale,
      fontWeight: FontWeight.w500,
      color: const Color(0xFFB8B8C4),
      maxWidth: textMaxWidth,
      maxLines: 1,
      fontFamily: 'RobotoMono',
    );

    final double lineGap = 6.0 * scale;
    double textBlockHeight = titlePainter.height;
    if (subtitlePainter != null) {
      textBlockHeight += lineGap + subtitlePainter.height;
    }
    if (coordsPainter != null) {
      textBlockHeight += lineGap + coordsPainter.height;
    }
    textBlockHeight += lineGap + datePainter.height;

    final double innerHeight =
        math.max(hasMap ? mapSize : 0.0, textBlockHeight);
    final double cardHeight = innerHeight + (cardPadding * 2);

    final TextPainter badgeLabel = _buildPainter(
      text: 'Pinshot',
      fontSize: 18.0 * scale,
      fontWeight: FontWeight.w600,
      color: Colors.white,
      maxWidth: 200.0 * scale,
      maxLines: 1,
    );

    final double badgeIconSize = badgeLabel.height * 1.1;
    final double hPad = 12.0 * scale;
    final double vPad = 6.0 * scale;
    final double gap = 7.0 * scale;
    final double badgeWidth =
        badgeLabel.width + badgeIconSize + gap + (hPad * 2.0);
    final double badgeHeight =
        math.max(badgeLabel.height, badgeIconSize) + (vPad * 2);
    final double badgeGap = 6.0 * scale;

    return _StampCardLayout(
      scale: scale,
      margin: margin,
      cardPadding: cardPadding,
      cardRadius: cardRadius,
      cardWidth: cardWidth,
      cardHeight: cardHeight,
      hasMap: hasMap,
      mapSize: mapSize,
      mapGap: mapGap,
      textMaxWidth: textMaxWidth,
      lineGap: lineGap,
      textBlockHeight: textBlockHeight,
      titlePainter: titlePainter,
      subtitlePainter: subtitlePainter,
      coordsPainter: coordsPainter,
      datePainter: datePainter,
      badgeLabel: badgeLabel,
      badgeIconSize: badgeIconSize,
      badgeWidth: badgeWidth,
      badgeHeight: badgeHeight,
      badgeGap: badgeGap,
    );
  }

  /// Paints the card, Pinshot badge, optional map thumbnail, and text lines
  /// at [cardOrigin], returning the relative date/time slot coordinates inside
  /// the bounding box `(cardOrigin.dx, cardOrigin.dy)`.
  Offset _paintStampCard({
    required Canvas canvas,
    required Offset cardOrigin,
    required _StampCardLayout layout,
    required _OverlayAssets assets,
    required bool includeDateText,
  }) {
    final Rect cardRect = Rect.fromLTWH(
      cardOrigin.dx,
      cardOrigin.dy,
      layout.cardWidth,
      layout.cardHeight,
    );
    final RRect cardRRect = RRect.fromRectAndRadius(
      cardRect,
      Radius.circular(layout.cardRadius),
    );

    canvas.drawRRect(cardRRect, Paint()..color = const Color(0xC8101015));
    canvas.drawRRect(
      cardRRect,
      Paint()
        ..color = const Color(0x2EFFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * layout.scale,
    );

    _drawBrandBadge(
      canvas: canvas,
      cardRight: cardRect.right,
      cardTop: cardRect.top,
      layout: layout,
      logoImage: assets.logoImage,
    );

    if (layout.hasMap) {
      final double mapLeft = cardOrigin.dx + layout.cardPadding;
      final double mapTop =
          cardOrigin.dy + (layout.cardHeight - layout.mapSize) / 2.0;
      _drawMapThumbnail(
        canvas: canvas,
        bounds: Rect.fromLTWH(mapLeft, mapTop, layout.mapSize, layout.mapSize),
        tiles: assets.decodedTiles,
        scale: layout.scale,
      );
    }

    final double textLeft = cardOrigin.dx +
        layout.cardPadding +
        (layout.hasMap ? layout.mapSize + layout.mapGap : 0.0);
    double cursorY =
        cardOrigin.dy + (layout.cardHeight - layout.textBlockHeight) / 2.0;

    layout.titlePainter.paint(canvas, Offset(textLeft, cursorY));
    cursorY += layout.titlePainter.height + layout.lineGap;

    if (layout.subtitlePainter != null) {
      layout.subtitlePainter!.paint(canvas, Offset(textLeft, cursorY));
      cursorY += layout.subtitlePainter!.height + layout.lineGap;
    }
    if (layout.coordsPainter != null) {
      layout.coordsPainter!.paint(canvas, Offset(textLeft, cursorY));
      cursorY += layout.coordsPainter!.height + layout.lineGap;
    }

    if (includeDateText) {
      layout.datePainter.paint(canvas, Offset(textLeft, cursorY));
    }

    return Offset(textLeft, cursorY);
  }

  Future<ui.Image> _renderPhotoComposite({
    required ui.Image photoImage,
    required int width,
    required int height,
    required StampData stamp,
    required _OverlayAssets assets,
  }) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);

    canvas.drawImage(photoImage, Offset.zero, Paint());

    final _StampCardLayout layout = _computeCardLayout(
      frameWidth: width,
      frameHeight: height,
      stamp: stamp,
      hasMap: assets.hasMap,
    );
    final double cardTop = math.max(
      layout.margin + layout.badgeHeight + layout.badgeGap,
      height - layout.margin - layout.cardHeight,
    );

    _paintStampCard(
      canvas: canvas,
      cardOrigin: Offset(layout.margin, cardTop),
      layout: layout,
      assets: assets,
      includeDateText: true,
    );

    final ui.Picture picture = recorder.endRecording();
    return picture.toImage(width, height);
  }

  Future<({
    String cardPath,
    int overlayWidth,
    int overlayHeight,
    int timeRelX,
    int timeRelY,
    int timeWidth,
    int timeHeight,
  })> _renderVideoCardPng({
    required Directory workDir,
    required _StampCardLayout layout,
    required StampData stamp,
    required _OverlayAssets assets,
    required bool includeDateText,
  }) async {
    final double badgeOffset = layout.badgeHeight + layout.badgeGap;
    final int overlayWidth = layout.cardWidth.ceil();
    final int overlayHeight = (badgeOffset + layout.cardHeight).ceil();

    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);

    final Offset timeSlotOrigin = _paintStampCard(
      canvas: canvas,
      cardOrigin: Offset(0, badgeOffset),
      layout: layout,
      assets: assets,
      includeDateText: includeDateText,
    );

    final ui.Picture picture = recorder.endRecording();
    final ui.Image imgOverlay =
        await picture.toImage(overlayWidth, overlayHeight);
    try {
      final ByteData? pngData =
          await imgOverlay.toByteData(format: ui.ImageByteFormat.png);
      if (pngData == null) {
        throw Exception('Failed to encode stamp card overlay');
      }
      final String cardPath = p.join(workDir.path, 'card_base.png');
      await File(cardPath).writeAsBytes(
        pngData.buffer.asUint8List(
          pngData.offsetInBytes,
          pngData.lengthInBytes,
        ),
        flush: true,
      );

      return (
        cardPath: cardPath,
        overlayWidth: overlayWidth,
        overlayHeight: overlayHeight,
        timeRelX: timeSlotOrigin.dx.round(),
        timeRelY: timeSlotOrigin.dy.round(),
        timeWidth: layout.textMaxWidth.ceil(),
        timeHeight: (layout.datePainter.height + 4.0).ceil(),
      );
    } finally {
      imgOverlay.dispose();
    }
  }

  Future<void> _renderVideoTimeFramePng({
    required String outputPath,
    required String text,
    required _StampCardLayout layout,
    required int width,
    required int height,
  }) async {
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    final Canvas canvas = Canvas(recorder);

    final TextPainter painter = _buildPainter(
      text: text,
      fontSize: 21.0 * layout.scale,
      fontWeight: FontWeight.w500,
      color: const Color(0xFFB8B8C4),
      maxWidth: width.toDouble(),
      maxLines: 1,
      fontFamily: 'RobotoMono',
    );
    painter.paint(canvas, Offset.zero);

    final ui.Picture picture = recorder.endRecording();
    final ui.Image image = await picture.toImage(width, height);
    try {
      final ByteData? pngData =
          await image.toByteData(format: ui.ImageByteFormat.png);
      if (pngData == null) {
        throw Exception('Failed to encode timestamp frame');
      }
      await File(outputPath).writeAsBytes(
        pngData.buffer.asUint8List(
          pngData.offsetInBytes,
          pngData.lengthInBytes,
        ),
        flush: true,
      );
    } finally {
      image.dispose();
    }
  }

  TextPainter _buildPainter({
    required String text,
    required double fontSize,
    required FontWeight fontWeight,
    required Color color,
    required double maxWidth,
    required int maxLines,
    String? fontFamily,
  }) {
    final TextPainter painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: fontFamily,
          fontSize: fontSize,
          fontWeight: fontWeight,
          color: color,
          height: 1.25,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: maxLines,
      ellipsis: '...',
    );
    painter.layout(maxWidth: maxWidth);
    return painter;
  }

  void _drawBrandBadge({
    required Canvas canvas,
    required double cardRight,
    required double cardTop,
    required _StampCardLayout layout,
    ui.Image? logoImage,
  }) {
    final double hPad = 12.0 * layout.scale;
    final double gap = 7.0 * layout.scale;
    final double iconSize =
        logoImage != null ? layout.badgeIconSize : 10.0 * layout.scale;

    final Rect badgeRect = Rect.fromLTWH(
      cardRight - layout.badgeWidth,
      math.max(0.0, cardTop - layout.badgeHeight - layout.badgeGap),
      layout.badgeWidth,
      layout.badgeHeight,
    );
    final RRect badgeRRect = RRect.fromRectAndRadius(
      badgeRect,
      Radius.circular(10.0 * layout.scale),
    );

    canvas.drawRRect(badgeRRect, Paint()..color = const Color(0xCC101015));

    final double iconLeft = badgeRect.left + hPad;
    if (logoImage != null) {
      final double iconTop = badgeRect.center.dy - (iconSize / 2.0);
      final Rect logoRect =
          Rect.fromLTWH(iconLeft, iconTop, iconSize, iconSize);
      final RRect logoRRect = RRect.fromRectAndRadius(
        logoRect,
        Radius.circular(4.0 * layout.scale),
      );
      canvas.save();
      canvas.clipRRect(logoRRect);
      canvas.drawImageRect(
        logoImage,
        Rect.fromLTWH(
          0,
          0,
          logoImage.width.toDouble(),
          logoImage.height.toDouble(),
        ),
        logoRect,
        Paint()..filterQuality = FilterQuality.medium,
      );
      canvas.restore();
    } else {
      canvas.drawCircle(
        Offset(iconLeft + (iconSize / 2.0), badgeRect.center.dy),
        iconSize / 2.0,
        Paint()..color = const Color(0xFF00D2FF),
      );
    }

    layout.badgeLabel.paint(
      canvas,
      Offset(
        iconLeft + iconSize + gap,
        badgeRect.center.dy - (layout.badgeLabel.height / 2.0),
      ),
    );
  }

  void _drawMapThumbnail({
    required Canvas canvas,
    required Rect bounds,
    required List<({ui.Image image, PositionedMapTile tile})> tiles,
    required double scale,
  }) {
    final RRect clipRRect = RRect.fromRectAndRadius(
      bounds,
      Radius.circular(14.0 * scale),
    );

    canvas.save();
    canvas.clipRRect(clipRRect);

    for (final item in tiles) {
      final double drawW = item.tile.tileDrawSize * bounds.width;
      final Rect dst = Rect.fromLTWH(
        bounds.left + (item.tile.dx * bounds.width),
        bounds.top + (item.tile.dy * bounds.height),
        drawW,
        drawW,
      );
      final Rect src = Rect.fromLTWH(
        0,
        0,
        item.image.width.toDouble(),
        item.image.height.toDouble(),
      );
      canvas.drawImageRect(
        item.image,
        src,
        dst,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }

    final Offset center = bounds.center;
    final double r = 12.0 * scale;
    final Path pinPath = Path()
      ..moveTo(center.dx, center.dy)
      ..cubicTo(
        center.dx - r * 1.15,
        center.dy - r * 1.1,
        center.dx - r,
        center.dy - r * 2.5,
        center.dx,
        center.dy - r * 2.5,
      )
      ..cubicTo(
        center.dx + r,
        center.dy - r * 2.5,
        center.dx + r * 1.15,
        center.dy - r * 1.1,
        center.dx,
        center.dy,
      )
      ..close();

    canvas.drawShadow(pinPath, Colors.black, 6.0 * scale, false);
    canvas.drawPath(pinPath, Paint()..color = const Color(0xFFE53935));
    canvas.drawCircle(
      Offset(center.dx, center.dy - r * 1.65),
      r * 0.36,
      Paint()..color = Colors.white,
    );

    final TextPainter attr = _buildPainter(
      text: '© OSM',
      fontSize: 11.0 * scale,
      fontWeight: FontWeight.w500,
      color: const Color(0xFF111111),
      maxWidth: bounds.width,
      maxLines: 1,
    );
    final Rect attrBg = Rect.fromLTWH(
      bounds.right - attr.width - 6.0 * scale,
      bounds.bottom - attr.height - 2.0 * scale,
      attr.width + 6.0 * scale,
      attr.height + 2.0 * scale,
    );
    canvas.drawRect(attrBg, Paint()..color = const Color(0xB3FFFFFF));
    attr.paint(canvas, Offset(attrBg.left + 3.0 * scale, attrBg.top));

    canvas.restore();

    canvas.drawRRect(
      clipRRect,
      Paint()
        ..color = const Color(0x40FFFFFF)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5 * scale,
    );
  }

  void _deleteFileQuietly(String path) {
    try {
      final File f = File(path);
      if (f.existsSync()) f.deleteSync();
    } catch (_) {}
  }
}
