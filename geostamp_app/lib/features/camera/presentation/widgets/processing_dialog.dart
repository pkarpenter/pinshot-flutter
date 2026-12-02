import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';

/// Modal progress dialog displayed while FFmpeg burns the Pinshot location
/// and real-time clock stamp onto a recorded video.
class ProcessingDialog extends StatelessWidget {
  const ProcessingDialog({
    super.key,
    required this.progressListenable,
    this.onCancel,
  });

  final ValueNotifier<double> progressListenable;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Dialog(
        backgroundColor: AppTheme.surfaceColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppTheme.borderColor),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
          child: ValueListenableBuilder<double>(
            valueListenable: progressListenable,
            builder: (BuildContext context, double progress, _) {
              final int percent = (progress * 100).round().clamp(0, 100);
              final bool determinate = progress > 0.01;

              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.6,
                          color: AppTheme.accentColor,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Processing Video',
                              style: TextStyle(
                                color: AppTheme.textPrimary,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              determinate
                                  ? 'Burning live Pinshot stamp... $percent%'
                                  : 'Preparing location & time stamp...',
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: determinate ? progress.clamp(0.0, 1.0) : null,
                      minHeight: 6,
                      backgroundColor: AppTheme.cardColor,
                      color: AppTheme.accentColor,
                    ),
                  ),
                  if (onCancel != null) ...<Widget>[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: onCancel,
                        child: const Text(
                          'Cancel',
                          style: TextStyle(color: AppTheme.recordColor),
                        ),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
