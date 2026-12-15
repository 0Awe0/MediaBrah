import 'package:material_ui/material_ui.dart';

import 'cassette_colors.dart';
import 'cassette_tokens.dart';
import 'cassette_typography.dart';
import 'theme_settings.dart';

/// Builds the cassette-deck [ThemeData] for each display mode.
abstract final class CassetteTheme {
  static ThemeData light({
    Color accent = CassettePalette.coral,
    bool reduceMotion = false,
    CassetteTextSize textSize = CassetteTextSize.standard,
    CassetteDensity density = CassetteDensity.comfortable,
  }) {
    return _build(
      CassetteColors.light.withAccent(accent),
      reduceMotion,
      textSize,
      density,
    );
  }

  static ThemeData dark({
    Color accent = CassettePalette.coralBright,
    bool reduceMotion = false,
    CassetteTextSize textSize = CassetteTextSize.standard,
    CassetteDensity density = CassetteDensity.comfortable,
  }) {
    return _build(
      CassetteColors.dark.withAccent(accent),
      reduceMotion,
      textSize,
      density,
    );
  }

  static ThemeData amoled({
    Color accent = CassettePalette.coralBright,
    bool reduceMotion = false,
    CassetteTextSize textSize = CassetteTextSize.standard,
    CassetteDensity density = CassetteDensity.comfortable,
  }) {
    return _build(
      CassetteColors.amoled.withAccent(accent),
      reduceMotion,
      textSize,
      density,
    );
  }

  static ThemeData _build(
    CassetteColors c,
    bool reduceMotion,
    CassetteTextSize textSize,
    CassetteDensity density,
  ) {
    final transition = reduceMotion
        ? const _CassettePageTransition(Duration.zero)
        : const _CassettePageTransition(CassetteMotion.fast);
    final textTheme = CassetteTypography.textTheme(
      ink: c.ink,
      inkMuted: c.inkMuted,
    ).apply(fontSizeFactor: textSize.factor);
    final tight = density == CassetteDensity.compact;

    final scheme =
        ColorScheme.fromSeed(
          seedColor: c.accent,
          brightness: c.brightness,
        ).copyWith(
          primary: c.accent,
          onPrimary: c.onAccent,
          primaryContainer: c.surfaceAlt,
          onPrimaryContainer: c.ink,
          secondary: c.mustard,
          onSecondary: c.tapeWindow,
          secondaryContainer: c.surfaceAlt,
          onSecondaryContainer: c.ink,
          tertiary: c.teal,
          onTertiary: c.tapeWindow,
          surface: c.surface,
          onSurface: c.ink,
          surfaceContainerLowest: c.background,
          surfaceContainerLow: c.surface,
          surfaceContainer: c.surface,
          surfaceContainerHigh: c.surfaceAlt,
          surfaceContainerHighest: c.surfaceAlt,
          onSurfaceVariant: c.inkMuted,
          outline: c.outline,
          outlineVariant: c.outline.withValues(alpha: 0.35),
          error: c.danger,
          onError: c.creamWhite,
          shadow: c.shadow,
          scrim: c.tapeWindow,
          inverseSurface: c.tapeWindow,
          onInverseSurface: c.creamWhite,
          inversePrimary: c.accentBright,
        );

    final buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(CassetteRadii.md),
      side: BorderSide(color: c.outline, width: CassetteStroke.regular),
    );

    final buttonPadding = EdgeInsets.symmetric(
      horizontal: CassetteSpace.lg,
      vertical: tight ? CassetteSpace.sm : CassetteSpace.md,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: c.brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: c.background,
      canvasColor: c.background,
      cardColor: c.surface,
      dividerColor: c.outline.withValues(alpha: 0.25),
      disabledColor: c.inkMuted.withValues(alpha: 0.5),
      fontFamily: CassetteTypography.sans,
      textTheme: textTheme,
      visualDensity: density.visualDensity,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashColor: c.accent.withValues(alpha: 0.10),
      highlightColor: c.accent.withValues(alpha: 0.06),
      focusColor: c.accent.withValues(alpha: 0.16),
      hoverColor: c.accent.withValues(alpha: 0.08),
    );

