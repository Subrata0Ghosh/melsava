import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import '../constants/app_colors.dart';
import '../constants/app_typography.dart';
import '../utils/external_links.dart';
import 'supabase_service.dart';

class AppUpdateInfo {
  final bool hasUpdate;
  final bool isForceUpdate;
  final String currentVersion;
  final int currentBuild;
  final String latestVersion;
  final int latestBuild;
  final String releaseNotes;
  final String storeUrl;

  const AppUpdateInfo({
    required this.hasUpdate,
    required this.isForceUpdate,
    required this.currentVersion,
    required this.currentBuild,
    required this.latestVersion,
    required this.latestBuild,
    required this.releaseNotes,
    required this.storeUrl,
  });

  String get currentLabel => 'v$currentVersion ($currentBuild)';
  String get latestLabel => 'v$latestVersion ($latestBuild)';
}

/// Checks Supabase `app_config` (key: `android_release`) against the installed
/// app version/build and prompts the user to update from Google Play Store.
class AppUpdateService {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();
  static const String defaultPlayStoreUrl =
      'https://play.google.com/store/apps/details?id=com.technorchid.melsava';

  bool _hasCheckedOnLaunch = false;

  /// Returns `true` if [latestVersion]/[latestBuild] is newer than
  /// [currentVersion]/[currentBuild].
  @visibleForTesting
  static bool isNewerVersion({
    required String currentVersion,
    required int currentBuild,
    required String latestVersion,
    required int latestBuild,
  }) {
    final currentParts = _parseSemver(currentVersion);
    final latestParts = _parseSemver(latestVersion);
    for (int i = 0; i < 3; i++) {
      if (latestParts[i] > currentParts[i]) return true;
      if (latestParts[i] < currentParts[i]) return false;
    }
    return latestBuild > currentBuild;
  }

  static List<int> _parseSemver(String raw) {
    final clean = raw.split('+').first.split('-').first.trim();
    final parts = clean.split('.');
    return List<int>.generate(
      3,
      (i) => i < parts.length ? (int.tryParse(parts[i].trim()) ?? 0) : 0,
    );
  }

  Future<AppUpdateInfo> checkForUpdate() async {
    String currentVersion = '1.2.0';
    int currentBuild = 3;
    try {
      final info = await PackageInfo.fromPlatform();
      if (info.version.isNotEmpty) currentVersion = info.version;
      currentBuild = int.tryParse(info.buildNumber) ?? currentBuild;
    } catch (_) {}

    String latestVersion = currentVersion;
    int latestBuild = currentBuild;
    bool isForceUpdate = false;
    String releaseNotes =
        'A newer version of MELSAVA is ready on Google Play with improvements and bug fixes.';
    String storeUrl = defaultPlayStoreUrl;

    final client = SupabaseService.client;
    if (SupabaseService.isConfigured && client != null) {
      try {
        final row = await client
            .from('app_config')
            .select('value')
            .eq('key', 'android_release')
            .maybeSingle();

        final rawValue = row?['value'];
        if (rawValue is Map) {
          final cfg = Map<String, dynamic>.from(rawValue);
          latestVersion =
              (cfg['latest_version'] as String?)?.trim().isNotEmpty == true
              ? (cfg['latest_version'] as String).trim()
              : currentVersion;
          latestBuild =
              (cfg['latest_build'] as num?)?.toInt() ?? currentBuild;
          isForceUpdate = cfg['force_update'] == true;
          final notes = (cfg['release_notes'] as String?)?.trim();
          if (notes != null && notes.isNotEmpty) {
            releaseNotes = notes;
          }
          final customStoreUrl = (cfg['store_url'] as String?)?.trim();
          if (customStoreUrl != null && customStoreUrl.isNotEmpty) {
            storeUrl = customStoreUrl;
          }
        }
      } catch (e) {
        debugPrint('[AppUpdateService] remote check skipped: $e');
      }
    }

    final hasUpdate = isNewerVersion(
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      latestVersion: latestVersion,
      latestBuild: latestBuild,
    );

    return AppUpdateInfo(
      hasUpdate: hasUpdate,
      isForceUpdate: isForceUpdate,
      currentVersion: currentVersion,
      currentBuild: currentBuild,
      latestVersion: latestVersion,
      latestBuild: latestBuild,
      releaseNotes: releaseNotes,
      storeUrl: storeUrl,
    );
  }

  /// Checks once per app session (or always when [manual] is true) and shows
  /// a Play Store update prompt if a newer release is published.
  Future<void> promptUpdateIfAvailable(
    BuildContext context, {
    bool manual = false,
  }) async {
    if (!manual && _hasCheckedOnLaunch) return;
    _hasCheckedOnLaunch = true;

    final update = await checkForUpdate();
    if (!context.mounted) return;

    if (!update.hasUpdate) {
      if (manual) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'You are on the latest version (${update.currentLabel}).',
            ),
            action: SnackBarAction(
              label: 'Play Store',
              onPressed: () => openPlayStoreListing(
                context,
                customUrl: update.storeUrl,
              ),
            ),
          ),
        );
      }
      return;
    }

    await showUpdateDialog(context, update);
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    AppUpdateInfo update,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return showDialog<void>(
      context: context,
      barrierDismissible: !update.isForceUpdate,
      builder: (dialogCtx) => PopScope(
        canPop: !update.isForceUpdate,
        child: AlertDialog(
          backgroundColor: isDark ? AppColors.darkSurface : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: AppColors.purpleGradient,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.system_update_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Update Available',
                  style: AppTypography.titleMedium.copyWith(
                    color: isDark
                        ? AppColors.darkTextPrimary
                        : AppColors.deepPlum,
                    fontWeight: FontWeight.w800,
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
                'New version ${update.latestLabel} is available on Google Play (you have ${update.currentLabel}).',
                style: AppTypography.bodySmall.copyWith(
                  color: isDark
                      ? AppColors.darkMutedText
                      : AppColors.mutedText,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                update.releaseNotes,
                style: AppTypography.bodyMedium.copyWith(
                  color: isDark
                      ? AppColors.darkTextPrimary
                      : AppColors.deepPlum,
                  height: 1.4,
                ),
              ),
            ],
          ),
          actions: [
            if (!update.isForceUpdate)
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Later'),
              ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: isDark
                    ? AppColors.brightViolet
                    : AppColors.primaryPurple,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 44),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () {
                if (!update.isForceUpdate) {
                  Navigator.of(dialogCtx).pop();
                }
                openPlayStoreListing(context, customUrl: update.storeUrl);
              },
              icon: const Icon(Icons.shop_rounded, size: 17),
              label: const Text('Update Now'),
            ),
          ],
        ),
      ),
    );
  }
}
