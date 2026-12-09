import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../features/notifications/data/notifications_repository.dart';
import '../../features/profile/data/notification_settings_provider.dart';
import 'supabase_service.dart';

/// Handles on-device system notifications (Android notification channel +
/// permission prompt) driven by live Supabase `app_notifications` inserts and
/// the user's notification preferences.
class LocalNotificationService {
  LocalNotificationService._();

  static final LocalNotificationService instance = LocalNotificationService._();

  static const MethodChannel _channel = MethodChannel(
    'com.technorchid.melsava/notifications',
  );

  bool _initialized = false;
  RealtimeChannel? _realtimeChannel;
  RealtimeChannel? _messagesChannel;
  String? _subscribedUserId;

  Future<void> initialize() async {
    if (_initialized || kIsWeb) return;
    if (defaultTargetPlatform != TargetPlatform.android) {
      _initialized = true;
      return;
    }
    try {
      await _channel.invokeMethod<bool>('initialize');
      _initialized = true;
    } catch (e) {
      debugPrint('[LocalNotificationService] init skipped: $e');
    }
  }

  /// Requests OS notification permission on Android 13+ (POST_NOTIFICATIONS).
  Future<bool> requestPermissionIfNeeded() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return false;
    }
    await initialize();
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (e) {
      debugPrint('[LocalNotificationService] permission error: $e');
      return false;
    }
  }

  /// Subscribes to live `app_notifications` inserts for [userId] and displays
  /// an OS notification whenever enabled by [readPrefs].
  void syncRealtimeSubscription({
    required String? userId,
    required NotificationPreferencesState Function() readPrefs,
    required VoidCallback onNewNotification,
  }) {
    if (userId == null || userId.isEmpty) {
      _unsubscribe();
      return;
    }
    if (_subscribedUserId == userId && _realtimeChannel != null) {
      return;
    }

    _unsubscribe();

    final client = SupabaseService.client;
    if (!SupabaseService.isConfigured || client == null) return;

    _subscribedUserId = userId;
    _realtimeChannel = client
        .channel('local_notifications:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'app_notifications',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: userId,
          ),
          callback: (payload) {
            onNewNotification();
            final item = AppNotificationItem.fromMap(payload.newRecord);
            final prefs = readPrefs();
            if (shouldDisplayForType(item.type, prefs)) {
              unawaited(
                showNotification(
                  id: item.id.hashCode,
                  title: item.title,
                  body: item.body,
                  playSound: prefs.soundHaptics,
                ),
              );
            }
          },
        )
        .subscribe();

    // Also notify on incoming chat messages while the app socket is connected.
    _messagesChannel = client
        .channel('local_chat_messages:$userId')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'messages',
          callback: (payload) {
            final record = payload.newRecord;
            final senderId = record['sender_id']?.toString() ?? '';
            if (senderId.isEmpty || senderId == userId) return;
            final prefs = readPrefs();
            if (!prefs.matchMessages) return;
            final content = (record['content'] as String?)?.trim() ?? '';
            if (content.isEmpty) return;
            final msgId = record['id']?.toString() ?? content;
            unawaited(
              showNotification(
                id: msgId.hashCode,
                title: 'New Message 💬',
                body: content,
                playSound: prefs.soundHaptics,
              ),
            );
          },
        )
        .subscribe();
  }

  @visibleForTesting
  static bool shouldDisplayForType(
    String type,
    NotificationPreferencesState prefs,
  ) {
    final normalized = type.toLowerCase();
    if (normalized.contains('match') || normalized.contains('message')) {
      return prefs.matchMessages;
    }
    if (normalized.contains('radar') || normalized.contains('nearby')) {
      return prefs.radarAlerts;
    }
    if (normalized.contains('reminder')) {
      return prefs.reminders;
    }
    if (normalized.contains('rsvp') || normalized.contains('experience')) {
      return prefs.rsvpAlerts;
    }
    return true;
  }

  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    bool playSound = true,
  }) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    await initialize();
    if (!_initialized) return;

    try {
      await _channel.invokeMethod<bool>('showNotification', {
        'id': id,
        'title': title,
        'body': body,
        'playSound': playSound,
      });
    } catch (e) {
      debugPrint('[LocalNotificationService] show skipped: $e');
    }
  }

  void _unsubscribe() {
    _subscribedUserId = null;
    final channel = _realtimeChannel;
    _realtimeChannel = null;
    if (channel != null) {
      unawaited(SupabaseService.client?.removeChannel(channel));
    }
    final msgChannel = _messagesChannel;
    _messagesChannel = null;
    if (msgChannel != null) {
      unawaited(SupabaseService.client?.removeChannel(msgChannel));
    }
  }
}
