import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:melsava/app/app_theme.dart';
import 'package:melsava/core/services/worldwide_location_service.dart';
import 'package:melsava/features/auth/domain/app_user.dart';
import 'package:melsava/features/discovery/presentation/widgets/interest_lobby_section.dart';
import 'package:melsava/features/entitlements/data/entitlements_repository.dart';
import 'package:melsava/features/entitlements/domain/entitlement_models.dart';
import 'package:melsava/features/experiences/data/experiences_repository.dart';
import 'package:melsava/features/experiences/domain/circle_creation_model.dart';
import 'package:melsava/features/experiences/presentation/widgets/circle_chat_and_checkin_sheet.dart';
import 'package:melsava/features/sparks/presentation/sparks_view.dart';
import 'package:melsava/shared/models/experience_model.dart';
import 'package:melsava/shared/widgets/app_error_widget.dart';
import 'package:melsava/shared/widgets/confirmation_dialog.dart';
import 'package:melsava/shared/widgets/empty_state_widget.dart';
import 'package:melsava/shared/widgets/secondary_button.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Pay & Use / MELSAVA+ Entitlements (Closed Beta)', () {
    test('All gated features start locked by default', () {
      const ent = UserEntitlements();
      expect(ent.hasAccess(FeatureGateKeys.ghostMode), isFalse);
      expect(ent.hasAccess(FeatureGateKeys.passportCity), isFalse);
      expect(ent.hasAccess(FeatureGateKeys.priorityWaitlist), isFalse);
      expect(ent.hasAccess(FeatureGateKeys.recurringCircles), isFalse);
      expect(ent.hasAccess(FeatureGateKeys.friendPlusOne), isFalse);
      expect(ent.hasAccess(FeatureGateKeys.unlimitedSparks), isFalse);
      expect(ent.hasAccess(FeatureGateKeys.seeWhoSparked), isFalse);
    });

    test('claimBetaPass unlocks gated feature locally in closed beta', () async {
      final repo = EntitlementsRepository();
      final before = await repo.fetchMyEntitlements();
      expect(before.hasAccess(FeatureGateKeys.passportCity), isFalse);

      final after = await repo.claimBetaPass(FeatureGateKeys.passportCity);
      expect(after.hasAccess(FeatureGateKeys.passportCity), isTrue);
      expect(after.creditsFor(FeatureGateKeys.passportCity), greaterThan(0));
    });

    test('MELSAVA+ subscription unlocks all features', () {
      const plusUser = UserEntitlements(plusActive: true);
      expect(plusUser.hasAccess(FeatureGateKeys.ghostMode), isTrue);
      expect(plusUser.hasAccess(FeatureGateKeys.passportCity), isTrue);
      expect(plusUser.hasAccess(FeatureGateKeys.recurringCircles), isTrue);
    });
  });

  group('CircleCreationInput coordinates compatibility', () {
    test('toRpcParams stays backward compatible while preserving lat/lng', () {
      final input = CircleCreationInput(
        title: 'Sunday Heritage Photo Walk',
        description:
            'Casual morning stroll and photography around historic lanes.',
        categoryId: 'cat-1',
        city: 'Kolkata',
        area: 'Park Street',
        venueName: 'Flurys Cafe',
        venueAddress: '18 Park St, Kolkata',
        venueLat: 22.5535,
        venueLng: 88.3526,
        startsAt: DateTime.now().add(const Duration(days: 2)),
        durationMinutes: 90,
        maxParticipants: 6,
      );

      expect(input.validate(), isNull);
      expect(input.venueLat, 22.5535);
      expect(input.venueLng, 88.3526);
      final params = input.toRpcParams();
      expect(params['p_title'], 'Sunday Heritage Photo Walk');
      expect(params.containsKey('p_venue_lat'), isFalse);
    });

    test('AppUser and ExperienceModel track gender & balanced mix cleanly', () {
      const user = AppUser(
        id: 'u1',
        email: 'test@example.com',
        gender: 'man',
        interestedIn: 'women',
      );
      expect(user.gender, 'man');
      expect(user.interestedIn, 'women');
      expect(user.copyWith(interestedIn: 'everyone').interestedIn, 'everyone');

      final exp = ExperienceModel(
        id: 'e1',
        title: 'Balanced Mix Coffee',
        description: 'Balanced 50/50 meetup',
        categoryName: 'Coffee',
        categoryIcon: '☕',
        coverImageUrl: '',
        city: 'Mumbai',
        venueName: 'Blue Tokai',
        venueAddress: 'Bandra West',
        startsAt: DateTime.now().add(const Duration(days: 1)),
        durationMinutes: 90,
        maxParticipants: 6,
        currentParticipants: 4,
        hostName: 'Rohan',
        hostAvatar: '',
        attendeeAvatars: const [],
        isGenderBalanced: true,
        menJoined: 2,
        womenJoined: 2,
      );
      expect(exp.isGenderBalanced, isTrue);
      expect(exp.menJoined, 2);
      expect(exp.womenJoined, 2);
      final roundTrip = ExperienceModel.fromJson(exp.toJson());
      expect(roundTrip.isGenderBalanced, isTrue);
      expect(roundTrip.womenJoined, 2);
    });

    test('Category/Intent mapping and Boosted sorting match live taxonomy', () {
      final coffeeCircle = ExperienceModel(
        id: 'c1',
        title: 'Bandra Pour-Over Coffee & Genuine Conversations',
        description: 'Small-group pour-over tasting and real conversations.',
        categoryName: 'Coffee & Conversation',
        categoryIcon: '☕',
        coverImageUrl: '',
        city: 'Mumbai',
        venueName: 'Blue Tokai',
        venueAddress: 'Bandra West',
        venueLat: 19.0607,
        venueLng: 72.8336,
        startsAt: DateTime.now().add(const Duration(days: 1)),
        durationMinutes: 90,
        maxParticipants: 6,
        currentParticipants: 3,
        hostName: 'MELSAVA Host',
        hostAvatar: '',
        attendeeAvatars: const [],
        isGenderBalanced: true,
        menJoined: 1,
        womenJoined: 2,
        isBoosted: true,
        boostedUntil: DateTime.now().add(const Duration(days: 5)),
      );
      final walkCircle = ExperienceModel(
        id: 'c2',
        title: 'Rabindra Sarobar Morning Lake Walk',
        description: 'Scenic wellness stroll around the lake.',
        categoryName: 'Nature Walks',
        categoryIcon: '🥾',
        coverImageUrl: '',
        city: 'Kolkata',
        venueName: 'Lake Gate 2',
        venueAddress: 'Southern Ave',
        startsAt: DateTime.now().add(const Duration(days: 1)),
        durationMinutes: 60,
        maxParticipants: 8,
        currentParticipants: 2,
        hostName: 'Host',
        hostAvatar: '',
        attendeeAvatars: const [],
      );

      expect(
        SupabaseExperiencesRepository.matchesCategoryKey(
          coffeeCircle,
          'Social',
        ),
        isTrue,
      );
      expect(
        SupabaseExperiencesRepository.matchesCategoryKey(
          walkCircle,
          'Outdoors',
        ),
        isTrue,
      );
      expect(
        SupabaseExperiencesRepository.matchesIntentKey(coffeeCircle, 'Dating'),
        isTrue,
      );
      expect(
        SupabaseExperiencesRepository.matchesIntentKey(
          coffeeCircle,
          'Friendship',
        ),
        isTrue,
      );
      expect(
        SupabaseExperiencesRepository.matchesIntentKey(
          coffeeCircle,
          'Serious Relationship',
        ),
        isTrue,
      );
      expect(coffeeCircle.hasMapCoordinates, isTrue);
      expect(coffeeCircle.isBoostedActive, isTrue);

      final ranked = SupabaseExperiencesRepository.applyFiltersAndRanking([
        walkCircle,
        coffeeCircle,
      ]);
      expect(ranked.first.id, 'c1');
    });
  });

  group('Dark & Light Theme Widget Rendering', () {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      final modeName = brightness == Brightness.dark ? 'Dark' : 'Light';

      testWidgets(
        'Shared widgets, InterestLobbySection, and CircleChatAndCheckInSheet render cleanly in $modeName mode',
        (tester) async {
          final theme = brightness == Brightness.dark
              ? AppTheme.dark
              : AppTheme.light;
          final sampleExp = ExperienceModel(
            id: 'exp-theme-test',
            title: 'Evening Coffee & Book Swap',
            description: 'Bring your favorite paperback for a relaxing chat.',
            categoryName: 'Coffee',
            categoryIcon: 'coffee',
            coverImageUrl: '',
            startsAt: DateTime.now().add(const Duration(hours: 12)),
            durationMinutes: 90,
            city: 'Kolkata',
            venueName: 'Blue Tokai Coffee',
            venueAddress: 'Park Street, Kolkata',
            hostId: 'host-1',
            hostName: 'Riya',
            hostAvatar: '',
            attendeeAvatars: const [],
            maxParticipants: 6,
            currentParticipants: 2,
          );

          await tester.pumpWidget(
            ProviderScope(
              child: MaterialApp(
                theme: theme,
                home: Scaffold(
                  body: SingleChildScrollView(
                    child: Column(
                      children: [
                        const SparksView(),
                        const InterestLobbySection(
                          location: WorldLocation(
                            name: 'Kolkata',
                            city: 'Kolkata',
                            country: 'India',
                            lat: 22.5726,
                            lon: 88.3639,
                          ),
                        ),
                        SecondaryButton(
                          label: 'Secondary',
                          onPressed: () {},
                        ),
                        const EmptyStateWidget(
                          icon: Icons.explore_off_rounded,
                          title: 'Empty Check',
                          message: 'Nothing here yet.',
                        ),
                        const AppErrorWidget(message: 'Sample error'),
                        ConfirmationDialog(
                          title: 'Confirm Action',
                          message: 'Proceed safely?',
                          onConfirm: () {},
                        ),
                        SizedBox(
                          height: 400,
                          child: CircleChatAndCheckInSheet(
                            experience: sampleExp,
                            initialTab: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );

          await tester.pumpAndSettle();

          expect(find.text("I'm Free in Kolkata"), findsOneWidget);
          expect(find.text('Showing Everyone'), findsOneWidget);
          expect(find.text('Secondary'), findsOneWidget);
          expect(find.text('Empty Check'), findsOneWidget);
          expect(find.text('Confirm Action'), findsOneWidget);
          expect(find.text('Verify In-Person Arrival'), findsOneWidget);
        },
      );
    }
  });
}
