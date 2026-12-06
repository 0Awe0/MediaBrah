import 'package:material_ui/material_ui.dart';

/// Shape, spacing, stroke and motion constants shared by the whole app.
/// Keeping them here is what makes every screen feel like one cassette deck.
abstract final class CassetteRadii {
  static const double xs = 6;
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 14;
  static const double xl = 20;
  static const double xxl = 28;
  static const double pill = 999;

  static const BorderRadius xsAll = BorderRadius.all(Radius.circular(xs));
  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius pillAll = BorderRadius.all(Radius.circular(pill));
}

abstract final class CassetteSpace {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double huge = 48;
}

abstract final class CassetteStroke {
  static const double hairline = 1;
  static const double regular = 2;
  static const double thick = 3;
  static const double chunky = 5;
}

abstract final class CassetteMotion {
  static bool reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  static const Duration fast = Duration(milliseconds: 120);
  static const Duration base = Duration(milliseconds: 220);
  static const Duration slow = Duration(milliseconds: 420);
  static const Duration reelSpin = Duration(seconds: 4);
  static const Duration tapeRecord = Duration(seconds: 6);
}

abstract final class CassetteSizes {
  static const double bottomNavHeight = 72;
  static const double navRailWidth = 92;
  static const double navRailExtendedWidth = 220;
  static const double sidebarWidth = 340;
  static const double playerPaneMinWidth = 380;
  static const double contentMaxWidth = 1240;
  static const double thumbnailRadius = 10;
  static const double labelTile = 34;
  static const double reel = 40;
  static const double reelSmall = 30;
  static const double reelLarge = 58;
  static const double touchTarget = 48;
  static const double windowMinWidth = 960;
  static const double windowMinHeight = 640;
}

/// A 2px brown outline, the signature stroke of the design system.
BorderSide cassetteBorderSide(
  Color color, {
  double width = CassetteStroke.regular,
}) {
  return BorderSide(color: color, width: width);
}

/// The default card shape: rounded cassette body with a chunky outline.
RoundedRectangleBorder cassetteCardShape(
  Color outline, {
  double radius = CassetteRadii.lg,
  double width = CassetteStroke.regular,
}) {
  return RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(radius),
    side: BorderSide(color: outline, width: width),
  );
}

/// Flat "sticker" shadow: a hard offset, never a blur, so surfaces stay
/// flat-coloured as the spec requires.
List<BoxShadow> cassetteShadow(
  Color shadow, {
  Offset offset = const Offset(0, 2),
}) {
  return <BoxShadow>[BoxShadow(color: shadow, offset: offset, blurRadius: 0)];
}
