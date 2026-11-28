import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_typography.dart';
import '../../features/entitlements/data/entitlements_repository.dart';
import '../../features/entitlements/domain/entitlement_models.dart';
import 'primary_button.dart';

/// Reusable Pay & Use / MELSAVA+ Feature Lock Sheet for Closed Beta & Production.
///
/// - Checks whether the user already holds access via [entitlementsProvider].
/// - If unlocked, returns `true` immediately without displaying a sheet.
/// - If locked, shows the feature value, global launch pricing (Play/App Store
///   for digital perks), and in Closed Beta allows claiming a free Beta Pass.
class LockedFeatureSheet extends ConsumerStatefulWidget {
  final FeatureGateConfig gate;

  const LockedFeatureSheet({super.key, required this.gate});

  /// Checks access first; if locked, presents the unlock sheet.
  /// Returns `true` if the user has or claimed access, `false` otherwise.
  static Future<bool> ensureUnlocked(
    BuildContext context,
    WidgetRef ref, {
    required String featureKey,
  }) async {
    final asyncState = ref.read(entitlementsProvider);
    final UserEntitlements current =
        asyncState.value ?? await ref.read(entitlementsProvider.future);
    if (current.hasAccess(featureKey)) {
      return true;
    }

    if (!context.mounted) return false;
    final gate = current.gateFor(featureKey);
    final unlocked = await showModalBottomSheet<bool>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LockedFeatureSheet(gate: gate),
    );
    return unlocked == true;
  }

  @override
  ConsumerState<LockedFeatureSheet> createState() => _LockedFeatureSheetState();
}

class _LockedFeatureSheetState extends ConsumerState<LockedFeatureSheet> {
  bool _isClaiming = false;
  String? _error;

  Future<void> _handleClaimBetaPass() async {
    if (_isClaiming) return;
    HapticFeedback.mediumImpact();
    setState(() {
      _isClaiming = true;
      _error = null;
    });

    try {
      await ref
          .read(entitlementsProvider.notifier)
          .claimBetaPass(widget.gate.featureKey);
      if (!mounted) return;
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: const Color(0xFF10B981),
          content: Text(
            '${widget.gate.title} unlocked with your Early-Access Pass!',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isClaiming = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.darkSurface : AppColors.white;
    final cardBg = isDark ? AppColors.darkElevated : AppColors.warmIvory;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;
    final isLockedStrict = widget.gate.betaMode == 'locked';

    return Container(
      padding: EdgeInsets.fromLTRB(
        22,
        14,
        22,
        MediaQuery.of(context).padding.bottom + 24,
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
              width: 44,
              height: 4.5,
              decoration: BoxDecoration(
                color: mutedText.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 18),

          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: AppColors.sunsetCtaGradient,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Icon(
                  Icons.lock_open_rounded,
                  color: Colors.white,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        widget.gate.gateType == 'plus'
                            ? 'MELSAVA+ · EARLY ACCESS'
                            : 'FEATURE PASS · EARLY ACCESS',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFFF59E0B),
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.gate.title,
                      style: AppTypography.titleLarge.copyWith(
                        color: primaryText,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: mutedText),
                onPressed: () => Navigator.of(context).pop(false),
              ),
            ],
          ),

          const SizedBox(height: 14),
          Text(
            widget.gate.description,
            style: AppTypography.bodyMedium.copyWith(
              color: mutedText,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 16),

          // Pricing Preview Card (Zero cost in closed beta)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: borderColor, width: 0.9),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Standard Pass Price',
                      style: AppTypography.titleSmall.copyWith(
                        color: primaryText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '₹${widget.gate.passPriceInr} / \$${widget.gate.passPriceUsd.toStringAsFixed(2)}',
                      style: AppTypography.titleSmall.copyWith(
                        color: isDark
                            ? AppColors.brightViolet
                            : AppColors.primaryPurple,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (widget.gate.plusIncluded) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Included free now · Launches with MELSAVA+ (₹299/mo · \$4.99/mo) for unlimited circles, Worldwide Passport & Ghost Mode.',
                    style: AppTypography.bodySmall.copyWith(
                      color: mutedText,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ],
            ),
          ),

          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(
              _error!,
              style: const TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ],

          const SizedBox(height: 18),

          if (!isLockedStrict) ...[
            PrimaryButton(
              label: 'Claim Free Early-Access Pass',
              gradient: AppColors.sunsetCtaGradient,
              isLoading: _isClaiming,
              onPressed: _handleClaimBetaPass,
            ),
            const SizedBox(height: 8),
            Text(
              'Complimentary during Early Access. Official store billing applies at public launch.',
              textAlign: TextAlign.center,
              style: AppTypography.bodySmall.copyWith(
                color: mutedText,
                fontSize: 11,
              ),
            ),
          ] else ...[
            PrimaryButton(
              label: 'Available at Public Launch',
              backgroundColor: isDark
                  ? AppColors.darkElevated
                  : AppColors.deepPlum,
              onPressed: () => Navigator.of(context).pop(false),
            ),
          ],
        ],
      ),
    );
  }
}
