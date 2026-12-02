import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../theme/app_theme.dart';

/// Shared Pinshot brand logo widget backed by the single [AppConstants.logoAssetPath].
class PinshotLogo extends StatelessWidget {
  const PinshotLogo({
    super.key,
    this.size = 48.0,
    this.borderRadius = 12.0,
  });

  final double size;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Image.asset(
        AppConstants.logoAssetPath,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => Container(
          width: size,
          height: size,
          color: AppTheme.surfaceColor,
          alignment: Alignment.center,
          child: Icon(
            Icons.location_on_rounded,
            color: AppTheme.accentColor,
            size: size * 0.58,
          ),
        ),
      ),
    );
  }
}
