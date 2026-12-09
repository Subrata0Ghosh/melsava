import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melsava/app/app_theme.dart';
import 'package:melsava/shared/models/experience_model.dart';
import 'package:melsava/shared/widgets/experience_card.dart';

void main() {
  testWidgets(
    'ExperienceCard top badges wrap without overlapping on narrow width',
    (tester) async {
      final exp = ExperienceModel(
        id: 'exp-1',
        title: 'winter picnic',
        description: 'Fun outdoor social gathering',
        categoryName: 'Cultural Activities',
        categoryIcon: '🏛️',
        coverImageUrl: '',
        city: 'Kalyani',
        venueName: 'Online Experience',
        venueAddress: 'Online',
        isOnline: true,
        startsAt: DateTime.now().add(const Duration(days: 5)),
        durationMinutes: 90,
        maxParticipants: 6,
        currentParticipants: 1,
        hostName: 'Host',
        hostAvatar: '',
        attendeeAvatars: const [],
        hasJoined: true,
        isBoosted: true,
      );

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 340,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ExperienceCard(
                      experience: exp,
                      isHostFollowed: true,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(tester.takeException(), isNull);

      final categoryRect = tester.getRect(find.text('Cultural Activities'));
      final boostedRect = tester.getRect(find.text('Boosted'));
      final joinedRect = tester.getRect(find.text('✓ Joined'));

      expect(categoryRect.overlaps(boostedRect), isFalse);
      expect(categoryRect.overlaps(joinedRect), isFalse);
      expect(boostedRect.overlaps(joinedRect), isFalse);
    },
  );
}
