import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/presentation/auth_providers.dart';

class SparkProfile {
  final String userId;
  final String displayName;
  final String avatarUrl;
  final String bio;
  final String city;
  final String? gender;
  final bool isVerified;
  final String primaryIntent;
  final List<String> interests;

  const SparkProfile({
    required this.userId,
    required this.displayName,
    required this.avatarUrl,
    required this.bio,
    required this.city,
    this.gender,
    this.isVerified = false,
    this.primaryIntent = 'Open to discovering',
    this.interests = const [],
  });

  factory SparkProfile.fromMap(Map<String, dynamic> map) {
    final rawInterests = map['interests'];
    final parsedInterests = rawInterests is List
        ? rawInterests.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : const <String>[];

    return SparkProfile(
      userId: map['user_id']?.toString() ?? '',
      displayName: (map['display_name'] as String?)?.trim().isNotEmpty == true
          ? (map['display_name'] as String).trim()
          : 'MELSAVA Member',
      avatarUrl: (map['avatar_url'] as String?)?.trim() ?? '',
      bio: (map['bio'] as String?)?.trim() ?? '',
      city: (map['city'] as String?)?.trim() ?? '',
      gender: map['gender'] as String?,
      isVerified: map['is_verified'] == true,
      primaryIntent:
          (map['primary_intent'] as String?)?.trim().isNotEmpty == true
          ? (map['primary_intent'] as String).trim()
          : 'Open to discovering',
      interests: parsedInterests,
    );
  }
}

class IncomingSpark {
  final String senderId;
  final String displayName;
  final String avatarUrl;
  final String bio;
  final String city;
  final String? gender;
  final bool isVerified;
  final DateTime createdAt;

  const IncomingSpark({
    required this.senderId,
    required this.displayName,
    required this.avatarUrl,
    required this.bio,
    required this.city,
    this.gender,
    this.isVerified = false,
    required this.createdAt,
  });

