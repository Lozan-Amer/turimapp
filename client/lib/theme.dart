// AI-assisted (Claude). Needs human review.
import 'package:material_ui/material_ui.dart';

/// The colors, letters and shapes of the whole app. A screen does not choose
/// its own colors: it takes them from here, through the theme.
const _ink = Color(0xFF22262B);
const _quietInk = Color(0xFF5A626B);
const _red = Color(0xFFC93A26);
const _darkRed = Color(0xFFB32C1A);
const _green = Color(0xFF1D5C56);
const _yellow = Color(0xFFF2C14B);
const _onYellow = Color(0xFF2B2413);
const _gray = Color(0xFFEEF1F3);
const _fieldLine = Color(0xFF7D868F);

/// The light stripes of the awning, between the red ones.
const awningLight = Color(0xFFF6D9D2);

/// The content does not get wider than this, also on a computer.
const contentWidth = 560.0;

const _colors = ColorScheme.light(
  primary: _green,
  secondary: _yellow,
  onSecondary: _onYellow,
  secondaryContainer: _green,
  onSecondaryContainer: Colors.white,
  tertiary: _red,
  onTertiary: Colors.white,
  error: _darkRed,
  errorContainer: Color(0xFFFDEAE4),
  onErrorContainer: Color(0xFF7C2411),
  onSurface: _ink,
  onSurfaceVariant: _quietInk,
  surfaceContainerHighest: _gray,
  outline: _fieldLine,
  outlineVariant: Color(0xFFDFE3E6),
);

const _title = TextStyle(fontFamily: 'Secular One', color: _ink, height: 1.2);

final appTheme = ThemeData(
  colorScheme: _colors,
  fontFamily: 'Rubik',
  scaffoldBackgroundColor: Colors.white,
  textTheme: TextTheme(
    headlineLarge: _title.copyWith(fontSize: 36),
    headlineMedium: _title.copyWith(fontSize: 28),
    titleLarge: _title.copyWith(fontSize: 24),
    titleMedium: _title.copyWith(fontSize: 18),
    bodyLarge: const TextStyle(fontSize: 17, height: 1.4),
    bodyMedium: const TextStyle(fontSize: 16, height: 1.45),
    bodySmall: const TextStyle(fontSize: 14, height: 1.4),
  ),
  appBarTheme: AppBarTheme(
    // The awning is behind it: see PageBar.
    backgroundColor: Colors.transparent,
    foregroundColor: Colors.white,
    scrolledUnderElevation: 0,
    centerTitle: false,
    titleTextStyle: _title.copyWith(fontSize: 22, color: Colors.white),
  ),
  cardTheme: const CardThemeData(
    color: _gray,
    elevation: 0,
    margin: EdgeInsets.only(bottom: 12),
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(14)),
    ),
  ),
  listTileTheme: const ListTileThemeData(
    contentPadding: EdgeInsets.symmetric(horizontal: 18, vertical: 6),
    titleTextStyle: TextStyle(
      fontFamily: 'Rubik',
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: _ink,
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: _red,
      foregroundColor: Colors.white,
      minimumSize: const Size(64, 52),
      shape: _buttonShape,
      padding: const EdgeInsets.symmetric(horizontal: 28),
      textStyle: const TextStyle(
        fontFamily: 'Rubik',
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: _ink,
      shape: _buttonShape,
      side: BorderSide.none,
      minimumSize: const Size(48, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      textStyle: _buttonText,
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: _green,
      minimumSize: const Size(48, 44),
      textStyle: _buttonText,
    ),
  ),
  segmentedButtonTheme: SegmentedButtonThemeData(
    style: SegmentedButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: _ink,
      selectedBackgroundColor: _green,
      selectedForegroundColor: Colors.white,
      shape: _buttonShape,
      side: const BorderSide(color: _fieldLine),
      minimumSize: const Size(48, 48),
      textStyle: _buttonText,
    ),
  ),
  chipTheme: ChipThemeData(
    backgroundColor: _gray,
    selectedColor: _green,
    disabledColor: const Color(0xFFF7F8F9),
    showCheckmark: false,
    side: BorderSide.none,
    shape: _buttonShape,
    labelStyle: TextStyle(
      fontFamily: 'Rubik',
      fontSize: 16,
      fontWeight: FontWeight.w500,
      color: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? const Color(0xFF7D868F)
            : states.contains(WidgetState.selected)
            ? Colors.white
            : _ink,
      ),
    ),
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: Colors.white,
    border: _fieldBorder(Colors.transparent),
    enabledBorder: _fieldBorder(_fieldLine),
    focusedBorder: _fieldBorder(_green, 2),
    errorBorder: _fieldBorder(_darkRed),
    focusedErrorBorder: _fieldBorder(_darkRed, 2),
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: Colors.white,
    titleTextStyle: _title.copyWith(fontSize: 22),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(18)),
    ),
  ),
  snackBarTheme: const SnackBarThemeData(
    behavior: SnackBarBehavior.floating,
    backgroundColor: _ink,
    shape: _buttonShape,
  ),
);

const _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(12)),
);

const _buttonText = TextStyle(
  fontFamily: 'Rubik',
  fontSize: 15,
  fontWeight: FontWeight.w500,
);

OutlineInputBorder _fieldBorder(Color color, [double width = 1]) =>
    OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(12)),
      borderSide: BorderSide(color: color, width: width),
    );
