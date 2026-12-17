import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/widgets/navigation/cassette_navigation.dart';

void main() {
  const badgeKey = ValueKey('nav-count-/downloads');

  Future<void> mount(
    WidgetTester tester, {
    required int activeDownloads,
    int currentIndex = 0,
  }) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: CassetteTheme.light(),
        home: Scaffold(
          bottomNavigationBar: CassetteBottomNav(
            currentIndex: currentIndex,
            onSelected: (_) {},
            activeDownloads: activeDownloads,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final selected in [false, true]) {
    testWidgets(
      'the Downloads count sits on its own tab (selected: $selected)',
      (tester) async {
        await mount(tester, activeDownloads: 1, currentIndex: selected ? 1 : 0);

        final icon = find.byIcon(
          selected ? Icons.download_rounded : Icons.download_outlined,
        );
        final badge = find.byKey(badgeKey);
        final library = find.byIcon(Icons.video_library_outlined);

        expect(icon, findsOneWidget);
        expect(badge, findsOneWidget);
        expect(find.text('1'), findsOneWidget);

        final tab = tester.getRect(
          find.ancestor(of: icon, matching: find.byType(InkWell)).first,
        );
        final iconRect = tester.getRect(icon);
        final badgeRect = tester.getRect(badge);
        final libraryRect = tester.getRect(library);

        // The badge belongs to the Downloads tab, not the gap towards Library.
        expect(tab.contains(badgeRect.center), isTrue);
        expect(badgeRect.right, lessThan(libraryRect.left));

        // It hugs the icon's top-right corner, above the icon's centre.
        expect(badgeRect.center.dy, lessThan(iconRect.center.dy));
        expect(badgeRect.right, lessThanOrEqualTo(iconRect.right + 9));
        expect(badgeRect.left, greaterThan(iconRect.center.dx));
      },
    );
  }

  testWidgets('counts above nine stay compact', (tester) async {
    await mount(tester, activeDownloads: 12);

    expect(find.text('9+'), findsOneWidget);
    expect(find.text('12'), findsNothing);
    final tab = tester.getRect(
      find
          .ancestor(
            of: find.byIcon(Icons.download_outlined),
            matching: find.byType(InkWell),
          )
          .first,
    );
    expect(tab.contains(tester.getRect(find.byKey(badgeKey)).center), isTrue);
  });

  testWidgets('no count is shown when the queue is idle', (tester) async {
    await mount(tester, activeDownloads: 0);

    expect(find.byKey(badgeKey), findsNothing);
    expect(find.text('0'), findsNothing);
  });
}
