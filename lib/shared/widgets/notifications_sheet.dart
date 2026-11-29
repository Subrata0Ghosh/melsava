import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';
import '../../features/notifications/data/notifications_repository.dart';

/// In-app Notifications Center backed by Supabase `public.app_notifications`.
class NotificationsSheet extends ConsumerWidget {
  const NotificationsSheet({super.key});

  static Future<void> show(BuildContext context) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const NotificationsSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.darkSurface : AppColors.white;
    final cardBg = isDark ? AppColors.darkElevated : AppColors.warmIvory;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;

    final notifAsync = ref.watch(appNotificationsProvider);
    final items = notifAsync.valueOrNull ?? const <AppNotificationItem>[];
    final hasUnread = items.any((i) => !i.isRead);

    return Container(
      height: MediaQuery.of(context).size.height * 0.72,
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: borderColor, width: 0.9),
      ),
      child: Column(
        children: [
          Container(
            margin: const EdgeInsets.only(top: 12, bottom: 8),
            width: 44,
            height: 4.5,
            decoration: BoxDecoration(
              color: mutedText.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 16, 12),
            child: Row(
              children: [
                Icon(
                  Icons.notifications_active_rounded,
                  color: isDark
                      ? AppColors.brightViolet
                      : AppColors.primaryPurple,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Notifications',
                    style: AppTypography.titleLarge.copyWith(
                      color: primaryText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (hasUnread)
                  TextButton(
                    onPressed: () async {
                      await ref
                          .read(notificationsRepositoryProvider)
                          .markAllAsRead();
                      ref.invalidate(appNotificationsProvider);
                    },
                    child: const Text('Mark all read'),
                  ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: mutedText),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: borderColor),
          Expanded(
            child: notifAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => Center(
                child: Text(
                  'Could not load notifications right now.',
                  style: AppTypography.bodyMedium.copyWith(color: mutedText),
                ),
              ),
              data: (list) {
                if (list.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.notifications_none_rounded,
                            size: 46,
                            color: mutedText.withValues(alpha: 0.6),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'You\'re all caught up!',
                            style: AppTypography.titleMedium.copyWith(
                              color: primaryText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Mutual matches, waitlist promotions, and meetup updates will appear here.',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodySmall.copyWith(
                              color: mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final item = list[idx];
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        if (!item.isRead) {
                          ref
                              .read(notificationsRepositoryProvider)
                              .markAsRead(item.id)
                              .then((_) {
                                ref.invalidate(appNotificationsProvider);
                              });
                        }
                        Navigator.of(context).pop();
                        if (item.type == 'incoming_spark') {
                          context.go('/discover?tab=sparks');
                        } else if (item.connectionId != null &&
                            item.connectionId!.isNotEmpty) {
                          context.go('/connections');
                        } else if (item.experienceId != null &&
                            item.experienceId!.isNotEmpty) {
                          context.push('/e/${item.experienceId}');
                        } else if (item.type.startsWith('verification')) {
                          context.go('/profile');
                        } else {
                          context.push('/inbox');
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: item.isRead
                              ? cardBg
                              : (isDark
                                    ? AppColors.brightViolet.withValues(
                                        alpha: 0.14,
                                      )
                                    : AppColors.primaryPurple.withValues(
                                        alpha: 0.08,
                                      )),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: item.isRead
                                ? borderColor
                                : (isDark
                                      ? AppColors.brightViolet
                                      : AppColors.primaryPurple),
                            width: 0.9,
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              item.connectionId != null
                                  ? Icons.favorite_rounded
                                  : Icons.event_available_rounded,
                              size: 20,
                              color: item.connectionId != null
                                  ? AppColors.vividCoral
                                  : (isDark
                                        ? AppColors.brightViolet
                                        : AppColors.primaryPurple),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    item.title,
                                    style: AppTypography.titleSmall.copyWith(
                                      color: primaryText,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (item.body.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      item.body,
                                      style: AppTypography.bodySmall.copyWith(
                                        color: mutedText,
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 4),
                                  Text(
                                    DateFormat(
                                      'MMM d · h:mm a',
                                    ).format(item.createdAt),
                                    style: AppTypography.labelSmall.copyWith(
                                      color: mutedText,
                                      fontSize: 10.5,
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
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
