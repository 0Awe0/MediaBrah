import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/app.dart';

void main() {
  testWidgets('renders the cassette design preview', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    expect(find.text('MediaBrah'), findsOneWidget);
    expect(find.text("Paste a link, I'll tape it!"), findsOneWidget);
    expect(find.text('DESIGN TOKENS · STEP 1'), findsOneWidget);
  });
}
