import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_typography.dart';
import 'primary_button.dart';

/// Warm, encouraging empty state display widget
class EmptyStateWidget extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onActionPressed;

  const EmptyStateWidget({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onActionPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final titleColor = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final msgColor = isDark ? AppColors.darkMutedText : AppColors.mutedText;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingXL),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: isDark
                    ? AppColors.darkElevated
                    : AppColors.sage.withValues(alpha: 0.4),
                shape: BoxShape.circle,
                border: isDark
                    ? Border.all(color: AppColors.darkBorder)
                    : null,
              ),
              child: Icon(
                icon,
                size: 38,
                color: isDark ? AppColors.luminousMauve : AppColors.mauve,
              ),
            ),
            const SizedBox(height: AppConstants.spacingLG),
            Text(
              title,
              textAlign: TextAlign.center,
              style: AppTypography.headlineSmall.copyWith(
                color: titleColor,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: AppConstants.spacingSM),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTypography.bodyMedium.copyWith(
                color: msgColor,
                height: 1.5,
              ),
            ),
            if (actionLabel != null && onActionPressed != null) ...[
              const SizedBox(height: AppConstants.spacingXL),
              PrimaryButton(
                label: actionLabel!,
                onPressed: onActionPressed!,
                backgroundColor: isDark
                    ? AppColors.brightViolet
                    : AppColors.primaryPurple,
                width: 200,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
