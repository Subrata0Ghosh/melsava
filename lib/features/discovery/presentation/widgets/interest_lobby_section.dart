import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../core/services/worldwide_location_service.dart';
import '../../../auth/presentation/auth_providers.dart';

class _LobbyVibePreset {
  final String key;
  final String title;
  final String emoji;
  final String timing;
  final int threshold;
  final Color accent;

  const _LobbyVibePreset({
    required this.key,
    required this.title,
    required this.emoji,
    required this.timing,
    required this.threshold,
    required this.accent,
  });
}

const _lobbyPresets = <_LobbyVibePreset>[
  _LobbyVibePreset(
    key: 'coffee_catchup',
    title: 'Coffee & Chill',
    emoji: '☕',
    timing: 'Today Evening',
    threshold: 4,
    accent: Color(0xFF8B5CF6),
  ),
  _LobbyVibePreset(
    key: 'sunset_walk',
    title: 'Sunset Walk & Chai',
    emoji: '🌅',
    timing: 'Tomorrow 5 PM',
    threshold: 5,
    accent: Color(0xFFF59E0B),
  ),
  _LobbyVibePreset(
    key: 'board_games',
    title: 'Board Games Table',
    emoji: '🎲',
    timing: 'This Weekend',
    threshold: 4,
    accent: Color(0xFF10B981),
  ),
  _LobbyVibePreset(
    key: 'food_crawl',
    title: 'Local Food Crawl',
    emoji: '🍜',
    timing: 'Saturday Night',
    threshold: 6,
    accent: Color(0xFFEC4899),
  ),
];

/// Compact "I'm Free / Vibe Lobby" quorum bar to help cold-start cities spin up
/// instant meetups when 4+ locals signal interest in the same vibe.
class InterestLobbySection extends ConsumerStatefulWidget {
  final WorldLocation location;

  const InterestLobbySection({super.key, required this.location});

  @override
  ConsumerState<InterestLobbySection> createState() =>
      _InterestLobbySectionState();
}

class _InterestLobbySectionState extends ConsumerState<InterestLobbySection> {
  static const _prefsKey = 'melsava_lobby_votes_v1';

