import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/widgets/spinning_reel.dart';

void main() {
  testWidgets(
    'reducing motion stops the reel ticker and permits it to resume',
    (tester) async {
      Future<void> showReel({required bool reduce, bool spinning = true}) =>
          tester.pumpWidget(
            MaterialApp(
              home: MediaQuery(
                data: MediaQueryData(disableAnimations: reduce),
                child: SpinningReel(spinning: spinning),
              ),
            ),
          );

      await showReel(reduce: false);
      final controller =
          tester
                  .widget<RotationTransition>(find.byType(RotationTransition))
                  .turns
              as AnimationController;
      expect(controller.isAnimating, isTrue);

      await showReel(reduce: true);
      expect(controller.isAnimating, isFalse);
      await showReel(reduce: true, spinning: false);
      await showReel(reduce: true);
      expect(controller.isAnimating, isFalse);

      await showReel(reduce: false);
      expect(controller.isAnimating, isTrue);
      await showReel(reduce: false, spinning: false);
      expect(controller.isAnimating, isFalse);
    },
  );
}
