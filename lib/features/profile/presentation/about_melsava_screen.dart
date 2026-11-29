import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/app_typography.dart';
import '../../../shared/widgets/melsava_logo.dart';

/// Screen 15 (from Image 3 / Master Design): About MELSAVA Philosophy & Community Links
///
/// Features:
/// - Scenic twilight mountain sunset backdrop with friends overlooking the city
/// - Glowing brand logo & mission: "Meet through moments. Less swiping. More living."
/// - Terms of Service, Privacy Policy & Community Guidelines
/// - Official social channel links (Web, Instagram, Twitter/X, YouTube)
class AboutMelsavaScreen extends StatelessWidget {
  const AboutMelsavaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF140E26),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // ── Scenic Twilight Mountain Sunset Backdrop (Screen 15) ─────────
          Image.asset(
            'assets/images/splash_scenic_backdrop.png',
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF18102E),
                    Color(0xFF381A54),
                    Color(0xFF8627BE),
                    Color(0xFF160E28),
                  ],
                ),
              ),
            ),
          ),

          // ── Gradient Shadow Overlay ──────────────────────────────────────
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.45, 0.8, 1.0],
                colors: [
                  Colors.black.withValues(alpha: 0.35),
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.45),
                  Colors.black.withValues(alpha: 0.80),
                ],
              ),
            ),
          ),

          // ── Main Content Layout ──────────────────────────────────────────
          SafeArea(
            child: Column(
              children: [
                // Top Bar with Back Button
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          icon: const Icon(
                            Icons.arrow_back_rounded,
                            color: Colors.white,
                          ),
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/discover');
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                const Spacer(flex: 3),

                // Glowing Brand Icon (Image 3 Screen 15)
                Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFA855F7).withValues(alpha: 0.65),
                        blurRadius: 40,
                        spreadRadius: 6,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: MelsavaLogo(size: 80, showWordmark: false),
                  ),
                ),

                const SizedBox(height: 18),

                // MELSAVA Wordmark
                Text(
                  AppConstants.appName,
                  style: AppTypography.displayMedium.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 6.0,
                    fontSize: 28,
                    shadows: [
                      Shadow(
                        color: Colors.white.withValues(alpha: 0.8),
                        blurRadius: 18,
                      ),
                      Shadow(
                        color: const Color(0xFFA855F7).withValues(alpha: 0.85),
                        blurRadius: 36,
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 8),

                // Tagline & Manifesto
                Text(
                  'Meet through moments.',
                  style: AppTypography.titleMedium.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Less swiping. More living.',
                  style: AppTypography.bodySmall.copyWith(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),

                const Spacer(flex: 7),

                // ── Legal Policy Links ─────────────────────────────────────
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  children: [
                    _buildFooterLink(context, 'Terms of Service'),
                    Text(
                      '•',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    _buildFooterLink(context, 'Privacy Policy'),
                    Text(
                      '•',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                    _buildFooterLink(context, 'Community Guidelines'),
                  ],
                ),

                const SizedBox(height: 16),

                // ── Social Media Icons Row (Screen 15) ─────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _buildSocialIcon(
                      context,
                      Icons.language_rounded,
                      'Website',
                      'https://melsava.app',
                    ),
                    const SizedBox(width: 20),
                    _buildSocialIcon(
                      context,
                      Icons.camera_alt_outlined,
                      'Instagram',
                      'https://instagram.com/melsava.app',
                    ),
                    const SizedBox(width: 20),
                    _buildSocialIcon(
                      context,
                      Icons.alternate_email_rounded,
                      'X / Social',
                      'https://x.com/melsavaapp',
                    ),
                    const SizedBox(width: 20),
                    _buildSocialIcon(
                      context,
                      Icons.play_circle_outline_rounded,
                      'Community Safety',
                      'https://melsava.app/safety',
                    ),
                  ],
                ),

                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showLegalModal(BuildContext context, String title, String content) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? AppColors.darkSurface : AppColors.white;
    final primaryText = isDark ? AppColors.darkTextPrimary : AppColors.deepPlum;
    final mutedText = isDark ? AppColors.darkMutedText : AppColors.mutedText;
    final borderColor = isDark ? AppColors.darkBorder : AppColors.divider;

    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(ctx).size.height * 0.72,
        padding: EdgeInsets.fromLTRB(
          22,
          14,
          22,
          MediaQuery.of(ctx).padding.bottom + 24,
        ),
        decoration: BoxDecoration(
          color: sheetBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: borderColor),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 42,
                height: 4,
                decoration: BoxDecoration(
                  color: mutedText.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: AppTypography.titleLarge.copyWith(
                      color: primaryText,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: mutedText),
                  onPressed: () => Navigator.of(ctx).pop(),
                ),
              ],
            ),
            Divider(height: 1, color: borderColor),
            const SizedBox(height: 14),
            Expanded(
              child: SingleChildScrollView(
                child: Text(
                  content,
                  style: AppTypography.bodyMedium.copyWith(
                    color: primaryText,
                    height: 1.55,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooterLink(BuildContext context, String text) {
    return GestureDetector(
      onTap: () {
        if (text == 'Community Guidelines') {
          context.push('/community-guidelines');
        } else if (text == 'Terms of Service') {
          _showLegalModal(
            context,
            'Terms of Service',
            'MELSAVA connects adults (18+) for respectful, small-group experiences at vetted public venues and curated 1-on-1 mutual Sparks.\n\n'
            '1. Eligibility & Conduct: Members must be at least 18 years old and follow our Community Guidelines at every meetup.\n\n'
            '2. Public Venues Only: Hosts must list verified public locations (cafes, parks, studios, community spaces). Private home addresses are never allowed.\n\n'
            '3. Safety & Reporting: Any member may block or report abusive conduct, harassment, or safety concerns at any time for moderator review.',
          );
        } else {
          _showLegalModal(
            context,
            'Privacy Policy',
            'Your safety and personal privacy come first on MELSAVA.\n\n'
            '1. Private Verification: Your date of birth confirms 18+ eligibility privately and is never shown on your profile card.\n\n'
            '2. Mutual Consent: Direct chats open only after mutual selection (post-meetup mutual choice or mutual Daily Spark).\n\n'
            '3. Account Control: You can update your visibility, pause discovery via Ghost Mode, or permanently delete your account and personal records directly from Settings.',
          );
        }
      },
      child: Text(
        text,
        style: TextStyle(
          color: Colors.white.withValues(alpha: 0.90),
          fontSize: 12,
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.underline,
          decorationColor: Colors.white54,
        ),
      ),
    );
  }

  Widget _buildSocialIcon(
    BuildContext context,
    IconData icon,
    String label,
    String url,
  ) {
    return Tooltip(
      message: label,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () async {
          HapticFeedback.lightImpact();
          await Clipboard.setData(ClipboardData(text: url));
          if (!context.mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text('$label link copied: $url'),
              duration: const Duration(seconds: 2),
            ),
          );
        },
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white30, width: 1.0),
          ),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}
