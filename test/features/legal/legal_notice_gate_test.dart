import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/settings/app_preferences.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/legal/legal_notice_gate.dart';

class _Preferences extends AppPreferencesNotifier {
  @override
  AppPreferences build() => const AppPreferences();

  @override
  Future<void> acceptLegalNotice() async {
    state = state.copyWith(legalAccepted: true);
  }
}

void main() {
  testWidgets('first-launch gate works above the Navigator', (tester) async {
    LegalNoticeGate.acceptedOverride = null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appPreferencesProvider.overrideWith(_Preferences.new)],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          builder: (context, child) => LegalNoticeGate(child: child!),
          home: const Scaffold(body: Text('Library ready')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Before we tape'), findsOneWidget);
    expect(find.text('Library ready'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text("Got it, let's tape"));
    await tester.pumpAndSettle();
    expect(find.text('Before we tape'), findsNothing);
    expect(find.text('Library ready'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
