import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const signaturePurple = Color(0xFF7543DC);
const signaturePink = Color(0xFFC3317E);
const signatureGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [signaturePurple, signaturePink],
);
ThemeData vybellaTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: signaturePurple,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xFFC7AAFF) : const Color(0xFF6930C9),
        onPrimary: dark ? const Color(0xFF27113F) : Colors.white,
        secondary: dark ? const Color(0xFFFFA8D1) : const Color(0xFFAC286B),
        surface: dark ? const Color(0xFF1C1627) : const Color(0xFFFFFBFF),
        onSurface: dark ? const Color(0xFFF4EDF9) : const Color(0xFF23182F),
        onSurfaceVariant: dark
            ? const Color(0xFFCEC0DA)
            : const Color(0xFF665773),
        surfaceContainerLow: dark
            ? const Color(0xFF221A30)
            : const Color(0xFFF7F0FA),
        surfaceContainer: dark
            ? const Color(0xFF292034)
            : const Color(0xFFF1E8F6),
        surfaceContainerHigh: dark
            ? const Color(0xFF342A40)
            : const Color(0xFFEDE2F3),
        surfaceContainerHighest: dark
            ? const Color(0xFF3F334B)
            : const Color(0xFFE5D7EE),
        outline: dark ? const Color(0xFF9F8FAB) : const Color(0xFF82718F),
        outlineVariant: dark
            ? const Color(0xFF4A3B56)
            : const Color(0xFFDED0E7),
      );
  final bg = dark ? const Color(0xFF120E1A) : const Color(0xFFF9F5FC);
  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    fontFamily: 'Manrope',
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(48, 48),
        side: BorderSide(color: scheme.outline),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
      surfaceTintColor: Colors.transparent,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surface,
      indicatorColor: scheme.primaryContainer,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surface,
      surfaceTintColor: Colors.transparent,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: scheme.inverseSurface,
      contentTextStyle: TextStyle(color: scheme.onInverseSurface),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
      },
    ),
  );
}

class GradientButton extends StatelessWidget {
  final VoidCallback? onPressed;
  final String label;
  const GradientButton({
    super.key,
    required this.onPressed,
    required this.label,
  });
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: onPressed == null ? null : signatureGradient,
      color: onPressed == null
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : null,
      borderRadius: BorderRadius.circular(16),
    ),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Colors.transparent,
        disabledBackgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        disabledForegroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        shadowColor: Colors.transparent,
      ),
      onPressed: onPressed,
      child: Text(label),
    ),
  );
}