    return base.copyWith(
      extensions: <ThemeExtension<dynamic>>[c],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        foregroundColor: c.ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        iconTheme: IconThemeData(color: c.ink, size: 22),
        titleTextStyle: textTheme.headlineMedium?.copyWith(color: c.ink),
        toolbarHeight: tight ? 52 : 60,
      ),
      cardTheme: CardThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: cassetteCardShape(c.outline),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          disabledBackgroundColor: c.surfaceAlt,
          disabledForegroundColor: c.inkMuted,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(color: c.onAccent),
          minimumSize: const Size(0, CassetteSizes.touchTarget),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: c.accent,
          foregroundColor: c.onAccent,
          elevation: 0,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
          minimumSize: const Size(0, CassetteSizes.touchTarget),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: c.ink,
          backgroundColor: c.surface,
          side: BorderSide(color: c.outline, width: CassetteStroke.regular),
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
          minimumSize: const Size(0, CassetteSizes.touchTarget),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: c.accent,
          padding: const EdgeInsets.symmetric(
            horizontal: CassetteSpace.md,
            vertical: CassetteSpace.sm,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(CassetteRadii.sm),
          ),
          textStyle: textTheme.labelLarge,
          minimumSize: const Size(0, CassetteSizes.touchTarget),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: c.ink,
          disabledForegroundColor: c.inkMuted.withValues(alpha: 0.5),
          highlightColor: c.accent.withValues(alpha: 0.12),
          minimumSize: const Size(
            CassetteSizes.touchTarget,
            CassetteSizes.touchTarget,
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.accent,
        foregroundColor: c.onAccent,
        elevation: 0,
        focusElevation: 0,
        hoverElevation: 0,
        highlightElevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.lg),
          side: BorderSide(color: c.outline, width: CassetteStroke.regular),
        ),
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: c.surface,
        hintStyle: textTheme.bodyMedium?.copyWith(color: c.inkMuted),
        labelStyle: textTheme.titleSmall?.copyWith(color: c.inkMuted),
        helperStyle: textTheme.bodySmall?.copyWith(color: c.inkMuted),
        errorStyle: textTheme.bodySmall?.copyWith(color: c.danger),
        prefixIconColor: c.inkMuted,
        suffixIconColor: c.inkMuted,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: CassetteSpace.md,
          vertical: CassetteSpace.md,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          borderSide: BorderSide(
            color: c.outline,
            width: CassetteStroke.regular,
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          borderSide: BorderSide(
            color: c.outline,
            width: CassetteStroke.regular,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          borderSide: BorderSide(
            color: c.accent,
            width: CassetteStroke.regular,
          ),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          borderSide: BorderSide(
            color: c.danger,
            width: CassetteStroke.regular,
          ),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          borderSide: BorderSide(
            color: c.danger,
            width: CassetteStroke.regular,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: c.surfaceAlt,
        selectedColor: c.accent,
        secondarySelectedColor: c.accent,
        disabledColor: c.surfaceAlt.withValues(alpha: 0.5),
        side: BorderSide(color: c.outline, width: CassetteStroke.regular),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.sm),
        ),
        labelStyle: CassetteTypography.monoStyle(size: 12, color: c.ink),
        secondaryLabelStyle: CassetteTypography.monoStyle(
          size: 12,
          color: c.onAccent,
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: CassetteSpace.sm,
          vertical: CassetteSpace.xs,
        ),
        showCheckmark: false,
        elevation: 0,
        pressElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        height: tight ? 58 : 68,
        indicatorColor: c.accent,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.sm),
        ),
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return CassetteTypography.monoStyle(
            size: 10,
            weight: selected ? FontWeight.w700 : FontWeight.w400,
            color: selected ? c.ink : c.inkMuted,
            letterSpacing: 0.4,
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          final selected = states.contains(WidgetState.selected);
          return IconThemeData(
            size: 22,
            color: selected ? c.onAccent : c.inkMuted,
          );
        }),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.surface,
        indicatorColor: c.accent,
        indicatorShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.sm),
        ),
        selectedIconTheme: IconThemeData(color: c.onAccent, size: 22),
        unselectedIconTheme: IconThemeData(color: c.inkMuted, size: 22),
        selectedLabelTextStyle: CassetteTypography.monoStyle(
          size: 10,
          weight: FontWeight.w700,
          color: c.ink,
        ),
        unselectedLabelTextStyle: CassetteTypography.monoStyle(
          size: 10,
          color: c.inkMuted,
        ),
        useIndicator: true,
        labelType: NavigationRailLabelType.all,
        minWidth: CassetteSizes.navRailWidth,
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surface,
        modalBackgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        modalElevation: 0,
        showDragHandle: true,
        dragHandleColor: c.inkMuted,
        dragHandleSize: const Size(44, 4),
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(CassetteRadii.xl),
          ),
          side: BorderSide(color: c.outline, width: CassetteStroke.regular),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.xl),
          side: BorderSide(color: c.outline, width: CassetteStroke.regular),
        ),
        titleTextStyle: textTheme.headlineSmall?.copyWith(color: c.ink),
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: c.ink),
        barrierColor: c.tapeWindow.withValues(alpha: 0.55),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          side: BorderSide(color: c.outline, width: CassetteStroke.regular),
        ),
        textStyle: textTheme.titleSmall,
        labelTextStyle: WidgetStatePropertyAll(textTheme.titleSmall),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: c.tapeWindow,
        contentTextStyle: textTheme.bodyMedium?.copyWith(color: c.creamWhite),
        actionTextColor: c.accentBright,
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        insetPadding: const EdgeInsets.all(CassetteSpace.lg),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.md),
          side: BorderSide(
            color: c.outline.withValues(alpha: 0.4),
            width: CassetteStroke.regular,
          ),
        ),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.tapeWindow,
          borderRadius: BorderRadius.circular(CassetteRadii.xs),
          border: Border.all(
            color: c.outline.withValues(alpha: 0.5),
            width: CassetteStroke.hairline,
          ),
        ),
        textStyle: CassetteTypography.monoStyle(size: 11, color: c.creamWhite),
        padding: const EdgeInsets.symmetric(
          horizontal: CassetteSpace.sm,
          vertical: CassetteSpace.xs,
        ),
        waitDuration: const Duration(milliseconds: 500),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.accent,
        linearTrackColor: c.surfaceAlt,
        circularTrackColor: c.surfaceAlt,
        linearMinHeight: 8,
        refreshBackgroundColor: c.surface,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: c.accent,
        inactiveTrackColor: c.surfaceAlt,
        thumbColor: c.accent,
        overlayColor: c.accent.withValues(alpha: 0.12),
        trackHeight: 6,
        activeTickMarkColor: c.onAccent,
        inactiveTickMarkColor: c.inkMuted,
        valueIndicatorColor: c.tapeWindow,
        valueIndicatorTextStyle: CassetteTypography.monoStyle(
          size: 11,
          color: c.creamWhite,
        ),
        thumbShape: const RoundSliderThumbShape(
          enabledThumbRadius: 9,
          elevation: 0,
        ),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.onAccent;
          return c.inkMuted;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return c.surfaceAlt;
        }),
        trackOutlineColor: WidgetStatePropertyAll(c.outline),
        trackOutlineWidth: const WidgetStatePropertyAll(CassetteStroke.regular),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(c.onAccent),
        side: BorderSide(color: c.outline, width: CassetteStroke.regular),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.xs / 2),
        ),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return c.accent;
          return c.inkMuted;
        }),
        materialTapTargetSize: MaterialTapTargetSize.padded,
      ),
      dividerTheme: DividerThemeData(
        color: c.outline.withValues(alpha: 0.25),
        thickness: CassetteStroke.hairline,
        space: CassetteSpace.lg,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: c.ink,
        textColor: c.ink,
        tileColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(CassetteRadii.sm),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: CassetteSpace.md,
          vertical: CassetteSpace.xs,
        ),
        titleTextStyle: textTheme.titleMedium,
        subtitleTextStyle: textTheme.bodySmall,
        minVerticalPadding: tight ? CassetteSpace.xs : CassetteSpace.sm,
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: c.accent,
        selectionColor: c.accent.withValues(alpha: 0.25),
        selectionHandleColor: c.accent,
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStatePropertyAll(c.outline.withValues(alpha: 0.35)),
        radius: const Radius.circular(4),
        thickness: const WidgetStatePropertyAll(6),
        interactive: true,
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.ink,
        unselectedLabelColor: c.inkMuted,
        labelStyle: textTheme.titleSmall,
        unselectedLabelStyle: textTheme.titleSmall,
        indicatorColor: c.accent,
        indicatorSize: TabBarIndicatorSize.label,
        dividerColor: c.outline.withValues(alpha: 0.25),
        splashFactory: InkRipple.splashFactory,
      ),
      pageTransitionsTheme: PageTransitionsTheme(
        builders: <TargetPlatform, PageTransitionsBuilder>{
          TargetPlatform.android: transition,
          TargetPlatform.windows: transition,
        },
      ),
    );
  }
}

/// Fades the incoming page without moving or snapshotting both screens.
class _CassettePageTransition extends PageTransitionsBuilder {
  const _CassettePageTransition(this.transitionDuration);

  @override
  final Duration transitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (transitionDuration == Duration.zero ||
        CassetteMotion.reduced(context)) {
      return child;
    }
    return FadeTransition(opacity: animation, child: child);
  }
}

/// Convenience access to the cassette palette from any widget.
extension CassetteThemeContext on BuildContext {
  CassetteColors get cassette =>
      Theme.of(this).extension<CassetteColors>() ?? CassetteColors.light;

  CassetteColors get colors => cassette;

  TextTheme get type => Theme.of(this).textTheme;
}
