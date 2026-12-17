import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

/// ISYGEAR design tokens.
///
/// The original names (ink, dark, text2, hint, border, divider, surface) are
/// kept so every existing screen keeps compiling, but their values are now the
/// new teal / navy palette. New tokens sit underneath.
class AppColors {
  // ---- original names (re-tinted) ----
  static const ink = Color(0xFF0B2A33); // deep navy-teal, main text
  static const dark = Color(0xFF0E7C86); // brand teal (buttons, accents)
  static const text2 = Color(0xFF475569);
  static const hint = Color(0xFF7C8DA0);
  static const border = Color(0xFFCBD5E1);
  static const divider = Color(0xFFE2E8F0);
  static const surface = Color(0xFFF1F5F9);

  // ---- new tokens ----
  static const bg = Color(0xFFF4F8FA); // scaffold background
  static const card = Colors.white;
  static const teal = Color(0xFF0E7C86);
  static const tealLight = Color(0xFF14B8A6);
  static const tealSoft = Color(0xFFE0F5F4);
  static const blue = Color(0xFF2563EB);
  static const blueSoft = Color(0xFFE3ECFF);
  static const orange = Color(0xFFF97316);
  static const orangeSoft = Color(0xFFFFEDD5);
  static const violet = Color(0xFF7C3AED);
  static const violetSoft = Color(0xFFEDE5FF);
  static const green = Color(0xFF16A34A);
  static const greenSoft = Color(0xFFDCFCE7);
  static const amber = Color(0xFFD97706);
  static const amberSoft = Color(0xFFFEF3C7);
  static const red = Color(0xFFDC2626);
  static const redSoft = Color(0xFFFEE2E2);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0E7C86), Color(0xFF2563EB)],
  );
  static const buttonGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFF0E9AA7), Color(0xFF0E7C86)],
  );

  static List<BoxShadow> softShadow = [
    BoxShadow(
      color: const Color(0xFF0B2A33).withValues(alpha: 0.07),
      blurRadius: 18,
      offset: const Offset(0, 6),
    ),
  ];
}

TextStyle inter(double size,
        {FontWeight weight = FontWeight.w400, Color color = AppColors.ink}) =>
    GoogleFonts.plusJakartaSans(
        fontSize: size, fontWeight: weight, color: color);

/// iOS feel everywhere: bouncing overscroll, no glow, drag with any pointer.
class IosScrollBehavior extends MaterialScrollBehavior {
  const IosScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());

  @override
  Widget buildOverscrollIndicator(
          BuildContext context, Widget child, ScrollableDetails details) =>
      child;
}

ThemeData buildTheme() {
  final base = ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme: ColorScheme.fromSeed(
      seedColor: AppColors.teal,
      primary: AppColors.teal,
      surface: Colors.white,
    ),
    textTheme: GoogleFonts.plusJakartaSansTextTheme(),
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.transparent,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
      TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
    }),
  );

  return base.copyWith(
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: inter(20, weight: FontWeight.w800),
    ),
    progressIndicatorTheme:
        const ProgressIndicatorThemeData(color: AppColors.teal),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: AppColors.ink,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      contentTextStyle: inter(13.5, weight: FontWeight.w600, color: Colors.white),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: inter(18, weight: FontWeight.w800),
      contentTextStyle: inter(14, color: AppColors.text2),
    ),
    dividerTheme:
        const DividerThemeData(color: AppColors.divider, thickness: 1),
  );
}