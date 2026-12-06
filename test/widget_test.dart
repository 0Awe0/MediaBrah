import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/app.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/widgets/navigation/cassette_navigation.dart';

void main() {
  testWidgets('home renders and the bottom navigation switches tabs', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    expect(find.text('MediaBrah'), findsOneWidget);
    expect(find.text("Paste a link, I'll tape it!"), findsOneWidget);
    expect(find.byType(CassetteBottomNav), findsOneWidget);

    final logo = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/icons/mediabrah.png',
      ),
    );
    expect(logo.width, 52);
    expect(logo.semanticLabel, 'MediaBrah logo');

    await tester.tap(find.byIcon(Icons.download_outlined));
    await tester.pumpAndSettle();

    expect(find.text('No tapes recording'), findsOneWidget);
  });

  testWidgets('wide layouts use the rail instead of the bottom bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    expect(find.byType(CassetteNavRail), findsOneWidget);
    expect(find.byType(CassetteBottomNav), findsNothing);

    await tester.tap(find.byIcon(Icons.video_library_outlined));
    await tester.pumpAndSettle();

    expect(find.text('YOUR SHELF OF TAPES'), findsOneWidget);
  });

  testWidgets('backgrounding the app locks the private vault', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MediaBrahApp)),
    );
    container.read(libraryProvider.notifier).unlockVault();
    expect(container.read(libraryProvider).vaultUnlocked, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(container.read(libraryProvider).vaultUnlocked, isFalse);

    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
  });
}
