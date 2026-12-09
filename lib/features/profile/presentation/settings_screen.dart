import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/local_notification_service.dart';
import '../../../core/services/supabase_service.dart';
import '../../../core/utils/external_links.dart';
import '../../../shared/widgets/confirmation_dialog.dart';
import '../../../shared/widgets/location_venue_picker_sheet.dart';
import '../../../shared/widgets/botanical_leaf_decoration.dart';
import '../../../shared/widgets/locked_feature_sheet.dart';
import '../../auth/domain/app_user.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../connections/data/connections_repository.dart';
import '../../entitlements/domain/entitlement_models.dart';
import '../data/notification_settings_provider.dart';
import 'widgets/selfie_verification_sheet.dart';

/// Screen 13 (from 15-screen master mosaic): Complete Functional Settings Screen
///
/// Features:
/// - Pinned App Bar with back button & "Settings" title (never scrolls away or pulls blank void)
/// - Clean card-style settings rows with distinct icons & disclosure arrows
/// - Account & Security: Interactive sheet with email, password reset, 2FA toggle, active sessions
/// - Notifications: Interactive sheet with live toggle switches for RSVPs, matches, radar, sound
/// - Privacy & Safety: Interactive sheet with profile visibility, radar ghost mode, venue safety info
/// - Preferences & City: Launches LocationVenuePickerSheet with worldwide cities & venue tags
/// - Help & Support: Interactive FAQ accordion, live concierge chat, support email copy
/// - About MELSAVA: Direct navigation to /about (Screen 15)
/// - Sign Out: ConfirmationDialog with auth signOut & routing to /welcome
final _appPackageInfoProvider = FutureProvider<PackageInfo>(
  (ref) => PackageInfo.fromPlatform(),
);

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryTextColor = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1E1435);
    final mutedTextColor = isDark
        ? AppColors.darkMutedText
        : const Color(0xFF7E7394);
    final cardBg = isDark ? const Color(0xFF1B1528) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF332A45)
        : const Color(0xFFEDE9FE);
    final currentUser = ref.watch(currentUserProvider);
    final isModerator = ref.watch(isModeratorProvider).valueOrNull ?? false;
    final packageInfo = ref.watch(_appPackageInfoProvider).valueOrNull;
    final versionLabel = packageInfo != null
        ? 'v${packageInfo.version} (Build ${packageInfo.buildNumber})'
        : 'v1.2.0';

    return Scaffold(
      backgroundColor: isDark
          ? const Color(0xFF1D142E)
          : const Color(0xFFFFFDF9),
      body: AmbientNatureBackdrop(
        showTopLeaf: true,
        showBottomLeaf: true,
        leafStyle: BotanicalLeafStyle.wildGrass,
        leafColors: BotanicalLeafDecoration.warmOlive,
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // ── Pinned Top Header (Never drags down or reveals blank space) ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: cardBg,
                        shape: BoxShape.circle,
                        border: Border.all(color: borderColor, width: 0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: IconButton(
                        padding: EdgeInsets.zero,
                        icon: Icon(
                          Icons.arrow_back_rounded,
                          color: primaryTextColor,
                          size: 20,
                        ),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/profile');
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 14),
                    Text(
                      'Settings',
                      style: AppTypography.titleLarge.copyWith(
                        fontWeight: FontWeight.w800,
                        color: primaryTextColor,
                        fontSize: 20,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Clamping Scrollable Settings Content ──
              Expanded(
                child: ListView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 10,
                  ),
                  children: [
                    _buildCardGroup(
                      cardBg: cardBg,
                      borderColor: borderColor,
                      children: [
                        _buildSettingsRow(
                          icon: Icons.shield_outlined,
                          title: 'Account & Security',
                          subtitle: 'Email, password & active sessions',
                          onTap: () => _showAccountSecuritySheet(
                            context,
                            ref,
                            isDark,
                            currentUser,
                          ),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.notifications_none_rounded,
                          title: 'Notifications',
                          subtitle: 'RSVP alerts, matches & radar',
                          onTap: () =>
                              _showNotificationsSheet(context, ref, isDark),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.verified_user_outlined,
                          title: 'Selfie Identity Verification',
                          subtitle: currentUser?.isVerified == true
                              ? 'Verified member badge active'
                              : 'Verify with a quick pose selfie (Free)',
                          onTap: () => SelfieVerificationSheet.show(context),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.workspace_premium_outlined,
                          title: 'MELSAVA+ & Feature Passes',
                          subtitle: 'Complimentary Early-Access perks & upgrades',
                          onTap: () => LockedFeatureSheet.ensureUnlocked(
                            context,
                            ref,
                            featureKey: FeatureGateKeys.ghostMode,
                          ),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.lock_outline_rounded,
                          title: 'Privacy & Safety',
                          subtitle: 'Radar ghost mode & venue verification',
                          onTap: () =>
                              _showPrivacySafetySheet(context, ref, isDark),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.tune_rounded,
                          title: 'Preferences & City',
                          subtitle: 'Change city & preferred event venues',
                          onTap: () => LocationVenuePickerSheet.show(context),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.help_outline_rounded,
                          title: 'Help & Support',
                          subtitle: 'FAQs, live concierge & safety pledge',
                          onTap: () => _showHelpSupportSheet(context, isDark),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.menu_book_rounded,
                          title: 'Community Guidelines',
                          subtitle: '10 core rules for respectful meetups',
                          onTap: () => context.push('/community-guidelines'),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.star_rate_rounded,
                          title: 'Rate MELSAVA',
                          subtitle: 'Enjoying the app? Rate us on Google Play',
                          onTap: () => _showRateAppDialog(context, isDark),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.system_update_rounded,
                          title: 'Check for App Updates',
                          subtitle: '$versionLabel · Google Play Store',
                          onTap: () => AppUpdateService.instance
                              .promptUpdateIfAvailable(context, manual: true),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        _buildDivider(borderColor),
                        _buildSettingsRow(
                          icon: Icons.info_outline_rounded,
                          title: 'About MELSAVA',
                          subtitle: '$versionLabel · Philosophy & terms',
                          onTap: () => context.push('/about'),
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                          isDark: isDark,
                        ),
                        if (isModerator) ...[
                          _buildDivider(borderColor),
                          _buildSettingsRow(
                            icon: Icons.admin_panel_settings_outlined,
                            title: 'Moderation Console',
                            subtitle: 'Review flagged members & reports',
                            onTap: () => context.push('/moderation'),
                            primaryTextColor: primaryTextColor,
                            mutedTextColor: mutedTextColor,
                            isDark: isDark,
                          ),
                        ],
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Sign Out Card
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: borderColor, width: 0.9),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 4,
                        ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.error.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.logout_rounded,
                            color: AppColors.error,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          'Sign Out',
                          style: AppTypography.labelLarge.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.error,
                            fontSize: 14.5,
                          ),
                        ),
                        subtitle: Text(
                          'Sign out of your active session on this device',
                          style: TextStyle(
                            color: mutedTextColor,
                            fontSize: 11.5,
                          ),
                        ),
                        trailing: const Icon(
                          Icons.chevron_right_rounded,
                          color: AppColors.error,
                          size: 20,
                        ),
                        onTap: () async {
                          final confirm = await ConfirmationDialog.show(
                            context,
                            title: 'Sign Out',
                            message:
                                'Are you sure you want to sign out of MELSAVA?',
                            confirmLabel: 'Sign Out',
                            isDestructive: true,
                          );
                          if (confirm == true) {
                            ref.read(currentUserProvider.notifier).state = null;
                            await ref.read(authRepositoryProvider).signOut();
                            if (context.mounted) {
                              context.go('/welcome');
                            }
                          }
                        },
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Deactivate or Delete Account Card
                    Container(
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: const Color(0xFFF43F5E).withValues(alpha: 0.3),
                          width: 0.9,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.02),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 18,
                          vertical: 4,
                        ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF43F5E,
                            ).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.person_off_rounded,
                            color: Color(0xFFF43F5E),
                            size: 20,
                          ),
                        ),
                        title: Text(
                          'Deactivate or Delete Account',
                          style: AppTypography.labelLarge.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? const Color(0xFFFB7185)
                                : const Color(0xFFE11D48),
                            fontSize: 14.5,
                          ),
                        ),
                        subtitle: Text(
                          'Temporary break or permanent account removal',
                          style: TextStyle(
                            color: mutedTextColor,
                            fontSize: 11.5,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: isDark
                              ? const Color(0xFFFB7185)
                              : const Color(0xFFE11D48),
                          size: 20,
                        ),
                        onTap: () => _showAccountDeactivationOrDeletionSheet(
                          context,
                          ref,
                          isDark,
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),
                    Center(
                      child: Text(
                        'MELSAVA $versionLabel\nCrafted for authentic, face-to-face connections.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodySmall.copyWith(
                          color: mutedTextColor.withValues(alpha: 0.8),
                          fontSize: 11.5,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 1. ACCOUNT & SECURITY SHEET
  // ──────────────────────────────────────────────────────────────────────────
  void _showAccountSecuritySheet(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
    AppUser? user,
  ) {
    HapticFeedback.lightImpact();
    final cardBg = isDark ? const Color(0xFF221A33) : Colors.white;
    final primaryTextColor = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1E1435);
    final mutedTextColor = isDark
        ? AppColors.darkMutedText
        : const Color(0xFF7E7394);
    final borderColor = isDark
        ? const Color(0xFF382E4D)
        : const Color(0xFFEDE9FE);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark
          ? const Color(0xFF1D142E)
          : const Color(0xFFFAF7F4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final email = user?.email ?? 'Not signed in';
          final displayName =
              (user?.displayName != null &&
                  user!.displayName!.trim().isNotEmpty)
              ? user.displayName!.trim()
              : 'MELSAVA Member';
          final authPhone =
              SupabaseService.client?.auth.currentUser?.phone?.trim() ?? '';

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom + 24,
              left: 20,
              right: 20,
              top: 14,
            ),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Pull pill
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: mutedTextColor.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.brightViolet.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.shield_rounded,
                          color: AppColors.brightViolet,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Account & Security',
                              style: AppTypography.titleMedium.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: primaryTextColor,
                              ),
                            ),
                            Text(
                              'Manage login credentials and secure your account',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: mutedTextColor),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/profile');
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Account details card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: borderColor, width: 0.9),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'REGISTERED CREDENTIALS',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.1,
                            color: AppColors.brightViolet,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Icon(
                              Icons.person_outline_rounded,
                              size: 18,
                              color: mutedTextColor,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Display Name',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 13,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                displayName,
                                textAlign: TextAlign.end,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: primaryTextColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          children: [
                            Icon(
                              Icons.email_outlined,
                              size: 18,
                              color: mutedTextColor,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Email',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 13,
                              ),
                            ),
                            const Spacer(),
                            Flexible(
                              child: Text(
                                email,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: primaryTextColor,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xFF10B981,
                                ).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(0xFF10B981),
                                    size: 12,
                                  ),
                                  SizedBox(width: 3),
                                  Text(
                                    'Verified',
                                    style: TextStyle(
                                      color: Color(0xFF10B981),
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const Divider(height: 20),
                        Row(
                          children: [
                            Icon(
                              Icons.phone_outlined,
                              size: 18,
                              color: mutedTextColor,
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Phone',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 13,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              authPhone.isNotEmpty ? authPhone : 'Email Auth',
                              style: TextStyle(
                                color: primaryTextColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Change Password Button
                  InkWell(
                    onTap: () => _showChangePasswordDialog(context, isDark),
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor, width: 0.9),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color:
                                  (isDark
                                          ? AppColors.brightViolet
                                          : AppColors.primaryPurple)
                                      .withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.key_rounded,
                              size: 18,
                              color: isDark
                                  ? AppColors.brightViolet
                                  : AppColors.primaryPurple,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Change Password',
                                  style: TextStyle(
                                    color: primaryTextColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  'Update your secret password regularly',
                                  style: TextStyle(
                                    color: mutedTextColor,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: mutedTextColor,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 2FA Switch Card
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor, width: 0.9),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFF10B981,
                            ).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.phonelink_lock_rounded,
                            size: 18,
                            color: Color(0xFF10B981),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      'Email & OAuth Protection',
                                      style: TextStyle(
                                        color: primaryTextColor,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(
                                        0xFF10B981,
                                      ).withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: const Text(
                                      'Active',
                                      style: TextStyle(
                                        color: Color(0xFF10B981),
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                'Protected with verified email login, encrypted session storage & selfie identity checks.',
                                style: TextStyle(
                                  color: mutedTextColor,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Active Devices Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor, width: 0.9),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'ACTIVE SESSIONS',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                                color: mutedTextColor,
                              ),
                            ),
                            InkWell(
                              onTap: () async {
                                HapticFeedback.lightImpact();
                                try {
                                  await SupabaseService.client?.auth.signOut(
                                    scope: SignOutScope.others,
                                  );
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'All other remote sessions signed out.',
                                        ),
                                        duration: Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                } catch (e) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'Could not sign out other sessions: $e',
                                        ),
                                        backgroundColor: AppColors.error,
                                      ),
                                    );
                                  }
                                }
                              },
                              child: const Text(
                                'Log out other sessions',
                                style: TextStyle(
                                  color: AppColors.brightViolet,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            const Icon(
                              Icons.phone_android_rounded,
                              size: 18,
                              color: Color(0xFF10B981),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Android Device • Current session (Active now)',
                                style: TextStyle(
                                  color: primaryTextColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 12),

                  // Deactivate or Delete Account Button
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      _showAccountDeactivationOrDeletionSheet(
                        context,
                        ref,
                        isDark,
                      );
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: const Color(
                            0xFFF43F5E,
                          ).withValues(alpha: 0.35),
                          width: 0.9,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xFFF43F5E,
                              ).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.person_off_rounded,
                              size: 18,
                              color: Color(0xFFF43F5E),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Deactivate or Delete Account',
                                  style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFFFB7185)
                                        : const Color(0xFFE11D48),
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                                Text(
                                  'Temporary pause or permanent removal',
                                  style: TextStyle(
                                    color: mutedTextColor,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: mutedTextColor,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 18),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showAccountDeactivationOrDeletionSheet(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
  ) {
    HapticFeedback.lightImpact();
    final cardBg = isDark ? const Color(0xFF221A33) : Colors.white;
    final primaryTextColor = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1E1435);
    final mutedTextColor = isDark
        ? AppColors.darkMutedText
        : const Color(0xFF7E7394);
    final borderColor = isDark
        ? const Color(0xFF382E4D)
        : const Color(0xFFEDE9FE);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark
          ? const Color(0xFF1D142E)
          : const Color(0xFFFAF7F4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (bottomSheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(bottomSheetContext).viewInsets.bottom + 28,
          left: 20,
          right: 20,
          top: 14,
        ),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Pull pill
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: mutedTextColor.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF43F5E).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.person_off_rounded,
                      color: Color(0xFFF43F5E),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Deactivate or Delete',
                          style: AppTypography.titleMedium.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            color: primaryTextColor,
                          ),
                        ),
                        Text(
                          'Choose between a temporary break or permanent removal',
                          style: TextStyle(
                            color: mutedTextColor,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: mutedTextColor),
                    onPressed: () => Navigator.of(bottomSheetContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // ── Option 1: Temporary Deactivation ──
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor, width: 1.0),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF59E0B,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.pause_circle_outline_rounded,
                            color: Color(0xFFF59E0B),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Deactivate Temporarily',
                                style: TextStyle(
                                  color: primaryTextColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const Text(
                                'Take a break • Reactivate anytime',
                                style: TextStyle(
                                  color: Color(0xFFF59E0B),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Your profile, photo, and experiences will be hidden from everyone on MELSAVA. Your connections and chat history remain safe. Simply sign back in whenever you are ready to reactivate.',
                      style: TextStyle(
                        color: mutedTextColor,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFF59E0B),
                          side: const BorderSide(
                            color: Color(0xFFF59E0B),
                            width: 1.2,
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () async {
                          Navigator.of(bottomSheetContext).pop();
                          final confirm = await ConfirmationDialog.show(
                            context,
                            title: 'Deactivate Account?',
                            message:
                                'Your profile will be hidden from other members. You will be signed out, and you can reactivate anytime simply by logging back in.',
                            confirmLabel: 'Deactivate',
                            isDestructive: false,
                          );
                          if (confirm != true || !context.mounted) return;
                          final messenger = ScaffoldMessenger.of(context);
                          await ref
                              .read(authRepositoryProvider)
                              .deactivateAccount();
                          ref.read(currentUserProvider.notifier).state = null;
                          if (context.mounted) {
                            context.go('/welcome');
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Account deactivated. Log back in anytime to reactivate! 👋',
                                ),
                                duration: Duration(seconds: 4),
                              ),
                            );
                          }
                        },
                        child: const Text(
                          'Deactivate Account',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // ── Option 2: Permanent Deletion ──
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFFF43F5E).withValues(alpha: 0.4),
                    width: 1.0,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFF43F5E).withValues(alpha: 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: const Color(
                              0xFFF43F5E,
                            ).withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.delete_forever_rounded,
                            color: Color(0xFFF43F5E),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Delete Account Permanently',
                                style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFFFB7185)
                                      : const Color(0xFFE11D48),
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const Text(
                                'Irreversible • Immediate wipe',
                                style: TextStyle(
                                  color: Color(0xFFF43F5E),
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'All your personal data, profile photos, connections, chat history, and RSVPs will be permanently erased. You will not be able to recover this account.',
                      style: TextStyle(
                        color: mutedTextColor,
                        fontSize: 12.5,
                        height: 1.45,
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFF43F5E),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(bottomSheetContext).pop();
                          _showPermanentDeleteConfirmationDialog(
                            context,
                            ref,
                            isDark,
                          );
                        },
                        child: const Text(
                          'Delete Account Permanently',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  void _showPermanentDeleteConfirmationDialog(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
  ) {
    final textController = TextEditingController();
    bool isDeleting = false;
    String? localError;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final canDelete = textController.text.trim() == 'DELETE';
          final cardBg = isDark ? const Color(0xFF221A33) : Colors.white;
          final primaryTextColor = isDark
              ? AppColors.darkTextPrimary
              : const Color(0xFF1E1435);
          final mutedTextColor = isDark
              ? AppColors.darkMutedText
              : const Color(0xFF7E7394);

          return AlertDialog(
            backgroundColor: cardBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF43F5E).withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.warning_amber_rounded,
                    color: Color(0xFFF43F5E),
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Confirm Deletion',
                    style: TextStyle(
                      color: primaryTextColor,
                      fontWeight: FontWeight.w800,
                      fontSize: 17,
                    ),
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'All your personal data, profile photos, connections, chat history, and RSVPs will be permanently erased. This action CANNOT be undone.',
                  style: TextStyle(
                    color: mutedTextColor,
                    fontSize: 12.5,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Please type "DELETE" below to confirm permanent removal:',
                  style: TextStyle(
                    color: primaryTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: textController,
                  autofocus: true,
                  enabled: !isDeleting,
                  onChanged: (_) => setDialogState(() {}),
                  style: TextStyle(
                    color: primaryTextColor,
                    fontWeight: FontWeight.w600,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Type DELETE',
                    hintStyle: TextStyle(
                      color: mutedTextColor.withValues(alpha: 0.6),
                    ),
                    filled: true,
                    fillColor: isDark
                        ? const Color(0xFF1A1329)
                        : const Color(0xFFF8F6FD),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: const Color(0xFFF43F5E).withValues(alpha: 0.5),
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(
                        color: Color(0xFFF43F5E),
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
                if (localError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    localError!,
                    style: const TextStyle(
                      color: Color(0xFFF43F5E),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: isDeleting
                    ? null
                    : () => Navigator.of(dialogCtx).pop(),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    color: mutedTextColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF43F5E),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: (!canDelete || isDeleting)
                    ? null
                    : () async {
                        setDialogState(() {
                          isDeleting = true;
                          localError = null;
                        });
                        try {
                          await ref
                              .read(authRepositoryProvider)
                              .deleteAccountPermanent();
                          ref.read(currentUserProvider.notifier).state = null;
                          if (!context.mounted) return;
                          Navigator.of(dialogCtx).pop();
                          context.go('/welcome');
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Your MELSAVA account and personal data have been permanently deleted.',
                              ),
                              duration: Duration(seconds: 4),
                            ),
                          );
                        } catch (err) {
                          setDialogState(() {
                            isDeleting = false;
                            final errStr = err.toString();
                            if (errStr.contains('recent_login_required') ||
                                errStr.contains('re-authenticate') ||
                                errStr.contains('recent')) {
                              localError =
                                  'For security, please sign out and sign back in before deleting your account.';
                            } else {
                              localError =
                                  'Account deletion failed: $err. Please re-authenticate and try again.';
                            }
                          });
                        }
                      },
                child: isDeleting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Permanently Delete',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showChangePasswordDialog(BuildContext context, bool isDark) {
    final newPwController = TextEditingController();
    final confirmPwController = TextEditingController();
    bool isUpdating = false;
    String? localError;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
          ),
          title: Text(
            'Change Password',
            style: TextStyle(
              color: isDark ? AppColors.darkTextPrimary : AppColors.deepPlum,
              fontWeight: FontWeight.w800,
              fontSize: 18,
            ),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: newPwController,
                obscureText: true,
                style: TextStyle(
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.deepPlum,
                ),
                decoration: InputDecoration(
                  labelText: 'New Password (min 6 chars)',
                  labelStyle: TextStyle(
                    color: isDark
                        ? AppColors.darkMutedText
                        : AppColors.mutedText,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: confirmPwController,
                obscureText: true,
                style: TextStyle(
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.deepPlum,
                ),
                decoration: InputDecoration(
                  labelText: 'Confirm New Password',
                  labelStyle: TextStyle(
                    color: isDark
                        ? AppColors.darkMutedText
                        : AppColors.mutedText,
                  ),
                ),
              ),
              if (localError != null) ...[
                const SizedBox(height: 10),
                Text(
                  localError!,
                  style: const TextStyle(color: AppColors.error, fontSize: 12),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isUpdating
                  ? null
                  : () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? AppColors.brightViolet
                    : AppColors.primaryPurple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: isUpdating
                  ? null
                  : () async {
                      final newPw = newPwController.text.trim();
                      if (newPw.length < 6) {
                        setDialogState(
                          () => localError =
                              'Password must be at least 6 characters.',
                        );
                        return;
                      }
                      if (newPw != confirmPwController.text.trim()) {
                        setDialogState(
                          () => localError = 'New passwords do not match.',
                        );
                        return;
                      }
                      setDialogState(() {
                        isUpdating = true;
                        localError = null;
                      });
                      try {
                        final client = SupabaseService.client;
                        if (client == null ||
                            client.auth.currentUser == null) {
                          throw Exception('Please sign in again to update.');
                        }
                        await client.auth.updateUser(
                          UserAttributes(password: newPw),
                        );
                        if (!dialogCtx.mounted) return;
                        Navigator.of(dialogCtx).pop();
                        if (context.mounted) {
                          HapticFeedback.mediumImpact();
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Password updated securely!'),
                              backgroundColor: Color(0xFF10B981),
                            ),
                          );
                        }
                      } catch (e) {
                        setDialogState(() {
                          isUpdating = false;
                          localError = e
                              .toString()
                              .replaceFirst('Exception: ', '');
                        });
                      }
                    },
              child: isUpdating
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text(
                      'Update Password',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 2. NOTIFICATIONS SHEET
  // ──────────────────────────────────────────────────────────────────────────
  void _showNotificationsSheet(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
  ) {
    HapticFeedback.lightImpact();
    final cardBg = isDark ? const Color(0xFF221A33) : Colors.white;
    final primaryTextColor = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1E1435);
    final mutedTextColor = isDark
        ? AppColors.darkMutedText
        : const Color(0xFF7E7394);
    final borderColor = isDark
        ? const Color(0xFF382E4D)
        : const Color(0xFFEDE9FE);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark
          ? const Color(0xFF1D142E)
          : const Color(0xFFFAF7F4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Consumer(
        builder: (context, sheetRef, _) {
          final prefs = sheetRef.watch(notificationPreferencesProvider);
          final notifier = sheetRef.read(
            notificationPreferencesProvider.notifier,
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 4.5,
                    decoration: BoxDecoration(
                      color: mutedTextColor.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.brightViolet.withValues(alpha: 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_active_rounded,
                        color: AppColors.brightViolet,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Notification Preferences',
                            style: AppTypography.titleMedium.copyWith(
                              fontWeight: FontWeight.w800,
                              fontSize: 18,
                              color: primaryTextColor,
                            ),
                          ),
                          Text(
                            'Saved automatically across sessions',
                            style: TextStyle(
                              color: mutedTextColor,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.close_rounded, color: mutedTextColor),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                Container(
                  decoration: BoxDecoration(
                    color: cardBg,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: borderColor, width: 0.9),
                  ),
                  child: Column(
                    children: [
                      _buildSwitchTile(
                        title: 'Experience Invites & RSVPs',
                        subtitle:
                            'Notifications when spots open or invites arrive',
                        value: prefs.rsvpAlerts,
                        onChanged: (val) {
                          if (val) {
                            LocalNotificationService.instance
                                .requestPermissionIfNeeded();
                          }
                          notifier.update(prefs.copyWith(rsvpAlerts: val));
                        },
                        primaryTextColor: primaryTextColor,
                        mutedTextColor: mutedTextColor,
                      ),
                      Divider(
                        height: 1,
                        color: borderColor,
                        indent: 16,
                        endIndent: 16,
                      ),
                      _buildSwitchTile(
                        title: 'Matches & Mutual Messages',
                        subtitle:
                            'Direct chat messages from experience connections',
                        value: prefs.matchMessages,
                        onChanged: (val) {
                          if (val) {
                            LocalNotificationService.instance
                                .requestPermissionIfNeeded();
                          }
                          notifier.update(prefs.copyWith(matchMessages: val));
                        },
                        primaryTextColor: primaryTextColor,
                        mutedTextColor: mutedTextColor,
                      ),
                      Divider(
                        height: 1,
                        color: borderColor,
                        indent: 16,
                        endIndent: 16,
                      ),
                      _buildSwitchTile(
                        title: 'Activity Radar & Nearby',
                        subtitle:
                            'Alerts when people gather near your favorite venues',
                        value: prefs.radarAlerts,
                        onChanged: (val) {
                          if (val) {
                            LocalNotificationService.instance
                                .requestPermissionIfNeeded();
                          }
                          notifier.update(prefs.copyWith(radarAlerts: val));
                        },
                        primaryTextColor: primaryTextColor,
                        mutedTextColor: mutedTextColor,
                      ),
                      Divider(
                        height: 1,
                        color: borderColor,
                        indent: 16,
                        endIndent: 16,
                      ),
                      _buildSwitchTile(
                        title: '24h Event Reminders',
                        subtitle:
                            'Timely prompts before your confirmed meetups',
                        value: prefs.reminders,
                        onChanged: (val) {
                          if (val) {
                            LocalNotificationService.instance
                                .requestPermissionIfNeeded();
                          }
                          notifier.update(prefs.copyWith(reminders: val));
                        },
                        primaryTextColor: primaryTextColor,
                        mutedTextColor: mutedTextColor,
                      ),
                      Divider(
                        height: 1,
                        color: borderColor,
                        indent: 16,
                        endIndent: 16,
                      ),
                      _buildSwitchTile(
                        title: 'Sound & Vibration Feedback',
                        subtitle:
                            'Subtle sound waves and haptic tactile clicks',
                        value: prefs.soundHaptics,
                        onChanged: (val) =>
                            notifier.update(prefs.copyWith(soundHaptics: val)),
                        primaryTextColor: primaryTextColor,
                        mutedTextColor: mutedTextColor,
                      ),
                      Divider(
                        height: 1,
                        color: borderColor,
                        indent: 16,
                        endIndent: 16,
                      ),
                      _buildSwitchTile(
                        title: 'Weekend City Digest',
                        subtitle:
                            'Weekly roundup of curated experiences in your city',
                        value: prefs.weeklyDigest,
                        onChanged: (val) =>
                            notifier.update(prefs.copyWith(weeklyDigest: val)),
                        primaryTextColor: primaryTextColor,
                        mutedTextColor: mutedTextColor,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  static Widget _buildSwitchTile({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color primaryTextColor,
    required Color mutedTextColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: primaryTextColor,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(color: mutedTextColor, fontSize: 11),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: value,
            activeColor: AppColors.brightViolet,
            onChanged: (val) {
              HapticFeedback.lightImpact();
              onChanged(val);
            },
          ),
        ],
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 3. PRIVACY & SAFETY SHEET
  // ──────────────────────────────────────────────────────────────────────────
  void _showPrivacySafetySheet(
    BuildContext context,
    WidgetRef ref,
    bool isDark,
  ) {
    HapticFeedback.lightImpact();
    final cardBg = isDark ? const Color(0xFF221A33) : Colors.white;
    final primaryTextColor = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1E1435);
    final mutedTextColor = isDark
        ? AppColors.darkMutedText
        : const Color(0xFF7E7394);
    final borderColor = isDark
        ? const Color(0xFF382E4D)
        : const Color(0xFFEDE9FE);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark
          ? const Color(0xFF1D142E)
          : const Color(0xFFFAF7F4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) {
        final blockedCount = ref
            .watch(blockedUsersProvider)
            .maybeWhen(data: (list) => list.length, orElse: () => 0);

        final privacyAsync = ref.watch(privacySettingsProvider);
        bool publicRadar = privacyAsync.value?['public_radar'] ?? true;
        bool ghostMode = privacyAsync.value?['ghost_mode'] ?? false;
        bool showCity = privacyAsync.value?['show_city'] ?? true;

        return StatefulBuilder(
          builder: (context, setSheetState) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
            child: SingleChildScrollView(
              physics: const ClampingScrollPhysics(),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 44,
                      height: 4.5,
                      decoration: BoxDecoration(
                        color: mutedTextColor.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(
                            0xFF10B981,
                          ).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.lock_person_rounded,
                          color: Color(0xFF10B981),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Privacy & Safety Controls',
                              style: AppTypography.titleMedium.copyWith(
                                fontWeight: FontWeight.w800,
                                fontSize: 18,
                                color: primaryTextColor,
                              ),
                            ),
                            Text(
                              'Control visibility and review public venue guarantees',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, color: mutedTextColor),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),

                  // Vetted Venues Pledge Card
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          const Color(
                            0xFF10B981,
                          ).withValues(alpha: isDark ? 0.2 : 0.12),
                          const Color(
                            0xFF059669,
                          ).withValues(alpha: isDark ? 0.08 : 0.04),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: const Color(0xFF10B981).withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.verified_user_rounded,
                          color: Color(0xFF10B981),
                          size: 26,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Vetted Public Venues Only',
                                style: TextStyle(
                                  color: Color(0xFF10B981),
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'MELSAVA strictly restricts meetups to vetted public venues (licensed cafés, public trails, community studios). Private residences or secluded rendezvous are never permitted.',
                                style: TextStyle(
                                  color: primaryTextColor.withValues(
                                    alpha: 0.85,
                                  ),
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: borderColor, width: 0.9),
                    ),
                    child: Column(
                      children: [
                        _buildSwitchTile(
                          title: 'Public Activity Radar',
                          subtitle:
                              'Appear on radar for other attendees joining the same events',
                          value: publicRadar,
                          onChanged: (val) async {
                            setSheetState(() => publicRadar = val);
                            await ref
                                .read(authRepositoryProvider)
                                .updatePrivacySettings({
                                  'public_radar': val,
                                  'ghost_mode': ghostMode,
                                  'show_city': showCity,
                                });
                            ref.invalidate(privacySettingsProvider);
                          },
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                        ),
                        Divider(
                          height: 1,
                          color: borderColor,
                          indent: 16,
                          endIndent: 16,
                        ),
                        _buildSwitchTile(
                          title: 'Incognito Ghost Mode 🔒',
                          subtitle:
                              'MELSAVA+ / Pass: Browse hidden from discovery',
                          value: ghostMode,
                          onChanged: (val) async {
                            if (val) {
                              final ok =
                                  await LockedFeatureSheet.ensureUnlocked(
                                    context,
                                    ref,
                                    featureKey: FeatureGateKeys.ghostMode,
                                  );
                              if (!ok) return;
                            }
                            setSheetState(() => ghostMode = val);
                            await ref
                                .read(authRepositoryProvider)
                                .updatePrivacySettings({
                                  'public_radar': publicRadar,
                                  'ghost_mode': val,
                                  'show_city': showCity,
                                });
                            ref.invalidate(privacySettingsProvider);
                          },
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                        ),
                        Divider(
                          height: 1,
                          color: borderColor,
                          indent: 16,
                          endIndent: 16,
                        ),
                        _buildSwitchTile(
                          title: 'Display Active City',
                          subtitle:
                              'Let other attendees know your home city badge',
                          value: showCity,
                          onChanged: (val) async {
                            setSheetState(() => showCity = val);
                            await ref
                                .read(authRepositoryProvider)
                                .updatePrivacySettings({
                                  'public_radar': publicRadar,
                                  'ghost_mode': ghostMode,
                                  'show_city': val,
                                });
                            ref.invalidate(privacySettingsProvider);
                          },
                          primaryTextColor: primaryTextColor,
                          mutedTextColor: mutedTextColor,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Blocked Users tile
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push('/blocked-profiles');
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor, width: 0.9),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.block_flipped,
                            size: 20,
                            color: AppColors.error,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Blocked Profiles ($blockedCount)',
                              style: TextStyle(
                                color: primaryTextColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: mutedTextColor,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 10),

                  // Community Guidelines tile
                  InkWell(
                    onTap: () {
                      Navigator.of(context).pop();
                      context.push('/community-guidelines');
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor, width: 0.9),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.menu_book_rounded,
                            size: 20,
                            color: AppColors.brightViolet,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Community Guidelines',
                              style: TextStyle(
                                color: primaryTextColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                              ),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: mutedTextColor,
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // 4. HELP & SUPPORT SHEET
  // ──────────────────────────────────────────────────────────────────────────
  void _showHelpSupportSheet(BuildContext context, bool isDark) {
    HapticFeedback.lightImpact();
    final cardBg = isDark ? const Color(0xFF221A33) : Colors.white;
    final primaryTextColor = isDark
        ? AppColors.darkTextPrimary
        : const Color(0xFF1E1435);
    final mutedTextColor = isDark
        ? AppColors.darkMutedText
        : const Color(0xFF7E7394);
    final borderColor = isDark
        ? const Color(0xFF382E4D)
        : const Color(0xFFEDE9FE);

    final faqs = [
      {
        'q': 'How do MELSAVA public experiences work?',
        'a':
            'Pick an experience in your city (trek, coffee tasting, pottery, badminton). RSVP to confirm your spot. Meet at the vetted public venue with a micro-group of 4-15 people. After the event, you can privately select anyone you resonated with for post-event mutual chat!',
      },
      {
        'q': 'Is MELSAVA safe for solo attendees?',
        'a':
            'Absolutely! Over 75% of MELSAVA community members join events solo. We exclusively partner with verified public venues with active staff and registered hosts.',
      },
      {
        'q': 'What is the Post-Experience Mutual Match?',
        'a':
            'Say goodbye to awkward rejections! Within 24 hours after an experience ends, you anonymously pick the people you liked. If feelings are mutual, a private conversation is unlocked automatically.',
      },
      {
        'q': 'How do I cancel an RSVP?',
        'a':
            'You can cancel anytime up to 4 hours before the event start time directly from the "My RSVPs" tab on the Experiences screen. This opens the spot for fellow community members.',
      },
      {
        'q': 'How do I report inappropriate behavior?',
        'a':
            'We have zero tolerance for harassment. Tap the report button in any chat or profile, or email our 24/7 concierge at safety@melsava.app.',
      },
    ];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark
          ? const Color(0xFF1D142E)
          : const Color(0xFFFAF7F4),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SingleChildScrollView(
          physics: const ClampingScrollPhysics(),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4.5,
                  decoration: BoxDecoration(
                    color: mutedTextColor.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.brightViolet.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.help_outline_rounded,
                      color: AppColors.brightViolet,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Help & Community Support',
                          style: AppTypography.titleMedium.copyWith(
                            fontWeight: FontWeight.w800,
                            fontSize: 18,
                            color: primaryTextColor,
                          ),
                        ),
                        Text(
                          'Frequently asked questions & 24/7 concierge',
                          style: TextStyle(
                            color: mutedTextColor,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: mutedTextColor),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Quick Contact Action Row
              Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        Clipboard.setData(
                          const ClipboardData(text: 'support@melsava.app'),
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Copied support@melsava.app to clipboard!',
                            ),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 10,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 0.9),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.mail_outline_rounded,
                              color: AppColors.brightViolet,
                              size: 22,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Email Concierge',
                              style: TextStyle(
                                color: primaryTextColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              'support@melsava.app',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.lightImpact();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Connecting to MELSAVA Concierge live assistant...',
                            ),
                            duration: Duration(seconds: 2),
                          ),
                        );
                      },
                      borderRadius: BorderRadius.circular(16),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          vertical: 12,
                          horizontal: 10,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: borderColor, width: 0.9),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.forum_outlined,
                              color: Color(0xFF10B981),
                              size: 22,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Live Chat',
                              style: TextStyle(
                                color: primaryTextColor,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                            Text(
                              'Typical reply in 5m',
                              style: TextStyle(
                                color: mutedTextColor,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),
              Text(
                'FREQUENTLY ASKED QUESTIONS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                  color: AppColors.brightViolet,
                ),
              ),
              const SizedBox(height: 10),

              // FAQ Accordion (Single-open auto-collapse)
              FaqAccordion(
                faqs: faqs,
                cardBg: cardBg,
                borderColor: borderColor,
                primaryTextColor: primaryTextColor,
                mutedTextColor: mutedTextColor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showRateAppDialog(BuildContext context, bool isDark) {
    int selectedStars = 5;
    final sheetBg = isDark ? AppColors.darkSurface : Colors.white;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;

    showDialog<void>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final isPositive = selectedStars >= 4;
          return AlertDialog(
            backgroundColor: sheetBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            title: Text(
              'Rate MELSAVA',
              textAlign: TextAlign.center,
              style: AppTypography.titleLarge.copyWith(
                color: primaryText,
                fontWeight: FontWeight.w800,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'How has your experience been meeting people through shared moments?',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: mutedText,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final star = index + 1;
                    final filled = star <= selectedStars;
                    return IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        setDialogState(() => selectedStars = star);
                      },
                      icon: Icon(
                        filled ? Icons.star_rounded : Icons.star_border_rounded,
                        size: 32,
                        color: filled ? const Color(0xFFF59E0B) : mutedText,
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 8),
                Text(
                  isPositive
                      ? 'Thank you! A quick Play Store rating helps new members discover MELSAVA.'
                      : 'We would love to make MELSAVA better for you. Tell us what we can improve!',
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: primaryText.withValues(alpha: 0.85),
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Not Now'),
              ),
              if (!isPositive)
                TextButton(
                  onPressed: () {
                    Navigator.of(dialogCtx).pop();
                    _showHelpSupportSheet(context, isDark);
                  },
                  child: const Text('Send Feedback'),
                ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: isDark
                      ? AppColors.brightViolet
                      : AppColors.primaryPurple,
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 42),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () {
                  Navigator.of(dialogCtx).pop();
                  openPlayStoreListing(context);
                },
                child: const Text('Rate on Play Store'),
              ),
            ],
          );
        },
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────────────────
  // HELPERS
  // ──────────────────────────────────────────────────────────────────────────
  static Widget _buildCardGroup({
    required Color cardBg,
    required Color borderColor,
    required List<Widget> children,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 0.9),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(children: children),
    );
  }

  static Widget _buildSettingsRow({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    required Color primaryTextColor,
    required Color mutedTextColor,
    required bool isDark,
  }) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: (isDark ? AppColors.brightViolet : AppColors.primaryPurple)
              .withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          color: isDark ? AppColors.brightViolet : AppColors.primaryPurple,
          size: 20,
        ),
      ),
      title: Text(
        title,
        style: AppTypography.labelLarge.copyWith(
          fontWeight: FontWeight.w700,
          color: primaryTextColor,
          fontSize: 14.5,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(color: mutedTextColor, fontSize: 11.5),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: primaryTextColor.withValues(alpha: 0.4),
        size: 20,
      ),
      onTap: onTap,
    );
  }

  static Widget _buildDivider(Color borderColor) {
    return Divider(
      height: 1,
      thickness: 0.8,
      color: borderColor,
      indent: 64,
      endIndent: 16,
    );
  }
}

/// Interactive FAQ Accordion with single-open policy.
///
/// When any question section is expanded, any previously open section
/// automatically collapses, keeping the screen compact and uncluttered.
class FaqAccordion extends StatefulWidget {
  final List<Map<String, String>> faqs;
  final Color cardBg;
  final Color borderColor;
  final Color primaryTextColor;
  final Color mutedTextColor;
  final int? initialOpenIndex;

  const FaqAccordion({
    super.key,
    required this.faqs,
    required this.cardBg,
    required this.borderColor,
    required this.primaryTextColor,
    required this.mutedTextColor,
    this.initialOpenIndex,
  });

  @override
  State<FaqAccordion> createState() => _FaqAccordionState();
}

class _FaqAccordionState extends State<FaqAccordion> {
  int? _openIndex;

  @override
  void initState() {
    super.initState();
    _openIndex = widget.initialOpenIndex;
  }

  void _handleTap(int index) {
    HapticFeedback.lightImpact();
    setState(() {
      if (_openIndex == index) {
        _openIndex = null; // collapse if tapping currently open section
      } else {
        _openIndex =
            index; // open tapped section, auto-collapse previous open section
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: widget.cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: widget.borderColor, width: 0.9),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Column(
          children: List.generate(widget.faqs.length, (index) {
            final item = widget.faqs[index];
            final isOpen = _openIndex == index;
            final isLast = index == widget.faqs.length - 1;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  onTap: () => _handleTap(index),
                  splashColor: AppColors.brightViolet.withValues(alpha: 0.08),
                  highlightColor: AppColors.brightViolet.withValues(
                    alpha: 0.04,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            item['q']!,
                            style: TextStyle(
                              color: isOpen
                                  ? AppColors.brightViolet
                                  : widget.primaryTextColor,
                              fontWeight: isOpen
                                  ? FontWeight.w800
                                  : FontWeight.w700,
                              fontSize: 13,
                              height: 1.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        AnimatedRotation(
                          turns: isOpen ? 0.5 : 0.0,
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeInOutCubic,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: isOpen
                                ? AppColors.brightViolet
                                : widget.mutedTextColor,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                ClipRect(
                  child: AnimatedCrossFade(
                    firstChild: const SizedBox(
                      width: double.infinity,
                      height: 0,
                    ),
                    secondChild: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
                      child: Text(
                        item['a']!,
                        style: TextStyle(
                          color: widget.mutedTextColor,
                          fontSize: 12,
                          height: 1.45,
                        ),
                      ),
                    ),
                    crossFadeState: isOpen
                        ? CrossFadeState.showSecond
                        : CrossFadeState.showFirst,
                    duration: const Duration(milliseconds: 240),
                    firstCurve: Curves.easeInOutCubic,
                    secondCurve: Curves.easeInOutCubic,
                    sizeCurve: Curves.easeInOutCubic,
                  ),
                ),
                if (!isLast)
                  Divider(
                    height: 1,
                    thickness: 0.8,
                    color: widget.borderColor.withValues(alpha: 0.6),
                    indent: 16,
                    endIndent: 16,
                  ),
              ],
            );
          }),
        ),
      ),
    );
  }
}
