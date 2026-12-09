import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/constants/app_typography.dart';
import '../../../../core/services/supabase_service.dart';
import '../../../../shared/widgets/primary_button.dart';
import '../../../auth/presentation/auth_providers.dart';

/// Zero-cost in-house Selfie Verification sheet.
///
/// Captures a live camera pose selfie, uploads it to the private folder in
/// Supabase Storage, and submits a `selfie_verifications` row for moderator approval.
class SelfieVerificationSheet extends ConsumerStatefulWidget {
  const SelfieVerificationSheet({super.key});

  static Future<void> show(BuildContext context) {
    HapticFeedback.lightImpact();
    return showModalBottomSheet(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const SelfieVerificationSheet(),
    );
  }

  @override
  ConsumerState<SelfieVerificationSheet> createState() =>
      _SelfieVerificationSheetState();
}

class _SelfieVerificationSheetState
    extends ConsumerState<SelfieVerificationSheet> {
  static const List<String> _posePrompts = [
    'Hold up 2 fingers (✌️) next to your face',
    'Give a clear thumbs up (👍) looking at the camera',
    'Smile and tilt your head slightly left',
  ];

  late final String _posePrompt =
      _posePrompts[DateTime.now().millisecond % _posePrompts.length];
  Uint8List? _imageBytes;
  String? _fileExt;
  bool _isSubmitting = false;
  bool _submitted = false;
  bool _needsSettings = false;
  String? _error;

  Future<void> _captureSelfie(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        preferredCameraDevice: CameraDevice.front,
        maxWidth: 900,
        imageQuality: 82,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      final ext = picked.name.contains('.')
          ? picked.name.split('.').last
          : 'jpg';
      if (mounted) {
        setState(() {
          _imageBytes = bytes;
          _fileExt = ext;
          _needsSettings = false;
          _error = null;
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        final isDenied =
            e.code.contains('denied') || e.code.contains('permission');
        setState(() {
          _needsSettings = isDenied;
          _error = isDenied
              ? 'Camera or photo permission is denied. Enable access in app settings.'
              : 'Camera unavailable: ${e.message ?? e.code}';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _needsSettings = false;
          _error = 'Camera unavailable: $e';
        });
      }
    }
  }

  Future<void> _submitVerification() async {
    final user = ref.read(currentUserProvider);
    if (user == null || _imageBytes == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final client = SupabaseService.client;
      if (client == null) {
        throw Exception('Verification service unavailable offline.');
      }

      final path =
          '${user.id}/verify_${DateTime.now().millisecondsSinceEpoch}.${_fileExt ?? 'jpg'}';
      await client.storage.from('avatars').uploadBinary(
            path,
            _imageBytes!,
            fileOptions: const FileOptions(upsert: true),
          );
      final publicUrl = client.storage.from('avatars').getPublicUrl(path);

      try {
        await client.from('selfie_verifications').insert({
          'user_id': user.id,
          'selfie_url': publicUrl,
          'pose_prompt': _posePrompt,
          'status': 'pending',
        });
      } catch (_) {
        // Fallback when migration 022 is not yet applied: submit a moderation ticket
        await client.rpc(
          'submit_user_report',
          params: {
            'p_reported_user_id': user.id,
            'p_reason': 'Other',
            'p_description':
                'SELFIE VERIFICATION REQUEST | Pose: $_posePrompt | Photo: $publicUrl',
            'p_content_type': 'profile',
          },
        );
      }

      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitted = true;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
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
    final user = ref.watch(currentUserProvider);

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
        border: Border.all(color: borderColor),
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
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(
                Icons.verified_user_rounded,
                color: Color(0xFF10B981),
                size: 26,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Selfie Identity Verification',
                  style: AppTypography.titleLarge.copyWith(
                    color: primaryText,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              IconButton(
                icon: Icon(Icons.close_rounded, color: mutedText),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          const SizedBox(height: 8),

          if (user?.isVerified == true)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Text(
                'Your profile is already verified! You carry the green Verified badge across circles.',
                style: AppTypography.bodyMedium.copyWith(
                  color: primaryText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else if (_submitted)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: borderColor),
              ),
              child: Column(
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: Color(0xFF10B981),
                    size: 40,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Verification Submitted!',
                    style: AppTypography.titleMedium.copyWith(
                      color: primaryText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'A community moderator will confirm your pose matches your profile photo and activate your Verified badge.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodySmall.copyWith(color: mutedText),
                  ),
                ],
              ),
            )
          else ...[
            Text(
              'Verified members build instant trust before meeting in person. Take a quick selfie matching this pose:',
              style: AppTypography.bodySmall.copyWith(color: mutedText),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: (isDark
                          ? AppColors.brightViolet
                          : AppColors.primaryPurple)
                      .withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.face_retouching_natural_rounded,
                    color: isDark
                        ? AppColors.brightViolet
                        : AppColors.primaryPurple,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _posePrompt,
                      style: AppTypography.titleSmall.copyWith(
                        color: primaryText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (_imageBytes != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: Image.memory(
                  _imageBytes!,
                  height: 180,
                  fit: BoxFit.cover,
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _captureSelfie(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_rounded, size: 18),
                      label: const Text('Take Selfie'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _captureSelfie(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_rounded, size: 18),
                      label: const Text('Gallery'),
                    ),
                  ),
                ],
              ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _error!,
                      style: const TextStyle(
                        color: AppColors.error,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  if (_needsSettings)
                    TextButton(
                      onPressed: Geolocator.openAppSettings,
                      child: const Text('Open Settings'),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            PrimaryButton(
              label: _imageBytes == null
                  ? 'Capture Pose Selfie First'
                  : 'Submit for Verification',
              isLoading: _isSubmitting,
              onPressed: _imageBytes == null
                  ? () => _captureSelfie(ImageSource.camera)
                  : _submitVerification,
            ),
          ],
        ],
      ),
    );
  }
}
