import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melsava/app/app_theme.dart';
import 'package:melsava/features/discovery/presentation/discover_screen.dart';
import 'package:melsava/features/experiences/data/experiences_repository.dart';
import 'package:melsava/features/notifications/data/notifications_repository.dart';
import 'package:melsava/features/sparks/presentation/sparks_view.dart';
import 'package:melsava/shared/models/experience_model.dart';
import 'package:melsava/shared/widgets/activity_radar_map_card.dart';

void main() {
  testWidgets(
    'DiscoverScreen shows mode bar at top and surfaces filtered results immediately',
    (tester) async {
      final coffeeExp = ExperienceModel(
        id: 'exp-coffee',
        title: 'Morning Coffee Chat',
        description: 'Relaxed cafe chat',
        categoryName: 'Coffee & Conversation',
        categoryIcon: '☕',
        coverImageUrl: '',
        city: 'Mumbai',
        venueName: 'Blue Tokai',
        venueAddress: 'Bandra West',
        startsAt: DateTime.now().add(const Duration(days: 2)),
        durationMinutes: 90,
        maxParticipants: 6,
        currentParticipants: 2,
        hostName: 'Alex',
        hostAvatar: '',
        attendeeAvatars: const [],
      );

      final walkExp = ExperienceModel(
        id: 'exp-walk',
        title: 'Evening Park Walk',
        description: 'Sunset walk',
        categoryName: 'Nature Walks',
        categoryIcon: '🌿',
        coverImageUrl: '',
        city: 'Mumbai',
        venueName: 'Joggers Park',
        venueAddress: 'Bandra',
        startsAt: DateTime.now().add(const Duration(days: 3)),
        durationMinutes: 60,
        maxParticipants: 8,
        currentParticipants: 3,
        hostName: 'Sam',
        hostAvatar: '',
        attendeeAvatars: const [],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            publishedExperiencesProvider.overrideWith(
              (ref) async => [coffeeExp, walkExp],
            ),
            activityCategoriesProvider.overrideWith(
              (ref) async => ['All', 'Coffee & Conversation', 'Nature Walks'],
            ),
            newInYourAreaExperiencesProvider.overrideWith(
              (ref) async => const [],
            ),
            unreadNotificationsCountProvider.overrideWithValue(0),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const DiscoverScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Top mode switcher is immediately visible on Home.
      expect(find.text('Circles'), findsOneWidget);
      expect(find.text('Sparks'), findsOneWidget);
      expect(find.text('Radar'), findsOneWidget);

      // Tapping a category chip immediately shows active filter bar & matching result.
      await tester.tap(find.text('Coffee & Conversation'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('1 experience found'), findsOneWidget);
      expect(find.text('Clear all'), findsOneWidget);
      expect(find.text('Morning Coffee Chat'), findsOneWidget);
      expect(find.text('Evening Park Walk'), findsNothing);

      // Clearing filters restores full browse view.
      await tester.tap(find.text('Clear all'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Popular Categories'), findsOneWidget);
      expect(find.text('1 experience found'), findsNothing);

      // Tapping Radar switches directly to ActivityRadarMapCard.
      await tester.tap(find.text('Radar'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(ActivityRadarMapCard), findsOneWidget);

      // Tapping Sparks switches directly to SparksView.
      await tester.tap(find.text('Sparks'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(SparksView), findsOneWidget);
    },
  );
}
