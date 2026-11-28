import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/services/supabase_service.dart';

/// Persists bookmarked experience IDs locally and syncs with Supabase `user_bookmarks`.
class BookmarksNotifier extends StateNotifier<Set<String>> {
  BookmarksNotifier() : super(<String>{}) {
    _load();
  }

  static const _storageKey = 'melsava_bookmarked_experiences_v1';

  bool get _hasLiveSupabase =>
      SupabaseService.isConfigured &&
      SupabaseService.client != null &&
      SupabaseService.client!.auth.currentUser != null;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final local = prefs.getStringList(_storageKey) ?? const [];
      state = local.toSet();

      if (_hasLiveSupabase) {
        final uid = SupabaseService.client!.auth.currentUser!.id;
        final rows = await SupabaseService.client!
            .from('user_bookmarks')
            .select('experience_id')
            .eq('user_id', uid);
        final remote = (rows as List)
            .map((r) => r['experience_id']?.toString())
            .whereType<String>()
            .toSet();
        if (remote.isNotEmpty) {
          state = {...state, ...remote};
          await prefs.setStringList(_storageKey, state.toList());
        }
      }
    } catch (e) {
      debugPrint('[BookmarksNotifier] Load fallback: $e');
    }
  }

  Future<bool> toggleBookmark(String experienceId) async {
    final trimmed = experienceId.trim();
    if (trimmed.isEmpty) return false;

    final next = Set<String>.from(state);
    final willBookmark = !next.contains(trimmed);
    if (willBookmark) {
      next.add(trimmed);
    } else {
      next.remove(trimmed);
    }
    state = next;

    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_storageKey, next.toList());
    } catch (_) {}

    if (_hasLiveSupabase) {
      try {
        final uid = SupabaseService.client!.auth.currentUser!.id;
        if (willBookmark) {
          await SupabaseService.client!.from('user_bookmarks').upsert({
            'user_id': uid,
            'experience_id': trimmed,
          });
        } else {
          await SupabaseService.client!
              .from('user_bookmarks')
              .delete()
              .eq('user_id', uid)
              .eq('experience_id', trimmed);
        }
      } catch (e) {
        debugPrint('[BookmarksNotifier] Supabase sync skipped: $e');
      }
    }

    return willBookmark;
  }

  bool isBookmarked(String experienceId) => state.contains(experienceId);
}

final bookmarksProvider = StateNotifierProvider<BookmarksNotifier, Set<String>>(
  (ref) => BookmarksNotifier(),
);
