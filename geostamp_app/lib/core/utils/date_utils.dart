import 'package:intl/intl.dart';

/// Date and time formatting utilities for Pinshot overlays and output filenames.
class StampDateUtils {
  StampDateUtils._();

  static final DateFormat _stampDateFormat = DateFormat('dd MMM yyyy');
  static final DateFormat _stampTimeFormat = DateFormat('hh:mm:ss a');
  static final DateFormat _fileNameFormat = DateFormat('yyyyMMdd_HHmmss');

  /// Formats date as `"29 Nov 2026"`.
  static String formatStampDate(DateTime dt) => _stampDateFormat.format(dt);

  /// Formats live running time with seconds as `"10:44:05 AM"`.
  static String formatStampTime(DateTime dt) => _stampTimeFormat.format(dt);

  /// Formats as `"29 Nov 2026 | 10:44:05 AM"`.
  static String formatStampDateTime(DateTime dt) {
    return '${_stampDateFormat.format(dt)} | ${_stampTimeFormat.format(dt)}';
  }

  /// Formats recording duration as `"MM:SS"`, e.g. `"01:08"`.
  static String formatDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.clamp(0, 359999);
    final int minutes = totalSeconds ~/ 60;
    final int seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')}';
  }

  /// Formats [dt] and [ext] as `"pinshot_YYYYMMDD_HHMMSS.ext"`.
  static String formatFileName(DateTime dt, String ext) {
    final String cleanExt = ext.startsWith('.') ? ext.substring(1) : ext;
    return 'pinshot_${_fileNameFormat.format(dt)}.$cleanExt';
  }
}
