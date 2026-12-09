import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melsava/app/app_theme.dart';
import 'package:melsava/core/services/local_notification_service.dart';
import 'package:melsava/core/services/worldwide_location_service.dart';
import 'package:melsava/core/utils/external_links.dart';
import 'package:melsava/features/profile/data/notification_settings_provider.dart';
import 'package:melsava/shared/widgets/full_screen_radar_map_sheet.dart';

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

  test('LocalNotificationService respects user notification preferences', () {
    const prefs = NotificationPreferencesState(
      rsvpAlerts: true,
      matchMessages: false,
      radarAlerts: false,
      reminders: true,
    );

    expect(LocalNotificationService.shouldDisplayForType('rsvp', prefs), isTrue);
    expect(
      LocalNotificationService.shouldDisplayForType('reminder', prefs),
      isTrue,
    );
    expect(
      LocalNotificationService.shouldDisplayForType('match', prefs),
      isFalse,
    );
    expect(
      LocalNotificationService.shouldDisplayForType('message', prefs),
      isFalse,
    );
    expect(
      LocalNotificationService.shouldDisplayForType('radar_nearby', prefs),
      isFalse,
    );
    expect(
      LocalNotificationService.shouldDisplayForType('general', prefs),
      isTrue,
    );
  });

  testWidgets('openMapsDirections launches geo URI with coordinates', (
    tester,
  ) async {
    late BuildContext capturedContext;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) {
              capturedContext = ctx;
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );

    await openMapsDirections(
      capturedContext,
      lat: 19.0760,
      lon: 72.8777,
      label: 'Artisan Coffee Roasters',
    );

    expect(launchedUrls, hasLength(1));
    expect(launchedUrls.first, startsWith('geo:19.076,72.8777?q=19.076,72.8777'));
  });

  testWidgets(
    'FullScreenRadarMapSheet renders confirm and Directions buttons under AppTheme.dark',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: const FullScreenRadarMapSheet(
            location: WorldLocation.defaultLocation,
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Set as Meetup Spot ✓'), findsOneWidget);
      expect(find.byIcon(Icons.directions_rounded), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
