import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../data/experiences_repository.dart';
import 'experience_detail_sheet.dart';

/// Deep-link target screen for `/e/:id` URLs (shared circle links).
class ExperienceDeepLinkScreen extends ConsumerWidget {
  final String experienceId;

  const ExperienceDeepLinkScreen({super.key, required this.experienceId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final expAsync = ref.watch(experienceDetailProvider(experienceId));

    return expAsync.when(
      loading: () => Scaffold(
        backgroundColor: isDark ? AppColors.obsidian : AppColors.warmIvory,
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primaryPurple),
        ),
      ),
      error: (err, _) => Scaffold(
        backgroundColor: isDark ? AppColors.obsidian : AppColors.warmIvory,
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => context.go('/discover'),
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.explore_off_rounded,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: 12),
                Text(
                  'Circle Unavailable',
                  style: AppTypography.titleLarge.copyWith(
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.deepPlum,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'This shared experience link may have ended or been removed.',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMedium.copyWith(
                    color: isDark
                        ? AppColors.darkMutedText
                        : AppColors.mutedText,
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton(
                  onPressed: () => context.go('/discover'),
                  child: const Text('Explore Nearby Circles'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (exp) => ExperienceDetailSheet(experience: exp),
    );
  }
}
