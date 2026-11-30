import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/app.dart';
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

    expect(find.text('Your shelf is empty'), findsOneWidget);
  });
}
