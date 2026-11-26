import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renest/src/app.dart';
import 'package:renest/src/features/paywall/paywall_screen.dart';
import 'package:renest/src/models/design.dart';
import 'package:renest/src/router.dart';
import 'package:renest/src/services/app_mode.dart';
import 'package:renest/src/theme.dart';

void main() {
  testWidgets('first launch shows onboarding', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appModeProvider.overrideWithValue(AppMode.demo),
          onboardedProvider.overrideWith((ref) => false),
        ],
        child: const RenestApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Your room.\nReimagined.'), findsOneWidget);
    expect(find.text('Skip'), findsOneWidget);
  });

  testWidgets('home renders for onboarded user', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appModeProvider.overrideWithValue(AppMode.demo),
          onboardedProvider.overrideWith((ref) => true),
        ],
        child: const RenestApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Renest'), findsOneWidget);
    expect(find.text('My designs'), findsOneWidget); // bottom nav

    await tester.scrollUntilVisible(
      find.text('Photograph my room'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Photograph my room'), findsOneWidget);
  });

  testWidgets('paywall lays out without overflow', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appModeProvider.overrideWithValue(AppMode.demo)],
        child: MaterialApp(
          theme: RenestTheme.dark,
          home: const PaywallScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('10 designs'), findsOneWidget);
    expect(find.text('30 designs'), findsOneWidget);
    expect(find.text('100 designs'), findsOneWidget);
    // A layout blowup (infinite-width button in ListTile.trailing)
    // surfaces as a FlutterError here.
    expect(tester.takeException(), isNull);
  });

  test('design serialization round-trips', () {
    final design = Design(
      id: '42',
      beforeUrl: '/tmp/a.jpg',
      afterUrl: '/tmp/b.jpg',
      roomType: RoomType.kitchen,
      style: DesignStyle.japandi,
      createdAt: DateTime.utc(2026, 7, 12),
    );
    final restored = Design.fromMap(design.id, design.toMap());
    expect(restored.roomType, RoomType.kitchen);
    expect(restored.style, DesignStyle.japandi);
    expect(restored.afterUrl, '/tmp/b.jpg');
  });
}
