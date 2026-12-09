import 'package:flutter/material.dart';

import 'app_colors.dart';

/// Global light theme configuration for Territory.
class AppTheme {
  AppTheme._();

  static ThemeData get lightTheme => ThemeData(
        scaffoldBackgroundColor: AppColors.background,
        primaryColor: AppColors.primary,
        cardColor: AppColors.surface,
        colorScheme: ColorScheme.fromSeed(
          seedColor: AppColors.primary,
          brightness: Brightness.light,
        ).copyWith(
          surface: AppColors.surface,
        ),
      );
}
