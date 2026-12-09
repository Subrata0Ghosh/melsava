import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melsava/app/app_theme.dart';
import 'package:melsava/core/services/app_update_service.dart';
import 'package:melsava/core/utils/external_links.dart';
import 'package:melsava/features/profile/presentation/settings_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const urlLauncherChannel = MethodChannel('plugins.flutter.io/url_launcher');
  final launchedUrls = <String>[];

  setUp(() {
    launchedUrls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(urlLauncherChannel, (call) async {
          if (call.method == 'launch' || call.method == 'launchUrl') {
            final args = Map<String, dynamic>.from(call.arguments as Map);
            launchedUrls.add(args['url'] as String);
            return true;
          }
          if (call.method == 'canLaunch') {
            return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(urlLauncherChannel, null);
  });

  test('AppUpdateService.isNewerVersion compares semver and build numbers', () {
    expect(
      AppUpdateService.isNewerVersion(
        currentVersion: '1.1.0',
        currentBuild: 2,
        latestVersion: '1.1.1',
        latestBuild: 3,
      ),
      isTrue,
    );
    expect(
      AppUpdateService.isNewerVersion(
        currentVersion: '1.1.0',
        currentBuild: 2,
        latestVersion: '1.1.0',
        latestBuild: 3,
      ),
      isTrue,
    );
    expect(
      AppUpdateService.isNewerVersion(
        currentVersion: '1.1.0',
        currentBuild: 2,
        latestVersion: '1.1.0',
        latestBuild: 2,
      ),
      isFalse,
    );
    expect(
      AppUpdateService.isNewerVersion(
        currentVersion: '1.2.0',
        currentBuild: 4,
        latestVersion: '1.1.9',
        latestBuild: 10,
      ),
      isFalse,
    );
  });

  testWidgets('openPlayStoreListing opens Google Play market URI', (
    tester,
  ) async {
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              ctx = context;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    await openPlayStoreListing(ctx);
    expect(launchedUrls, ['market://details?id=com.technorchid.melsava']);
  });

  testWidgets(
    'AppUpdateService.showUpdateDialog displays release notes and opens Play Store',
    (tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: Builder(
              builder: (context) {
                ctx = context;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      const updateInfo = AppUpdateInfo(
        hasUpdate: true,
        isForceUpdate: false,
        currentVersion: '1.1.0',
        currentBuild: 2,
        latestVersion: '1.2.0',
        latestBuild: 5,
        releaseNotes: 'Faster GPS and smoother Home filters.',
        storeUrl: AppUpdateService.defaultPlayStoreUrl,
      );

      AppUpdateService.showUpdateDialog(ctx, updateInfo);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Update Available'), findsOneWidget);
      expect(
        find.text('Faster GPS and smoother Home filters.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Update Now'));
      await tester.pump();

      expect(launchedUrls, [AppUpdateService.defaultPlayStoreUrl]);
    },
  );

  testWidgets(
    'SettingsScreen shows Rate MELSAVA dialog and Check for App Updates row',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: const SettingsScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      final rateRow = find.text('Rate MELSAVA');
      await tester.scrollUntilVisible(rateRow, 200);
      await tester.pump();

      expect(rateRow, findsOneWidget);
      expect(find.text('Check for App Updates'), findsOneWidget);

      await tester.tap(rateRow);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Rate on Play Store'), findsOneWidget);
      await tester.tap(find.text('Rate on Play Store'));
      await tester.pump();

      expect(launchedUrls, ['market://details?id=com.technorchid.melsava']);
    },
  );
}
