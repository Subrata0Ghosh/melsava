import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationPreferencesState {
  final bool rsvpAlerts;
  final bool matchMessages;
  final bool radarAlerts;
  final bool reminders;
  final bool soundHaptics;
  final bool weeklyDigest;

  const NotificationPreferencesState({
    this.rsvpAlerts = true,
    this.matchMessages = true,
    this.radarAlerts = true,
    this.reminders = true,
    this.soundHaptics = true,
    this.weeklyDigest = false,
  });

  NotificationPreferencesState copyWith({
    bool? rsvpAlerts,
    bool? matchMessages,
    bool? radarAlerts,
    bool? reminders,
    bool? soundHaptics,
    bool? weeklyDigest,
  }) {
    return NotificationPreferencesState(
      rsvpAlerts: rsvpAlerts ?? this.rsvpAlerts,
      matchMessages: matchMessages ?? this.matchMessages,
      radarAlerts: radarAlerts ?? this.radarAlerts,
      reminders: reminders ?? this.reminders,
      soundHaptics: soundHaptics ?? this.soundHaptics,
      weeklyDigest: weeklyDigest ?? this.weeklyDigest,
    );
  }

  Map<String, dynamic> toJson() => {
    'rsvp_alerts': rsvpAlerts,
    'match_messages': matchMessages,
    'radar_alerts': radarAlerts,
    'reminders': reminders,
    'sound_haptics': soundHaptics,
    'weekly_digest': weeklyDigest,
  };

  factory NotificationPreferencesState.fromJson(Map<String, dynamic> json) {
    return NotificationPreferencesState(
      rsvpAlerts: json['rsvp_alerts'] as bool? ?? true,
      matchMessages: json['match_messages'] as bool? ?? true,
      radarAlerts: json['radar_alerts'] as bool? ?? true,
      reminders: json['reminders'] as bool? ?? true,
      soundHaptics: json['sound_haptics'] as bool? ?? true,
      weeklyDigest: json['weekly_digest'] as bool? ?? false,
    );
  }
}

class NotificationPreferencesNotifier
    extends StateNotifier<NotificationPreferencesState> {
  NotificationPreferencesNotifier()
    : super(const NotificationPreferencesState()) {
    _load();
  }

  static const _storageKey = 'melsava_notification_prefs_v1';

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        state = NotificationPreferencesState.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
      }
    } catch (_) {}
  }

  Future<void> update(NotificationPreferencesState next) async {
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storageKey, jsonEncode(next.toJson()));
    } catch (_) {}
  }
}

final notificationPreferencesProvider =
    StateNotifierProvider<
      NotificationPreferencesNotifier,
      NotificationPreferencesState
    >((ref) => NotificationPreferencesNotifier());
