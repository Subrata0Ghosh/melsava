import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/supabase_service.dart';

class FollowedHostsNotifier extends StateNotifier<Set<String>> {
  FollowedHostsNotifier() : super(<String>{}) {
    _load();
  }

  static const _storageKey = 'melsava_followed_hosts';
  static final _uuidRegex = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );

  bool get _hasLiveSupabase =>
      SupabaseService.isConfigured &&
      SupabaseService.client != null &&
      SupabaseService.client!.auth.currentUser != null;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = prefs.getStringList(_storageKey) ?? [];
      state = list.toSet();

      if (_hasLiveSupabase) {
        final uid = SupabaseService.client!.auth.currentUser!.id;
        final rows = await SupabaseService.client!
            .from('host_follows')
            .select('host_id')
            .eq('follower_id', uid);
        final remote = (rows as List)
            .map((r) => r['host_id']?.toString())
            .whereType<String>()
            .toSet();
        if (remote.isNotEmpty) {
          state = {...state, ...remote};
          await prefs.setStringList(_storageKey, state.toList());
        }
      }
    } catch (e) {
      debugPrint('[FollowedHostsNotifier] Load fallback: $e');
    }
  }

  Future<bool> toggleFollow(String hostIdentifier) async {
    final trimmed = hostIdentifier.trim();
    if (trimmed.isEmpty) return false;
    final newState = Set<String>.from(state);
    final isFollowing = newState.contains(trimmed);
    if (isFollowing) {
      newState.remove(trimmed);
    } else {
      newState.add(trimmed);
    }
    state = newState;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_storageKey, newState.toList());
    } catch (_) {}

    if (_hasLiveSupabase && _uuidRegex.hasMatch(trimmed)) {
      try {
        final uid = SupabaseService.client!.auth.currentUser!.id;
        if (uid != trimmed) {
          if (!isFollowing) {
            await SupabaseService.client!.from('host_follows').upsert({
              'follower_id': uid,
              'host_id': trimmed,
            });
          } else {
            await SupabaseService.client!
                .from('host_follows')
                .delete()
                .eq('follower_id', uid)
                .eq('host_id', trimmed);
          }
        }
      } catch (e) {
        debugPrint('[FollowedHostsNotifier] Supabase sync skipped: $e');
      }
    }
    return !isFollowing;
  }

  bool isFollowing(String? hostIdentifier) {
    if (hostIdentifier == null || hostIdentifier.trim().isEmpty) return false;
    return state.contains(hostIdentifier.trim());
  }
}

final followedHostsProvider =
    StateNotifierProvider<FollowedHostsNotifier, Set<String>>((ref) {
      return FollowedHostsNotifier();
    });
