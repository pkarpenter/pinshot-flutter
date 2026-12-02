import 'package:intl/intl.dart';

/// Date and time formatting utilities for Pinshot overlays and output filenames.
class StampDateUtils {
  StampDateUtils._();

  static final DateFormat _stampDateFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _stampTimeFormat = DateFormat('HH:mm:ss');
  static final DateFormat _fileNameFormat = DateFormat('yyyyMMdd_HHmmss');

  /// Formats date as `"28 Nov 2026"`.
  static String formatStampDate(DateTime dt) {
    return _stampDateFormat.format(dt);
  }

  /// Formats time in real-time 24-hour format as `"16:15:09"`.
  static String formatStampTime(DateTime dt) {
    return _stampTimeFormat.format(dt);
  }

  /// Formats as `"28 Nov 2026 | 16:15:09"`.
  static String formatStampDateTime(DateTime dt) {
    return '${_stampDateFormat.format(dt)} | ${_stampTimeFormat.format(dt)}';
  }

  /// Formats an elapsed recording duration as `"MM:SS"` (or `"HH:MM:SS"` if >= 1 hour).
  static String formatRecordingDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.clamp(0, 86400);
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;
    final String mm = minutes.toString().padLeft(2, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final String hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Formats [dt] and [ext] as `"pinshot_YYYYMMDD_HHMMSS.ext"`.
  static String formatFileName(DateTime dt, String ext) {
    final String cleanExt = ext.startsWith('.') ? ext.substring(1) : ext;
    return 'pinshot_${_fileNameFormat.format(dt)}.$cleanExt';
  }
}
