import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../shared/models/experience_model.dart';
import '../../../auth/presentation/auth_providers.dart';

class _CircleChatMsg {
  final String id;
  final String senderId;
  final String senderName;
  final String message;
  final DateTime createdAt;

  const _CircleChatMsg({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.message,
    required this.createdAt,
  });
}

/// Time-boxed Circle Group Chat + 4-Digit Venue Check-In PIN modal.
/// Connects cleanly to migration 022 RPCs and degrades gracefully locally if
/// migration 022 has not yet been applied in Supabase.
class CircleChatAndCheckInSheet extends ConsumerStatefulWidget {
  final ExperienceModel experience;
  final int initialTab;

  const CircleChatAndCheckInSheet({
    super.key,
    required this.experience,
    this.initialTab = 0,
  });

  static Future<void> show(
    BuildContext context, {
    required ExperienceModel experience,
    int initialTab = 0,
  }) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => CircleChatAndCheckInSheet(
        experience: experience,
        initialTab: initialTab,
      ),
    );
  }

  @override
  ConsumerState<CircleChatAndCheckInSheet> createState() =>
      _CircleChatAndCheckInSheetState();
}

class _CircleChatAndCheckInSheetState
    extends ConsumerState<CircleChatAndCheckInSheet> {
  final _msgController = TextEditingController();
  final _pinController = TextEditingController();

  late int _tabIndex;
  bool _isLoadingMsgs = true;
  bool _isSendingMsg = false;
  bool _isCheckingPin = false;
  bool _isCheckedIn = false;
  String? _hostPin;
  String? _pinStatusMsg;
  bool _pinStatusError = false;

  List<_CircleChatMsg> _messages = [];

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.initialTab;
    _loadMessages();
    _loadPinState();
  }

  @override
  void dispose() {
    _msgController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String get _prefsMsgsKey => 'melsava_circle_chat_${widget.experience.id}';
  String get _prefsCheckinKey =>
      'melsava_circle_checked_in_${widget.experience.id}';

  Future<void> _loadMessages() async {
    setState(() => _isLoadingMsgs = true);
    List<_CircleChatMsg> loaded = [];

    final liveClient = SupabaseService.client;
    if (SupabaseService.isConfigured && liveClient != null) {
      try {
        final res = await liveClient.rpc(
          'get_circle_messages',
          params: {'p_experience_id': widget.experience.id},
        );
        if (res is List) {
          loaded = res.map((raw) {
            final map = Map<String, dynamic>.from(raw as Map);
            return _CircleChatMsg(
              id: (map['message_id'] ?? map['id'] ?? '').toString(),
              senderId: map['sender_id']?.toString() ?? '',
              senderName:
                  (map['sender_name'] as String?)?.trim().isNotEmpty == true
                  ? map['sender_name'].toString()
                  : 'Circle Member',
              message: (map['content'] ?? map['message'] ?? '').toString(),
              createdAt:
                  DateTime.tryParse(map['created_at']?.toString() ?? '') ??
                  DateTime.now(),
            );
          }).toList();
        }
      } catch (_) {
        // Fallback to local persisted beta messages below.
      }
    }

    if (loaded.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getString(_prefsMsgsKey);
        if (raw != null && raw.isNotEmpty) {
          final list = jsonDecode(raw) as List;
          loaded = list.map((item) {
            final map = Map<String, dynamic>.from(item as Map);
            return _CircleChatMsg(
              id: map['id']?.toString() ?? '',
              senderId: map['sender_id']?.toString() ?? '',
              senderName: map['sender_name']?.toString() ?? 'Member',
              message: map['message']?.toString() ?? '',
              createdAt:
                  DateTime.tryParse(map['created_at']?.toString() ?? '') ??
                  DateTime.now(),
            );
          }).toList();
        }
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _messages = loaded;
        _isLoadingMsgs = false;
      });
    }
  }

  Future<void> _sendMessage() async {
    final text = _msgController.text.trim();
    if (text.isEmpty || _isSendingMsg) return;

    final user = ref.read(currentUserProvider);
    final liveClient = SupabaseService.client;
    final senderId =
        user?.id ??
        (SupabaseService.isConfigured ? liveClient?.auth.currentUser?.id : null) ??
        'local-user';
    final senderName = (user?.displayName?.trim().isNotEmpty == true)
        ? user!.displayName!.trim()
        : 'You';

    setState(() => _isSendingMsg = true);
    _msgController.clear();

    var sentRemote = false;
    if (SupabaseService.isConfigured && liveClient != null) {
      try {
        await liveClient.rpc(
          'send_circle_message',
          params: {
            'p_experience_id': widget.experience.id,
            'p_content': text,
          },
        );
        sentRemote = true;
      } catch (_) {}
    }

    final newMsg = _CircleChatMsg(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      senderId: senderId,
      senderName: senderName,
      message: text,
      createdAt: DateTime.now(),
    );

    if (sentRemote) {
      await _loadMessages();
    } else {
      final updated = [..._messages, newMsg];
      if (mounted) setState(() => _messages = updated);
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          _prefsMsgsKey,
          jsonEncode(
            updated
                .map(
                  (m) => {
                    'id': m.id,
                    'sender_id': m.senderId,
                    'sender_name': m.senderName,
                    'message': m.message,
                    'created_at': m.createdAt.toIso8601String(),
                  },
                )
                .toList(),
          ),
        );
      } catch (_) {}
    }

    if (mounted) setState(() => _isSendingMsg = false);
  }

  String _deterministicPin() {
    final code = (widget.experience.id.hashCode.abs() % 9000) + 1000;
    return code.toString();
  }

  Future<void> _loadPinState() async {
    final liveClient = SupabaseService.client;
    final currentUserId =
        ref.read(currentUserProvider)?.id ??
        (SupabaseService.isConfigured ? liveClient?.auth.currentUser?.id : null);
    final isHost =
        currentUserId != null && currentUserId == widget.experience.hostId;

    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefsCheckinKey) == true && mounted) {
        setState(() => _isCheckedIn = true);
      }
    } catch (_) {}

    if (isHost) {
      String? pin;
      if (SupabaseService.isConfigured && liveClient != null) {
        try {
          final res = await liveClient.rpc(
            'get_or_generate_checkin_pin',
            params: {'p_experience_id': widget.experience.id},
          );
          if (res != null && res.toString().trim().isNotEmpty) {
            pin = res.toString().trim();
          }
        } catch (_) {}
      }
      if (mounted) {
        setState(() => _hostPin = pin ?? _deterministicPin());
      }
    }
  }

  Future<void> _verifyPin() async {
    final pin = _pinController.text.trim();
    if (pin.length != 4) {
      setState(() {
        _pinStatusError = true;
        _pinStatusMsg = 'Please enter the 4-digit PIN shared by your host.';
      });
      return;
    }

    setState(() {
      _isCheckingPin = true;
      _pinStatusMsg = null;
      _pinStatusError = false;
    });

    var ok = false;
    String msg = 'Arrival verified! Enjoy the meetup.';
    final liveClient = SupabaseService.client;
    var usedRemote = false;

    if (SupabaseService.isConfigured && liveClient != null) {
      try {
        final res = await liveClient.rpc(
          'checkin_experience_with_pin',
          params: {'p_experience_id': widget.experience.id, 'p_pin': pin},
        );
        usedRemote = true;
        if (res is Map) {
          final map = Map<String, dynamic>.from(res);
          ok = map['success'] as bool? ?? false;
          if (map['message'] != null) msg = map['message'].toString();
        } else {
          ok = true;
        }
      } catch (_) {}
    }

    if (!usedRemote) {
      ok = pin == _deterministicPin();
      if (!ok) {
        msg = 'PIN did not match. Ask the host for their 4-digit Check-In PIN.';
      }
    }

    if (ok) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefsCheckinKey, true);
      } catch (_) {}
    }

    if (mounted) {
      setState(() {
        _isCheckingPin = false;
        _isCheckedIn = ok || _isCheckedIn;
        _pinStatusError = !ok;
        _pinStatusMsg = msg;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final liveClient = SupabaseService.client;
    final currentUserId =
        ref.read(currentUserProvider)?.id ??
        (SupabaseService.isConfigured ? liveClient?.auth.currentUser?.id : null);
    final isHost =
        currentUserId != null && currentUserId == widget.experience.hostId;

    final sheetBg = isDark ? AppColors.darkSurface : Colors.white;
    final cardBg = isDark ? AppColors.darkElevated : const Color(0xFFF6F4FA);
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        height: MediaQuery.of(context).size.height * 0.78,
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: borderColor, width: 0.8),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? Colors.white24 : Colors.black12,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.experience.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTypography.titleSmall.copyWith(
                            fontWeight: FontWeight.w800,
                            color: primaryText,
                          ),
                        ),
                        Text(
                          'Coordination & Venue Check-In',
                          style: AppTypography.bodySmall.copyWith(
                            fontSize: 12,
                            color: mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: Icon(Icons.close_rounded, color: mutedText),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: _buildTabButton(
                      label: 'Circle Chat',
                      icon: Icons.forum_rounded,
                      selected: _tabIndex == 0,
                      isDark: isDark,
                      onTap: () => setState(() => _tabIndex = 0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildTabButton(
                      label: isHost ? 'Host Check-In PIN' : 'Arrival Check-In',
                      icon: Icons.verified_user_rounded,
                      selected: _tabIndex == 1,
                      isDark: isDark,
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: borderColor),
            Expanded(
              child: _tabIndex == 0
                  ? _buildChatTab(
                      isDark,
                      currentUserId,
                      cardBg,
                      borderColor,
                      primaryText,
                      mutedText,
                    )
                  : _buildCheckInTab(
                      isDark,
                      isHost,
                      cardBg,
                      borderColor,
                      primaryText,
                      mutedText,
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTabButton({
    required String label,
    required IconData icon,
    required bool selected,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    final activeBg = isDark ? AppColors.brightViolet : AppColors.primaryPurple;
    final inactiveBg = isDark ? AppColors.darkElevated : AppColors.creamElevated;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
        decoration: BoxDecoration(
          color: selected ? activeBg : inactiveBg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected
                  ? Colors.white
                  : (isDark ? AppColors.darkMutedText : AppColors.mutedText),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected
                      ? Colors.white
                      : (isDark
                            ? AppColors.darkTextPrimary
                            : AppColors.deepPlum),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChatTab(
    bool isDark,
    String? currentUserId,
    Color cardBg,
    Color borderColor,
    Color primaryText,
    Color mutedText,
  ) {
    return Column(
      children: [
        Expanded(
          child: _isLoadingMsgs
              ? const Center(child: CircularProgressIndicator())
              : _messages.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.chat_bubble_outline_rounded,
                          size: 40,
                          color: mutedText,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Coordinate your arrival here!',
                          style: AppTypography.titleSmall.copyWith(
                            fontWeight: FontWeight.w700,
                            color: primaryText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Share what you\'re wearing or ask where everyone is sitting at ${widget.experience.venueName}.',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodySmall.copyWith(
                            color: mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  itemCount: _messages.length,
                  itemBuilder: (context, index) {
                    final msg = _messages[index];
                    final isMe =
                        msg.senderId == currentUserId ||
                        msg.senderId == 'local-user';

                    return Align(
                      alignment: isMe
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        constraints: BoxConstraints(
                          maxWidth: MediaQuery.of(context).size.width * 0.74,
                        ),
                        decoration: BoxDecoration(
                          color: isMe
                              ? (isDark
                                    ? AppColors.brightViolet
                                    : AppColors.primaryPurple)
                              : cardBg,
                          borderRadius: BorderRadius.circular(16),
                          border: isMe
                              ? null
                              : Border.all(color: borderColor, width: 0.8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (!isMe) ...[
                              Text(
                                msg.senderName,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? AppColors.softCoral
                                      : AppColors.mauve,
                                ),
                              ),
                              const SizedBox(height: 2),
                            ],
                            Text(
                              msg.message,
                              style: TextStyle(
                                fontSize: 13.5,
                                color: isMe ? Colors.white : primaryText,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              DateFormat('h:mm a').format(msg.createdAt),
                              style: TextStyle(
                                fontSize: 10,
                                color: isMe
                                    ? Colors.white70
                                    : mutedText.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        SafeArea(
          top: false,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            decoration: BoxDecoration(
              color: isDark ? AppColors.obsidian : Colors.white,
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgController,
                    style: TextStyle(color: primaryText, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Message your circle...',
                      hintStyle: TextStyle(color: mutedText),
                      filled: true,
                      fillColor: cardBg,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onSubmitted: (_) => _sendMessage(),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _isSendingMsg ? null : _sendMessage,
                  style: IconButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.brightViolet
                        : AppColors.primaryPurple,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.send_rounded, size: 19),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCheckInTab(
    bool isDark,
    bool isHost,
    Color cardBg,
    Color borderColor,
    Color primaryText,
    Color mutedText,
  ) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              children: [
                Icon(
                  isHost || _isCheckedIn
                      ? Icons.verified_user_rounded
                      : Icons.pin_rounded,
                  size: 40,
                  color: _isCheckedIn
                      ? const Color(0xFF10B981)
                      : (isDark
                            ? AppColors.brightViolet
                            : AppColors.primaryPurple),
                ),
                const SizedBox(height: 12),
                Text(
                  isHost
                      ? 'Your Host Check-In PIN'
                      : (_isCheckedIn
                            ? 'Arrival Verified!'
                            : 'Verify In-Person Arrival'),
                  style: AppTypography.titleMedium.copyWith(
                    fontWeight: FontWeight.w800,
                    color: primaryText,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  isHost
                      ? 'Share this 4-digit PIN aloud when members meet you at ${widget.experience.venueName}. Only real attendees unlock mutual matching & host trust credit.'
                      : (_isCheckedIn
                            ? 'You are checked in at ${widget.experience.venueName}! Post-circle mutual connections will unlock after the event.'
                            : 'Ask the host for the 4-digit Check-In PIN at the meetup spot to verify your attendance.'),
                  textAlign: TextAlign.center,
                  style: AppTypography.bodySmall.copyWith(
                    color: mutedText,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 20),
                if (isHost) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 28,
                      vertical: 14,
                    ),
                    decoration: BoxDecoration(
                      gradient: AppColors.purpleGradient,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Text(
                      _hostPin ?? _deterministicPin(),
                      style: const TextStyle(
                        fontSize: 30,
                        letterSpacing: 8,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: _hostPin ?? _deterministicPin()),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Check-in PIN copied to clipboard.'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded, size: 16),
                    label: const Text('Copy PIN'),
                  ),
                ] else if (!_isCheckedIn) ...[
                  TextField(
                    controller: _pinController,
                    keyboardType: TextInputType.number,
                    maxLength: 4,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 24,
                      letterSpacing: 8,
                      fontWeight: FontWeight.w800,
                      color: primaryText,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: '• • • •',
                      hintStyle: TextStyle(color: mutedText),
                      filled: true,
                      fillColor: isDark ? AppColors.darkSurface : Colors.white,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(color: borderColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      onPressed: _isCheckingPin ? null : _verifyPin,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? AppColors.brightViolet
                            : AppColors.primaryPurple,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: _isCheckingPin
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'Verify Arrival',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                    ),
                  ),
                ],
                if (_pinStatusMsg != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _pinStatusMsg!,
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(
                      fontWeight: FontWeight.w700,
                      color: _pinStatusError
                          ? AppColors.error
                          : const Color(0xFF10B981),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