  factory IncomingSpark.fromMap(Map<String, dynamic> map) {
    return IncomingSpark(
      senderId: map['sender_id']?.toString() ?? '',
      displayName: (map['display_name'] as String?)?.trim() ?? 'Secret Admirer',
      avatarUrl: (map['avatar_url'] as String?)?.trim() ?? '',
      bio: (map['bio'] as String?)?.trim() ?? '',
      city: (map['city'] as String?)?.trim() ?? '',
      gender: map['gender'] as String?,
      isVerified: map['is_verified'] == true,
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}

class SparksDeckState {
  final List<SparkProfile> profiles;
  final int sparksRemaining;
  final bool unlimitedSparks;
  final bool incomingUnlocked;
  final int incomingCount;
  final List<IncomingSpark> incomingItems;

  const SparksDeckState({
    this.profiles = const [],
    this.sparksRemaining = 5,
    this.unlimitedSparks = false,
    this.incomingUnlocked = false,
    this.incomingCount = 0,
    this.incomingItems = const [],
  });

  SparksDeckState copyWith({
    List<SparkProfile>? profiles,
    int? sparksRemaining,
    bool? unlimitedSparks,
    bool? incomingUnlocked,
    int? incomingCount,
    List<IncomingSpark>? incomingItems,
  }) {
    return SparksDeckState(
      profiles: profiles ?? this.profiles,
      sparksRemaining: sparksRemaining ?? this.sparksRemaining,
      unlimitedSparks: unlimitedSparks ?? this.unlimitedSparks,
      incomingUnlocked: incomingUnlocked ?? this.incomingUnlocked,
      incomingCount: incomingCount ?? this.incomingCount,
      incomingItems: incomingItems ?? this.incomingItems,
    );
  }
}

class SparkActionResult {
  final bool mutual;
  final String? connectionId;
  final String? conversationId;
  final String partnerId;
  final String partnerName;
  final String partnerAvatar;
  final int sparksRemaining;

  const SparkActionResult({
    this.mutual = false,
    this.connectionId,
    this.conversationId,
    required this.partnerId,
    this.partnerName = '',
    this.partnerAvatar = '',
    this.sparksRemaining = 5,
  });

  factory SparkActionResult.fromJson(Map<String, dynamic> json) {
    return SparkActionResult(
      mutual: json['mutual'] == true,
      connectionId: json['connection_id']?.toString(),
      conversationId: json['conversation_id']?.toString(),
      partnerId: json['partner_id']?.toString() ?? '',
      partnerName: (json['partner_name'] as String?)?.trim() ?? '',
      partnerAvatar: (json['partner_avatar'] as String?)?.trim() ?? '',
      sparksRemaining: (json['sparks_remaining'] as num?)?.toInt() ?? 5,
    );
  }
}

class SparksRepository {
  bool get _hasLiveSupabase =>
      SupabaseService.isConfigured &&
      SupabaseService.client != null &&
      SupabaseService.client!.auth.currentUser != null;

  Future<SparksDeckState> fetchDeckState() async {
    if (!_hasLiveSupabase) return const SparksDeckState();
    final client = SupabaseService.client!;

    List<SparkProfile> profiles = const [];
    int remaining = 5;
    bool unlimited = false;
    bool incomingUnlocked = false;
    int incomingCount = 0;
    List<IncomingSpark> incomingItems = const [];

    try {
      final res = await client.rpc(
        'get_daily_sparks_deck',
        params: {'p_limit': 15},
      );
      if (res is List) {
        final list = <SparkProfile>[];
        for (final row in res.whereType<Map>()) {
          final map = Map<String, dynamic>.from(row);
          remaining = (map['sparks_remaining'] as num?)?.toInt() ?? remaining;
          unlimited = map['unlimited_sparks'] == true;
          final prof = SparkProfile.fromMap(map);
          if (prof.userId.isNotEmpty) list.add(prof);
        }
        profiles = list;
      }
    } catch (e) {
      debugPrint('[SparksRepository] get_daily_sparks_deck error: $e');
    }

    try {
      final inc = await client.rpc('get_incoming_sparks');
      if (inc is Map) {
        final map = Map<String, dynamic>.from(inc);
        incomingUnlocked = map['unlocked'] == true;
        incomingCount = (map['count'] as num?)?.toInt() ?? 0;
        final rawItems = map['items'];
        if (rawItems is List) {
          incomingItems = rawItems
              .whereType<Map>()
              .map((m) => IncomingSpark.fromMap(Map<String, dynamic>.from(m)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[SparksRepository] get_incoming_sparks error: $e');
    }

    return SparksDeckState(
      profiles: profiles,
      sparksRemaining: remaining,
      unlimitedSparks: unlimited,
      incomingUnlocked: incomingUnlocked,
      incomingCount: incomingCount,
      incomingItems: incomingItems,
    );
  }

  Future<SparkActionResult> sendAction({
    required String receiverId,
    required String action,
    String? inviteExperienceId,
  }) async {
    if (!_hasLiveSupabase) {
      return SparkActionResult(partnerId: receiverId);
    }
    final res = await SupabaseService.client!.rpc(
      'send_profile_spark',
      params: {
        'p_receiver_id': receiverId,
        'p_action': action,
        'p_experience_id': inviteExperienceId,
      },
    );
    if (res is Map) {
      return SparkActionResult.fromJson(Map<String, dynamic>.from(res));
    }
    return SparkActionResult(partnerId: receiverId);
  }
}

final sparksRepositoryProvider = Provider<SparksRepository>(
  (ref) => SparksRepository(),
);

class SparksDeckNotifier extends AsyncNotifier<SparksDeckState> {
  @override
  Future<SparksDeckState> build() async {
    ref.watch(currentUserProvider);
    return ref.read(sparksRepositoryProvider).fetchDeckState();
  }

  Future<void> refresh() async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(
      () => ref.read(sparksRepositoryProvider).fetchDeckState(),
    );
  }

  Future<SparkActionResult> actOnProfile({
    required String receiverId,
    required String action,
    String? inviteExperienceId,
  }) async {
    final result = await ref
        .read(sparksRepositoryProvider)
        .sendAction(
          receiverId: receiverId,
          action: action,
          inviteExperienceId: inviteExperienceId,
        );

    final prev = state.valueOrNull ?? const SparksDeckState();
    final remainingProfiles = prev.profiles
        .where((p) => p.userId != receiverId)
        .toList();
    final remainingIncoming = prev.incomingItems
        .where((i) => i.senderId != receiverId)
        .toList();

    state = AsyncValue.data(
      prev.copyWith(
        profiles: remainingProfiles,
        sparksRemaining: result.sparksRemaining,
        incomingItems: remainingIncoming,
        incomingCount: remainingIncoming.length,
      ),
    );
    return result;
  }
}

final sparksDeckProvider =
    AsyncNotifierProvider<SparksDeckNotifier, SparksDeckState>(
      SparksDeckNotifier.new,
    );
