import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_typography.dart';
import '../../../shared/widgets/primary_button.dart';
import '../../../shared/widgets/secondary_button.dart';
import '../../connections/data/connections_repository.dart';
import 'auth_providers.dart';

/// Account suspension notice screen with zero-cost moderation appeal submission.
class SuspendedScreen extends ConsumerStatefulWidget {
  const SuspendedScreen({super.key});

  @override
  ConsumerState<SuspendedScreen> createState() => _SuspendedScreenState();
}

class _SuspendedScreenState extends ConsumerState<SuspendedScreen> {
  final _reasonCtrl = TextEditingController(text: 'Account Suspension Review');
  final _explanationCtrl = TextEditingController();
  bool _isSubmitting = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _explanationCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitAppeal() async {
    if (_explanationCtrl.text.trim().length < 10) {
      setState(
        () => _error = 'Please share at least 10 characters explaining your appeal.',
      );
      return;
    }
    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    try {
      final ok = await ref
          .read(connectionsRepositoryProvider)
          .submitAppeal(
            reason: _reasonCtrl.text.trim(),
            explanation: _explanationCtrl.text.trim(),
          );
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitted = ok;
        if (!ok) _error = 'Could not submit appeal right now. Please try again.';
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
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;
    final cardBg = isDark ? AppColors.darkSurface : AppColors.white;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;

    return Scaffold(
      backgroundColor: isDark ? AppColors.obsidian : AppColors.warmIvory,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 24),
              Center(
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: AppColors.error.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.gpp_bad_rounded,
                    color: AppColors.error,
                    size: 36,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Account Suspended',
                textAlign: TextAlign.center,
                style: AppTypography.headlineMedium.copyWith(
                  color: primaryText,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Your MELSAVA account is currently suspended under our Community Safety Guidelines. You may submit an appeal for moderator review below.',
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(
                  color: mutedText,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor),
                ),
                child: _submitted
                    ? Column(
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF10B981),
                            size: 36,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'Appeal Received',
                            style: AppTypography.titleMedium.copyWith(
                              color: primaryText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Our safety team will review your appeal shortly.',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodySmall.copyWith(
                              color: mutedText,
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Submit an Appeal',
                            style: AppTypography.titleSmall.copyWith(
                              color: primaryText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: _explanationCtrl,
                            maxLines: 4,
                            maxLength: 1000,
                            style: TextStyle(color: primaryText, fontSize: 13.5),
                            decoration: InputDecoration(
                              hintText:
                                  'Explain why you believe this suspension should be lifted...',
                              hintStyle: TextStyle(color: mutedText),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              _error!,
                              style: const TextStyle(
                                color: AppColors.error,
                                fontSize: 12,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          PrimaryButton(
                            label: 'Submit Appeal',
                            isLoading: _isSubmitting,
                            onPressed: _submitAppeal,
                          ),
                        ],
                      ),
              ),
              const SizedBox(height: 18),
              SecondaryButton(
                label: 'Sign Out',
                onPressed: () async {
                  await ref.read(authRepositoryProvider).signOut();
                  ref.read(currentUserProvider.notifier).state = null;
                  if (context.mounted) context.go('/welcome');
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
