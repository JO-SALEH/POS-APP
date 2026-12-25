import 'package:flutter/material.dart';

/// Same palette as JO PHARMA (Vanta black + metallic gold).
class JC {
  static const bg = Color(0xFF050505);
  static const surface = Color(0xFF0B0B0B);
  static const surface2 = Color(0xFF111111);
  static const surface3 = Color(0xFF191919);
  static const border = Color(0xFF202020);
  static const borderHi = Color(0xFF34302A);
  static const gold = Color(0xFFD4AF62);
  static const goldHi = Color(0xFFF4D58D);
  static const goldDark = Color(0xFF98752F);
  static const onGold = Color(0xFF080705);
  static const silver = Color(0xFFF5F5F5);
  static const silverDim = Color(0xFFC8C8C8);
  static const muted = Color(0xFF858585);
  static const danger = Color(0xFFD95757);
  static const success = Color(0xFF25A878);
  static const warn = Color(0xFFE8B13A);
}

/// Fade + slight slide between pages (the default Windows transition is a hard cut).
class _SoftTransitions extends PageTransitionsBuilder {
  const _SoftTransitions();
  @override
  Widget buildTransitions<T>(PageRoute<T> route, BuildContext context, Animation<double> a, Animation<double> sa, Widget child) {
    final c = CurvedAnimation(parent: a, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: c,
      child: SlideTransition(position: Tween<Offset>(begin: const Offset(0, 0.03), end: Offset.zero).animate(c), child: child),
    );
  }
}

ThemeData buildTheme() {
  OutlineInputBorder ob(Color c, [double w = 1.2]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: const ColorScheme.dark(
        primary: JC.gold, onPrimary: JC.onGold, secondary: JC.goldHi, surface: JC.surface, onSurface: JC.silver, error: JC.danger),
    scaffoldBackgroundColor: JC.bg,
    canvasColor: JC.surface,
    dividerColor: JC.border,
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.windows: _SoftTransitions(),
      TargetPlatform.linux: _SoftTransitions(),
      TargetPlatform.macOS: _SoftTransitions(),
    }),
    dialogTheme: DialogThemeData(
      backgroundColor: JC.surface2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: JC.borderHi)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: JC.surface2,
      labelStyle: const TextStyle(color: JC.silverDim),
      hintStyle: const TextStyle(color: JC.muted),
      border: ob(JC.border),
      enabledBorder: ob(JC.border),
      focusedBorder: ob(JC.gold, 1.6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: JC.surface3,
      contentTextStyle: const TextStyle(color: JC.silver),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: JC.gold)),
    ),
    scrollbarTheme: ScrollbarThemeData(thumbColor: WidgetStateProperty.all(JC.borderHi)),
  );
}

String money(num v) {
  final neg = v < 0;
  final s = v.abs().toStringAsFixed(2);
  final parts = s.split('.');
  final ip = parts[0];
  final b = StringBuffer();
  for (var i = 0; i < ip.length; i++) {
    if (i > 0 && (ip.length - i) % 3 == 0) b.write(',');
    b.write(ip[i]);
  }
  return '${neg ? '-' : ''}$b.${parts[1]}';
}
