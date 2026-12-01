import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppTheme {
  static const Color defaultPrimary = Color(0xFF34C77B);

  static const List<(String, Color)> presetColors = [
    ('绿色', Color(0xFF34C77B)),
    ('靛蓝', Color(0xFF6C7BFF)),
    ('天蓝', Color(0xFF38BDF8)),
    ('紫色', Color(0xFFA78BFA)),
    ('粉色', Color(0xFFF472B6)),
    ('橙色', Color(0xFFFB923C)),
    ('红色', Color(0xFFF87171)),
    ('青色', Color(0xFF2DD4BF)),
  ];

  static final ValueNotifier<Color> primaryNotifier =
      ValueNotifier<Color>(defaultPrimary);

  static final ValueNotifier<ThemeMode> themeModeNotifier =
      ValueNotifier<ThemeMode>(ThemeMode.dark);

  static final ValueNotifier<String> localeNotifier =
      ValueNotifier<String>('zh');

  static Color get primarySeed => primaryNotifier.value;
  static ThemeMode get themeMode => themeModeNotifier.value;
  static String get localeCode => localeNotifier.value;

  static Future<void> loadPrimary() async {
    final prefs = await SharedPreferences.getInstance();
    final v = prefs.getInt('themePrimaryColor');
    if (v != null) primaryNotifier.value = Color(v);
    final modeStr = prefs.getString('themeMode');
    if (modeStr == 'light') {
      themeModeNotifier.value = ThemeMode.light;
    } else if (modeStr == 'system') {
      themeModeNotifier.value = ThemeMode.system;
    } else {
      themeModeNotifier.value = ThemeMode.dark;
    }
    final loc = prefs.getString('appLocale');
    if (loc == 'en' || loc == 'zh') {
      localeNotifier.value = loc!;
    }
  }

  static Future<void> setPrimary(Color c) async {
    primaryNotifier.value = c;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('themePrimaryColor', c.toARGB32());
  }

  static Future<void> setThemeMode(ThemeMode mode) async {
    themeModeNotifier.value = mode;
    final prefs = await SharedPreferences.getInstance();
    final raw = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.system => 'system',
      ThemeMode.dark => 'dark',
    };
    await prefs.setString('themeMode', raw);
  }

  static Future<void> setLocaleCode(String code) async {
    if (code != 'zh' && code != 'en') return;
    localeNotifier.value = code;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('appLocale', code);
  }
  static const Color accentViolet = Color(0xFF8B7CFF);
  static const Color successGreen = Color(0xFF34D399);
  static const Color warningAmber = Color(0xFFFBBF24);
  static const Color dangerRed = Color(0xFFF87171);

  static const Color bgDeep = Color(0xFF141722);
  static const Color bgElevated = Color(0xFF1D2230);
  static const Color pillSurface = Color(0xFF222736);

  static ThemeData darkTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primarySeed,
      brightness: Brightness.dark,
      surface: bgDeep,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: scheme,
      scaffoldBackgroundColor: bgDeep,
      splashFactory: InkRipple.splashFactory,
      filledButtonTheme: FilledButtonThemeData(
        style: ButtonStyle(
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return Colors.white.withValues(alpha: 0.16);
            }
            if (states.contains(WidgetState.hovered)) {
              return Colors.white.withValues(alpha: 0.08);
            }
            return null;
          }),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: ButtonStyle(
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return Colors.white.withValues(alpha: 0.12);
            }
            if (states.contains(WidgetState.hovered)) {
              return Colors.white.withValues(alpha: 0.06);
            }
            return null;
          }),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: ButtonStyle(
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return primarySeed.withValues(alpha: 0.18);
            }
            if (states.contains(WidgetState.hovered)) {
              return primarySeed.withValues(alpha: 0.08);
            }
            return null;
          }),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: ButtonStyle(
          overlayColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.pressed)) {
              return Colors.white.withValues(alpha: 0.14);
            }
            if (states.contains(WidgetState.hovered)) {
              return Colors.white.withValues(alpha: 0.07);
            }
            return null;
          }),
        ),
      ),
      cardTheme: CardThemeData(
        color: bgElevated,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: bgDeep,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: const Color(0xFF171B27),
        indicatorColor: primarySeed.withValues(alpha: 0.22),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: pillSurface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
    );
  }

  static ThemeData lightTheme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: primarySeed,
      brightness: Brightness.light,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      colorScheme: scheme,
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: Colors.black.withValues(alpha: 0.08)),
        ),
      ),
    );
  }
}
