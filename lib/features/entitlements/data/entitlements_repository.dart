import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/presentation/auth_providers.dart';
import '../domain/entitlement_models.dart';

/// Repository managing MELSAVA Pay & Use Passes and MELSAVA+ entitlements.
///
/// Queries Supabase `get_my_entitlements` & `claim_beta_pass` RPCs when deployed,
/// and seamlessly falls back to local SharedPreferences during closed-beta
/// environments before migration 022 is applied.
class EntitlementsRepository {
  static const _localCreditsKey = 'melsava_beta_pass_credits_v1';

  bool get _hasLiveSupabase =>
      SupabaseService.isConfigured &&
      SupabaseService.client != null &&
      SupabaseService.client!.auth.currentUser != null;

  Future<Map<String, int>> _loadLocalCredits() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_localCreditsKey);
      if (raw == null || raw.isEmpty) return const {};
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, (v as num?)?.toInt() ?? 0));
    } catch (_) {
      return const {};
    }
  }

  Future<void> _saveLocalCredits(Map<String, int> credits) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localCreditsKey, jsonEncode(credits));
    } catch (_) {}
  }

  Future<UserEntitlements> fetchMyEntitlements() async {
    final localCredits = await _loadLocalCredits();
    if (!_hasLiveSupabase) {
      return UserEntitlements(passCredits: localCredits);
    }

    try {
      final res = await SupabaseService.client!.rpc('get_my_entitlements');
      if (res is Map) {
        final serverEnt = UserEntitlements.fromJson(
          Map<String, dynamic>.from(res),
        );
        final merged = Map<String, int>.from(localCredits)
          ..addAll(serverEnt.passCredits);
        await _saveLocalCredits(merged);
        return serverEnt.copyWith(passCredits: merged);
      }
    } catch (e) {
      debugPrint(
        '[EntitlementsRepository] Using local beta entitlements fallback: $e',
      );
    }
    return UserEntitlements(passCredits: localCredits);
  }

  Future<UserEntitlements> claimBetaPass(String featureKey) async {
    if (_hasLiveSupabase) {
      try {
        final res = await SupabaseService.client!.rpc(
          'claim_beta_pass',
          params: {'p_feature_key': featureKey},
        );
        if (res is Map) {
          final serverEnt = UserEntitlements.fromJson(
            Map<String, dynamic>.from(res),
          );
          await _saveLocalCredits(serverEnt.passCredits);
          return serverEnt;
        }
      } catch (e) {
        debugPrint(
          '[EntitlementsRepository] RPC claim_beta_pass unavailable, claiming locally for closed beta: $e',
        );
      }
    }

    final current = Map<String, int>.from(await _loadLocalCredits());
    final gate = FeatureGateConfig.defaults[featureKey];
    final grantCount = (gate?.gateType == 'plus') ? 3 : 2;
    current[featureKey] = (current[featureKey] ?? 0) < grantCount
        ? grantCount
        : current[featureKey]!;
    await _saveLocalCredits(current);
    return UserEntitlements(passCredits: current);
  }
}

final entitlementsRepositoryProvider = Provider<EntitlementsRepository>((ref) {
  return EntitlementsRepository();
});

class EntitlementsNotifier extends AsyncNotifier<UserEntitlements> {
  @override
  Future<UserEntitlements> build() async {
    // Re-fetch when user changes
    ref.watch(currentUserProvider);
    return ref.read(entitlementsRepositoryProvider).fetchMyEntitlements();
  }

  Future<UserEntitlements> claimBetaPass(String featureKey) async {
    final updated = await ref
        .read(entitlementsRepositoryProvider)
        .claimBetaPass(featureKey);
    state = AsyncValue.data(updated);
    return updated;
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(entitlementsRepositoryProvider).fetchMyEntitlements(),
    );
  }
}

final entitlementsProvider =
    AsyncNotifierProvider<EntitlementsNotifier, UserEntitlements>(
      EntitlementsNotifier.new,
    );

class ReferralStats {
  final String referralCode;
  final int invitedCount;
  final bool alreadyRedeemed;

  const ReferralStats({
    this.referralCode = '',
    this.invitedCount = 0,
    this.alreadyRedeemed = false,
  });
}

final referralStatsProvider = FutureProvider<ReferralStats>((ref) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const ReferralStats();
  final cleanUid = user.id.replaceAll('-', '');
  final fallbackCode = cleanUid
      .substring(0, cleanUid.length.clamp(0, 6))
      .toUpperCase();

  if (!SupabaseService.isConfigured ||
      SupabaseService.client == null ||
      SupabaseService.client!.auth.currentUser == null) {
    return ReferralStats(referralCode: fallbackCode);
  }

  try {
    final res = await SupabaseService.client!.rpc('get_my_referral_stats');
    if (res is Map) {
      final map = Map<String, dynamic>.from(res);
      return ReferralStats(
        referralCode: (map['referral_code'] as String?)?.trim().isNotEmpty == true
            ? (map['referral_code'] as String).trim()
            : fallbackCode,
        invitedCount: (map['invited_count'] as num?)?.toInt() ?? 0,
        alreadyRedeemed: map['already_redeemed'] == true,
      );
    }
  } catch (e) {
    debugPrint('[EntitlementsRepository] get_my_referral_stats error: $e');
  }
  return ReferralStats(referralCode: fallbackCode);
});
