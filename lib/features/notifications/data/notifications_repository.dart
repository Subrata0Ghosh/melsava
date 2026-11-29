import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/services/supabase_service.dart';
import '../../auth/presentation/auth_providers.dart';

class AppNotificationItem {
  final String id;
  final String title;
  final String body;
  final String type;
  final String? experienceId;
  final String? connectionId;
  final bool isRead;
  final DateTime createdAt;

  const AppNotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.experienceId,
    this.connectionId,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotificationItem.fromMap(Map<String, dynamic> map) {
    return AppNotificationItem(
      id: map['id']?.toString() ?? '',
      title: (map['title'] as String?)?.trim().isNotEmpty == true
          ? (map['title'] as String).trim()
          : 'MELSAVA Update',
      body: (map['body'] ?? map['message'] ?? '').toString().trim(),
      type: map['type']?.toString() ?? 'general',
      experienceId: map['experience_id']?.toString(),
      connectionId: map['connection_id']?.toString(),
      isRead: map['read_at'] != null || map['is_read'] == true,
      createdAt:
          DateTime.tryParse(map['created_at']?.toString() ?? '')?.toLocal() ??
          DateTime.now(),
    );
  }
}

class NotificationsRepository {
  bool get _hasLiveSupabase =>
      SupabaseService.isConfigured &&
      SupabaseService.client != null &&
      SupabaseService.client!.auth.currentUser != null;

  Future<List<AppNotificationItem>> fetchMyNotifications() async {
    if (!_hasLiveSupabase) return const [];
    try {
      final uid = SupabaseService.client!.auth.currentUser!.id;
      final rows = await SupabaseService.client!
          .from('app_notifications')
          .select(
            'id, title, body, message, type, experience_id, connection_id, read_at, created_at',
          )
          .eq('user_id', uid)
          .order('created_at', ascending: false)
          .limit(30);

      return (rows as List)
          .whereType<Map>()
          .map((m) => AppNotificationItem.fromMap(Map<String, dynamic>.from(m)))
          .toList();
    } catch (e) {
      debugPrint('[NotificationsRepository] fetch error: $e');
      return const [];
    }
  }

  Future<void> markAsRead(String notificationId) async {
    if (!_hasLiveSupabase || notificationId.isEmpty) return;
    try {
      final uid = SupabaseService.client!.auth.currentUser!.id;
      await SupabaseService.client!
          .from('app_notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('id', notificationId)
          .eq('user_id', uid)
          .isFilter('read_at', null);
    } catch (e) {
      debugPrint('[NotificationsRepository] markAsRead error: $e');
    }
  }

  Future<void> markAllAsRead() async {
    if (!_hasLiveSupabase) return;
    try {
      final uid = SupabaseService.client!.auth.currentUser!.id;
      await SupabaseService.client!
          .from('app_notifications')
          .update({'read_at': DateTime.now().toUtc().toIso8601String()})
          .eq('user_id', uid)
          .isFilter('read_at', null);
    } catch (e) {
      debugPrint('[NotificationsRepository] markAllAsRead error: $e');
    }
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>(
  (ref) => NotificationsRepository(),
);

final appNotificationsProvider = FutureProvider<List<AppNotificationItem>>((
  ref,
) async {
  final user = ref.watch(currentUserProvider);
  if (user == null) return const [];
  return ref.read(notificationsRepositoryProvider).fetchMyNotifications();
});

final unreadNotificationsCountProvider = Provider<int>((ref) {
  final items =
      ref.watch(appNotificationsProvider).valueOrNull ?? const [];
  return items.where((n) => !n.isRead).length;
});
