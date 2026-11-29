import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../entitlements/domain/entitlement_models.dart';
import '../../experiences/data/experiences_repository.dart';
import '../../profile/presentation/edit_profile_sheet.dart';
import '../../../shared/widgets/app_smart_image.dart';
import '../../../shared/widgets/locked_feature_sheet.dart';
import '../../../shared/widgets/mutual_match_celebration_dialog.dart';
import '../data/sparks_repository.dart';

/// Daily Sparks ("Man sees Woman / Woman sees Man") discovery & incoming Likes tray.
/// Fully adapts between Warm Ivory Light theme and Obsidian Dark theme.
class SparksView extends ConsumerStatefulWidget {
  const SparksView({super.key});

  @override
  ConsumerState<SparksView> createState() => _SparksViewState();
}

class _SparksViewState extends ConsumerState<SparksView> {
  bool _isActing = false;

  String _preferenceLabel(String interestedIn) {
    switch (interestedIn) {
      case 'women':
        return 'Showing Women';
      case 'men':
        return 'Showing Men';
      case 'friends_only':
        return 'Friends Only';
      default:
        return 'Showing Everyone';
    }
  }

  Future<void> _handleAction(
    SparkProfile profile, {
    required String action,
    String? inviteExperienceId,
    String? inviteTitle,
  }) async {
    if (_isActing) return;
    HapticFeedback.mediumImpact();
    setState(() => _isActing = true);

    try {
      final result = await ref
          .read(sparksDeckProvider.notifier)
          .actOnProfile(
            receiverId: profile.userId,
            action: action,
            inviteExperienceId: inviteExperienceId,
          );

      if (!mounted) return;
      setState(() => _isActing = false);

      if (result.mutual) {
        final user = ref.read(currentUserProvider);
        MutualMatchCelebrationDialog.show(
          context,
          userName: (user?.displayName?.trim().isNotEmpty == true)
              ? user!.displayName!.trim()
              : 'You',
          userAvatarUrl: user?.avatarUrl ?? '',
          matchName: profile.displayName,
          matchAvatarUrl: profile.avatarUrl,
          mutualIntention: 'Exploring Dating',
          experienceTitle: inviteTitle ?? 'Daily Spark Match',
          connectionId: result.connectionId,
          conversationId: result.conversationId,
          partnerId: profile.userId,
        );
      } else if (action == 'spark') {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.primaryPurple,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            content: Text(
              inviteTitle != null
                  ? 'Invited ${profile.displayName} to "$inviteTitle"! ✨'
                  : 'Spark sent to ${profile.displayName}! ✨',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isActing = false);
      final msg = e.toString();
      if (msg.contains('DAILY_SPARK_LIMIT_REACHED')) {
        final unlocked = await LockedFeatureSheet.ensureUnlocked(
          context,
          ref,
          featureKey: FeatureGateKeys.unlimitedSparks,
        );
        if (unlocked && mounted) {
          await ref.read(sparksDeckProvider.notifier).refresh();
        }
      } else {
        final friendly = e is PostgrestException
            ? e.message
            : msg.replaceFirst('Exception: ', '');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: AppColors.error,
            content: Text(
              friendly.isNotEmpty
                  ? friendly
                  : 'Something went wrong. Please try again.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _showSparksFilterSheet() async {
    final user = ref.read(currentUserProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.darkSurface : AppColors.white;
    final cardBg = isDark ? AppColors.darkElevated : AppColors.warmIvory;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;

    String? tempGender = user?.gender;
    String tempInterested = user?.interestedIn ?? 'everyone';
    bool isSaving = false;

    await showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Container(
          padding: EdgeInsets.fromLTRB(
            22,
            14,
            22,
            MediaQuery.of(ctx).padding.bottom + 24,
          ),
          decoration: BoxDecoration(
            color: sheetBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: borderColor, width: 0.9),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: mutedText.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Daily Sparks Filters',
                      style: AppTypography.titleLarge.copyWith(
                        color: primaryText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: mutedText),
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
              Text(
                'Choose who appears in your Daily Sparks stack & Balanced 50/50 circles.',
                style: AppTypography.bodySmall.copyWith(color: mutedText),
              ),
              const SizedBox(height: 18),
              Text(
                'I IDENTIFY AS',
                style: AppTypography.labelSmall.copyWith(
                  color: isDark ? AppColors.softCoral : AppColors.mauve,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  ('man', 'Man'),
                  ('woman', 'Woman'),
                  ('non_binary', 'Non-binary'),
                ].map((opt) {
                  final selected = tempGender == opt.$1;
                  return ChoiceChip(
                    label: Text(opt.$2),
                    selected: selected,
                    selectedColor: isDark
                        ? AppColors.brightViolet
                        : AppColors.primaryPurple,
                    backgroundColor: cardBg,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) =>
                        setSheetState(() => tempGender = opt.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Text(
                'SHOW ME IN SPARKS',
                style: AppTypography.labelSmall.copyWith(
                  color: isDark ? AppColors.softCoral : AppColors.mauve,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: const [
                  ('women', 'Women'),
                  ('men', 'Men'),
                  ('everyone', 'Everyone'),
                  ('friends_only', 'Friends Only'),
                ].map((opt) {
                  final selected = tempInterested == opt.$1;
                  return ChoiceChip(
                    label: Text(opt.$2),
                    selected: selected,
                    selectedColor: const Color(0xFFFF5E7E),
                    backgroundColor: cardBg,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                    onSelected: (_) =>
                        setSheetState(() => tempInterested = opt.$1),
                  );
                }).toList(),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: isSaving
                          ? null
                          : () {
                              Navigator.of(ctx).pop();
                              EditProfileSheet.show(context);
                            },
                      child: const Text(
                        'Edit Profile',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 3,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: isDark
                            ? AppColors.brightViolet
                            : AppColors.primaryPurple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: isSaving || user == null
                          ? null
                          : () async {
                              setSheetState(() => isSaving = true);
                              try {
                                final updated = user.copyWith(
                                  gender: tempGender,
                                  interestedIn: tempInterested,
                                );
                                await ref
                                    .read(authRepositoryProvider)
                                    .updateProfile(updated);
                                ref.read(currentUserProvider.notifier).state =
                                    updated;
                                if (!mounted) return;
                                if (ctx.mounted) Navigator.of(ctx).pop();
                                await ref
                                    .read(sparksDeckProvider.notifier)
                                    .refresh();
                              } catch (e) {
                                setSheetState(() => isSaving = false);
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      backgroundColor: AppColors.error,
                                      content: Text('Could not save: $e'),
                                    ),
                                  );
                                }
                              }
                            },
                      child: isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Apply & Refresh',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showInviteCirclePicker(SparkProfile profile) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final experiences =
        ref.read(publishedExperiencesProvider).valueOrNull ?? const [];
    final upcoming = experiences.where((e) => !e.isPast).take(5).toList();

    if (upcoming.isEmpty) {
      await _handleAction(profile, action: 'spark');
      return;
    }

    final sheetBg = isDark ? AppColors.darkSurface : Colors.white;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;

    final chosen = await showModalBottomSheet<dynamic>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.fromLTRB(
          20,
          14,
          20,
          MediaQuery.of(ctx).padding.bottom + 20,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: mutedText.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Invite ${profile.displayName} to a Circle',
              style: AppTypography.titleMedium.copyWith(
                color: primaryText,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Send a Spark paired with a real local meetup invitation.',
              style: AppTypography.bodySmall.copyWith(color: mutedText),
            ),
            const SizedBox(height: 12),
            ...upcoming.map(
              (exp) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor:
                      (isDark
                              ? AppColors.brightViolet
                              : AppColors.primaryPurple)
                          .withValues(alpha: 0.14),
                  child: Text(exp.categoryIcon),
                ),
                title: Text(
                  exp.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.titleSmall.copyWith(
                    color: primaryText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: Text(
                  '${exp.venueName} · ${exp.city}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodySmall.copyWith(color: mutedText),
                ),
                trailing: Icon(
                  Icons.send_rounded,
                  size: 18,
                  color: isDark
                      ? AppColors.brightViolet
                      : AppColors.primaryPurple,
                ),
                onTap: () => Navigator.of(ctx).pop(exp),
              ),
            ),
          ],
        ),
      ),
    );

    if (chosen != null && mounted) {
      await _handleAction(
        profile,
        action: 'spark',
        inviteExperienceId: chosen.id as String,
        inviteTitle: chosen.title as String,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = ref.watch(currentUserProvider);
    final deckAsync = ref.watch(sparksDeckProvider);

    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.white;
    final elevatedBg = isDark ? AppColors.darkElevated : AppColors.warmIvory;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Status Pills: Filter & Daily Sparks Left
          Row(
            children: [
              GestureDetector(
                onTap: _showSparksFilterSheet,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 14,
                        color: isDark
                            ? AppColors.brightViolet
                            : AppColors.primaryPurple,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _preferenceLabel(user?.interestedIn ?? 'everyone'),
                        style: AppTypography.labelSmall.copyWith(
                          color: primaryText,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Spacer(),
              deckAsync.when(
                data: (state) => GestureDetector(
                  onTap: state.unlimitedSparks
                      ? null
                      : () async {
                          final ok = await LockedFeatureSheet.ensureUnlocked(
                            context,
                            ref,
                            featureKey: FeatureGateKeys.unlimitedSparks,
                          );
                          if (ok && mounted) {
                            ref.read(sparksDeckProvider.notifier).refresh();
                          }
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFF5E7E).withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFFFF5E7E).withValues(alpha: 0.38),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 14,
                          color: Color(0xFFFF5E7E),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          state.unlimitedSparks
                              ? 'Unlimited Sparks'
                              : '${state.sparksRemaining}/5 left today',
                          style: AppTypography.labelSmall.copyWith(
                            color: isDark
                                ? Colors.white
                                : const Color(0xFFE11D48),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Main Sparks Body
          deckAsync.when(
            loading: () => Container(
              height: 360,
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor),
              ),
              child: const Center(
                child: CircularProgressIndicator(
                  color: AppColors.primaryPurple,
                ),
              ),
            ),
            error: (err, _) => Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  Icon(Icons.auto_awesome_rounded, size: 36, color: mutedText),
                  const SizedBox(height: 10),
                  Text(
                    'Could not load Daily Sparks right now.',
                    style: AppTypography.titleSmall.copyWith(
                      color: primaryText,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () =>
                        ref.read(sparksDeckProvider.notifier).refresh(),
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
            data: (state) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (user != null && user.gender == null) ...[
                    GestureDetector(
                      onTap: _showSparksFilterSheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 11,
                        ),
                        decoration: BoxDecoration(
                          color: (isDark
                                  ? AppColors.brightViolet
                                  : AppColors.primaryPurple)
                              .withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: (isDark
                                    ? AppColors.brightViolet
                                    : AppColors.primaryPurple)
                                .withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.wc_rounded,
                              size: 18,
                              color: isDark
                                  ? AppColors.brightViolet
                                  : AppColors.primaryPurple,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Set your gender & preference to match men/women & join 50/50 circles',
                                style: AppTypography.bodySmall.copyWith(
                                  color: primaryText,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: isDark
                                  ? AppColors.brightViolet
                                  : AppColors.primaryPurple,
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  // Who Sparked You Teaser / Unlocked Bar
                  if (state.incomingCount > 0) ...[
                    _buildIncomingSparksCard(
                      state: state,
                      isDark: isDark,
                      cardBg: cardBg,
                      elevatedBg: elevatedBg,
                      borderColor: borderColor,
                      primaryText: primaryText,
                      mutedText: mutedText,
                    ),
                    const SizedBox(height: 14),
                  ],

                  if (state.profiles.isEmpty)
                    _buildEmptyDeckCard(
                      isDark: isDark,
                      cardBg: cardBg,
                      borderColor: borderColor,
                      primaryText: primaryText,
                      mutedText: mutedText,
                    )
                  else
                    _buildHeroSparkCard(
                      profile: state.profiles.first,
                      isDark: isDark,
                      cardBg: cardBg,
                      elevatedBg: elevatedBg,
                      borderColor: borderColor,
                      primaryText: primaryText,
                      mutedText: mutedText,
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildIncomingSparksCard({
    required SparksDeckState state,
    required bool isDark,
    required Color cardBg,
    required Color elevatedBg,
    required Color borderColor,
    required Color primaryText,
    required Color mutedText,
  }) {
    return GestureDetector(
      onTap: () async {
        if (!state.incomingUnlocked) {
          final ok = await LockedFeatureSheet.ensureUnlocked(
            context,
            ref,
            featureKey: FeatureGateKeys.seeWhoSparked,
          );
          if (ok && mounted) {
            await ref.read(sparksDeckProvider.notifier).refresh();
          }
        }
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(0xFFF59E0B).withValues(alpha: 0.45),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    size: 18,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${state.incomingCount} ${state.incomingCount == 1 ? 'person' : 'people'} sparked you!',
                        style: AppTypography.titleSmall.copyWith(
                          color: primaryText,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        state.incomingUnlocked
                            ? 'Tap a card below to spark back & start chatting'
                            : 'Unlock to reveal profiles & match instantly',
                        style: AppTypography.bodySmall.copyWith(
                          fontSize: 11.5,
                          color: mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!state.incomingUnlocked)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      gradient: AppColors.sunsetCtaGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'Reveal',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            if (state.incomingUnlocked && state.incomingItems.isNotEmpty) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 82,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: state.incomingItems.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final inc = state.incomingItems[index];
                    return GestureDetector(
                      onTap: () => _handleAction(
                        SparkProfile(
                          userId: inc.senderId,
                          displayName: inc.displayName,
                          avatarUrl: inc.avatarUrl,
                          bio: inc.bio,
                          city: inc.city,
                          gender: inc.gender,
                          isVerified: inc.isVerified,
                        ),
                        action: 'spark',
                      ),
                      child: Container(
                        width: 150,
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: elevatedBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          children: [
                            ClipOval(
                              child: SizedBox(
                                width: 42,
                                height: 42,
                                child: AppSmartImage(
                                  imagePath: inc.avatarUrl,
                                  isAvatar: true,
                                  nameHint: inc.displayName,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    inc.displayName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppTypography.labelMedium.copyWith(
                                      color: primaryText,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  Text(
                                    'Tap to match ✨',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? AppColors.brightViolet
                                          : AppColors.primaryPurple,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ] else if (!state.incomingUnlocked) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Row(
                    children: List.generate(
                      state.incomingCount.clamp(1, 4),
                      (idx) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: CircleAvatar(
                          radius: 18,
                          backgroundColor: isDark
                              ? AppColors.darkElevated
                              : AppColors.creamElevated,
                          child: const Icon(Icons.person_rounded, size: 18),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeroSparkCard({
    required SparkProfile profile,
    required bool isDark,
    required Color cardBg,
    required Color elevatedBg,
    required Color borderColor,
    required Color primaryText,
    required Color mutedText,
  }) {
    final genderBadge = profile.gender == 'woman'
        ? 'Woman'
        : (profile.gender == 'man'
              ? 'Man'
              : (profile.gender == 'non_binary' ? 'Non-binary' : null));

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: borderColor, width: 0.95),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.36 : 0.08),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Large Photo Section
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(25)),
            child: SizedBox(
              height: 300,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  AppSmartImage(
                    imagePath: profile.avatarUrl,
                    isAvatar: true,
                    nameHint: profile.displayName,
                    fit: BoxFit.cover,
                    placeholder: Container(
                      color: elevatedBg,
                      child: const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primaryPurple,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          Color(0x22000000),
                          Color(0xDD110B1E),
                        ],
                        stops: [0.35, 0.62, 1.0],
                      ),
                    ),
                  ),
                  if (genderBadge != null)
                    Positioned(
                      top: 14,
                      left: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Text(
                          genderBadge,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 18,
                    right: 18,
                    bottom: 16,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                profile.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 23,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            if (profile.isVerified) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.verified_rounded,
                                size: 20,
                                color: Color(0xFF10B981),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 14,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              profile.city.isNotEmpty
                                  ? profile.city
                                  : 'Nearby Explorer',
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFFFF5E7E,
                                ).withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                profile.primaryIntent,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bio, Interests & Action Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.bio.isNotEmpty
                      ? profile.bio
                      : 'Always up for good coffee, genuine conversations, and memorable local experiences.',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: AppTypography.bodyMedium.copyWith(
                    color: primaryText,
                    height: 1.45,
                  ),
                ),
                if (profile.interests.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: profile.interests.take(4).map((tag) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: elevatedBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: borderColor, width: 0.8),
                        ),
                        child: Text(
                          tag,
                          style: AppTypography.labelSmall.copyWith(
                            color: primaryText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 18),
                Row(
                  children: [
                    // Pass
                    InkWell(
                      onTap: _isActing
                          ? null
                          : () => _handleAction(profile, action: 'pass'),
                      borderRadius: BorderRadius.circular(28),
                      child: Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: elevatedBg,
                          shape: BoxShape.circle,
                          border: Border.all(color: borderColor),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          color: mutedText,
                          size: 24,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Invite to Circle
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isActing
                            ? null
                            : () => _showInviteCirclePicker(profile),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          foregroundColor: isDark
                              ? AppColors.brightViolet
                              : AppColors.primaryPurple,
                          side: BorderSide(
                            color:
                                (isDark
                                        ? AppColors.brightViolet
                                        : AppColors.primaryPurple)
                                    .withValues(alpha: 0.45),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(24),
                          ),
                        ),
                        icon: const Icon(Icons.local_cafe_rounded, size: 17),
                        label: const Text(
                          'Invite',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Send Spark
                    Expanded(
                      flex: 2,
                      child: GestureDetector(
                        onTap: _isActing
                            ? null
                            : () => _handleAction(profile, action: 'spark'),
                        child: Container(
                          height: 50,
                          decoration: BoxDecoration(
                            gradient: AppColors.sunsetCtaGradient,
                            borderRadius: BorderRadius.circular(25),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFFFF5E7E,
                                ).withValues(alpha: 0.35),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (_isActing)
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              else ...[
                                const Icon(
                                  Icons.auto_awesome_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                const Text(
                                  'Send Spark',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14.5,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyDeckCard({
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required Color primaryText,
    required Color mutedText,
  }) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFF5E7E).withValues(alpha: 0.14),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              size: 30,
              color: Color(0xFFFF5E7E),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'You\'re all caught up on Daily Sparks!',
            textAlign: TextAlign.center,
            style: AppTypography.titleMedium.copyWith(
              color: primaryText,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Broaden your "Interested In" filter or switch cities to discover more people nearby.',
            textAlign: TextAlign.center,
            style: AppTypography.bodySmall.copyWith(
              color: mutedText,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _showSparksFilterSheet,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Preferences'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: () =>
                      ref.read(sparksDeckProvider.notifier).refresh(),
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    backgroundColor: isDark
                        ? AppColors.brightViolet
                        : AppColors.primaryPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text('Refresh'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