  Set<String> _votedKeys = {};
  Map<String, int> _remoteCounts = {};
  String? _loadingKey;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void didUpdateWidget(covariant InterestLobbySection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.location.city != widget.location.city) {
      _loadRemoteCounts();
    }
  }

  Future<void> _loadState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = (jsonDecode(raw) as List).cast<String>();
        if (mounted) setState(() => _votedKeys = decoded.toSet());
      }
    } catch (_) {}
    await _loadRemoteCounts();
  }

  Future<void> _loadRemoteCounts() async {
    final client = SupabaseService.client;
    if (!SupabaseService.isConfigured || client == null) return;

    try {
      final rows = await client
          .from('interest_lobbies')
          .select('id, vibe_key, interest_lobby_members(count)')
          .ilike('city', widget.location.city);

      final counts = <String, int>{};
      for (final row in (rows as List)) {
        final map = Map<String, dynamic>.from(row as Map);
        final key = map['vibe_key']?.toString() ?? '';
        final memberList = map['interest_lobby_members'];
        var count = 0;
        if (memberList is List && memberList.isNotEmpty) {
          final first = memberList.first;
          if (first is Map && first['count'] != null) {
            count = (first['count'] as num).toInt();
          }
        }
        if (key.isNotEmpty) counts[key] = count;
      }
      if (mounted) setState(() => _remoteCounts = counts);
    } catch (_) {
      // Migration 022 may not be applied yet; continue cleanly with local state.
    }
  }

  Future<void> _toggleVote(_LobbyVibePreset preset) async {
    if (_loadingKey != null) return;
    HapticFeedback.lightImpact();

    final wasVoted = _votedKeys.contains(preset.key);
    final nextVoted = Set<String>.from(_votedKeys);
    final nextCounts = Map<String, int>.from(_remoteCounts);

    if (wasVoted) {
      nextVoted.remove(preset.key);
      nextCounts[preset.key] = ((nextCounts[preset.key] ?? 1) - 1).clamp(
        0,
        999,
      );
    } else {
      nextVoted.add(preset.key);
      nextCounts[preset.key] = (nextCounts[preset.key] ?? 0) + 1;
    }

    setState(() {
      _loadingKey = preset.key;
      _votedKeys = nextVoted;
      _remoteCounts = nextCounts;
    });

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, jsonEncode(nextVoted.toList()));
    } catch (_) {}

    final client = SupabaseService.client;
    final userId =
        ref.read(currentUserProvider)?.id ??
        (SupabaseService.isConfigured ? client?.auth.currentUser?.id : null);

    if (SupabaseService.isConfigured &&
        client != null &&
        userId != null &&
        userId.isNotEmpty) {
      try {
        final existing = await client
            .from('interest_lobbies')
            .select('id')
            .ilike('city', widget.location.city)
            .eq('vibe_key', preset.key)
            .maybeSingle();

        String? lobbyId = existing?['id']?.toString();
        if (lobbyId == null && !wasVoted) {
          final inserted = await client
              .from('interest_lobbies')
              .insert({
                'city': widget.location.city,
                'vibe_key': preset.key,
                'category_name': preset.title,
                'time_window': preset.timing,
                'title': preset.title,
                'quorum_count': preset.threshold,
                'creator_id': userId,
              })
              .select('id')
              .single();
          lobbyId = inserted['id']?.toString();
        }

        if (lobbyId != null) {
          if (wasVoted) {
            await client
                .from('interest_lobby_members')
                .delete()
                .eq('lobby_id', lobbyId)
                .eq('user_id', userId);
          } else {
            await client.from('interest_lobby_members').upsert({
              'lobby_id': lobbyId,
              'user_id': userId,
            });
          }
        }
      } on PostgrestException catch (_) {
        // Fallback already applied cleanly in SharedPreferences.
      } catch (_) {}
    }

    if (mounted) {
      setState(() => _loadingKey = null);
      if (!wasVoted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            backgroundColor: preset.accent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            content: Text(
              'You signaled interest in ${preset.emoji} ${preset.title} in ${widget.location.city}!',
            ),
            action: SnackBarAction(
              label: 'Host It',
              textColor: Colors.white,
              onPressed: () => context.push(
                '/create-circle',
                extra: {
                  'title': '${preset.title} in ${widget.location.city}',
                  'city': widget.location.city,
                  'category': preset.title,
                },
              ),
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'I\'m Free in ${widget.location.city}',
                      style: AppTypography.titleSmall.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.deepPlum,
                      ),
                    ),
                    Text(
                      'Tap a vibe — when 4+ locals join, spin up a circle!',
                      style: AppTypography.bodySmall.copyWith(
                        fontSize: 12,
                        color: isDark
                            ? AppColors.darkMutedText
                            : AppColors.mutedText,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: () => context.push(
                  '/create-circle',
                  extra: {'city': widget.location.city},
                ),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 16),
                label: const Text('Host'),
                style: TextButton.styleFrom(
                  foregroundColor: isDark
                      ? AppColors.brightViolet
                      : AppColors.primaryPurple,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
              ),
            ],
          ),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: _lobbyPresets.length,
            separatorBuilder: (_, _) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              final preset = _lobbyPresets[index];
              final isJoined = _votedKeys.contains(preset.key);
              final count = _remoteCounts[preset.key] ?? (isJoined ? 1 : 0);

              return GestureDetector(
                onTap: () => _toggleVote(preset),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  width: 164,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isJoined
                        ? preset.accent.withValues(alpha: isDark ? 0.22 : 0.12)
                        : (isDark ? AppColors.darkSurface : Colors.white),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isJoined
                          ? preset.accent
                          : (isDark ? AppColors.darkBorder : AppColors.divider),
                      width: isJoined ? 1.5 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Text(
                            preset.emoji,
                            style: const TextStyle(fontSize: 20),
                          ),
                          const Spacer(),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isJoined
                                  ? preset.accent
                                  : preset.accent.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              isJoined
                                  ? '✓ In ($count)'
                                  : '$count/${preset.threshold} free',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: isJoined ? Colors.white : preset.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        preset.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.labelLarge.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? AppColors.darkTextPrimary
                              : AppColors.deepPlum,
                        ),
                      ),
                      Text(
                        preset.timing,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodySmall.copyWith(
                          fontSize: 11,
                          color: isDark
                              ? AppColors.darkMutedText
                              : AppColors.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
