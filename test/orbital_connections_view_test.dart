import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:melsava/app/app_theme.dart';
import 'package:melsava/features/connections/data/connections_repository.dart';
import 'package:melsava/features/connections/presentation/orbital_connections_view.dart';

void main() {
  testWidgets(
    'OrbitalConnectionsView scrolls cleanly with bottom nav clearance on short screens',
    (tester) async {
      tester.view.physicalSize = const Size(360, 680);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const conn = ConnectionModel(
        id: 'conn-1',
        partnerId: 'user-2',
        name: 'MELSAVA Admin Very Long Display Name',
        avatarUrl: '',
        bio: 'Photography & coffee lover',
        connectionType: 'Dates',
        rawConnectionType: 'explore_dating',
        experienceName: 'Sunset Photography Walk in Kalyani',
        lastMessage: 'See you there!',
        timeAgo: '2m ago',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(
            extendBody: true,
            body: OrbitalConnectionsView(
              connections: [conn],
              userAvatarUrl: '',
              userName: 'Tester',
            ),
            bottomNavigationBar: SizedBox(height: 88),
          ),
        ),
      );

      await tester.pump();
      expect(tester.takeException(), isNull);

      final chatButton = find.text('Open Private Chat');
      expect(chatButton, findsOneWidget);

      await tester.scrollUntilVisible(chatButton, 100);
      await tester.pump();

      final buttonRect = tester.getRect(chatButton);
      expect(buttonRect.bottom, lessThanOrEqualTo(680));
    },
  );
}
