import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_router.dart';
import 'app_theme.dart';
import 'theme_provider.dart';
import '../core/constants/app_constants.dart';
import '../core/services/local_notification_service.dart';
import '../features/auth/presentation/auth_providers.dart';
import '../features/notifications/data/notifications_repository.dart';
import '../features/profile/data/notification_settings_provider.dart';

/// Global custom scroll behavior that ensures ClampingScrollPhysics across all platforms
/// preventing pull-down overscroll voids and blank gaps.
class MelsavaScrollBehavior extends MaterialScrollBehavior {
  const MelsavaScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }
}

/// Root widget for the MELSAVA application supporting both Light and Dark themes.
class MelsavaApp extends ConsumerStatefulWidget {
  const MelsavaApp({super.key});

  @override
  ConsumerState<MelsavaApp> createState() => _MelsavaAppState();
}

class _MelsavaAppState extends ConsumerState<MelsavaApp> {
  @override
  void initState() {
    super.initState();
    LocalNotificationService.instance.initialize();
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(appRouterProvider);
    final currentUser = ref.watch(currentUserProvider);

    LocalNotificationService.instance.syncRealtimeSubscription(
      userId: currentUser?.id,
      readPrefs: () => ref.read(notificationPreferencesProvider),
      onNewNotification: () => ref.invalidate(appNotificationsProvider),
    );

    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      scrollBehavior: const MelsavaScrollBehavior(),
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
      builder: (context, child) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final overlayStyle = isDark
            ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              )
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              );
        return AnnotatedRegion<SystemUiOverlayStyle>(
          value: overlayStyle,
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
