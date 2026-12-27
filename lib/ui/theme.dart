import 'package:material_ui/material_ui.dart';

/// Token warna dari docs/DESAIN.md.
abstract final class C {
  static const daun900 = Color(0xFF12372A);
  static const daun700 = Color(0xFF1D5B43);
  static const daun500 = Color(0xFF2F8560);
  static const daun100 = Color(0xFFDCEBE2);
  static const kunyit = Color(0xFFE3A92B);
  static const jati = Color(0xFF7A4B2A);
  static const kabut = Color(0xFFF3F6F2);
  static const putih = Color(0xFFFFFFFF);
  static const tinta = Color(0xFF16211C);
  static const lumut = Color(0xFF55655C);
  static const garis = Color(0xFFD5DED8);
  static const bahaya = Color(0xFFB3372B);
}

const _judul = 'Bricolage Grotesque';
const _isi = 'Plus Jakarta Sans';
const tabular = [FontFeature.tabularFigures()];

/// Skala huruf 13, 15, 17, 21, 28, 40. Isi minimal 16 di mobile.
abstract final class T {
  static const h1 = TextStyle(fontFamily: _judul, fontWeight: FontWeight.w700, fontSize: 28, height: 1.15, color: C.daun900);
  static const h2 = TextStyle(fontFamily: _judul, fontWeight: FontWeight.w700, fontSize: 21, height: 1.2, color: C.daun900);
  static const big = TextStyle(
      fontFamily: _judul, fontWeight: FontWeight.w700, fontSize: 40, height: 1.1, color: C.daun900, fontFeatures: tabular);
  static const body = TextStyle(fontFamily: _isi, fontSize: 16, height: 1.45, color: C.tinta);
  static const strong = TextStyle(fontFamily: _isi, fontSize: 16, height: 1.45, color: C.tinta, fontWeight: FontWeight.w600);
  static const title = TextStyle(fontFamily: _isi, fontSize: 17, height: 1.35, color: C.tinta, fontWeight: FontWeight.w600);
  static const muted = TextStyle(fontFamily: _isi, fontSize: 16, height: 1.45, color: C.lumut);
  static const small = TextStyle(fontFamily: _isi, fontSize: 14, height: 1.4, color: Color(0xFF46544C));
  static const label = TextStyle(fontFamily: _isi, fontSize: 15, height: 1.35, color: C.tinta, fontWeight: FontWeight.w600);
}

/// Kaca tebal: putih 90%. Dipakai input dan tombol kedua.
const kacaTebal = Color(0xE6FFFFFF);

ThemeData nandurTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.light,
    primary: C.daun700,
    onPrimary: C.putih,
    secondary: C.kunyit,
    onSecondary: C.daun900,
    error: C.bahaya,
    onError: C.putih,
    surface: C.putih,
    onSurface: C.tinta,
    onSurfaceVariant: C.lumut,
    outline: C.garis,
    outlineVariant: C.garis,
    primaryContainer: C.daun100,
    onPrimaryContainer: C.daun900,
  );
  final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  const btnText = TextStyle(fontFamily: _isi, fontSize: 17, fontWeight: FontWeight.w600);
  OutlineInputBorder border(Color c, [double w = 1]) =>
      OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: c, width: w));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: C.kabut,
    fontFamily: _isi,
    textTheme: const TextTheme(
      bodyLarge: T.body,
      bodyMedium: T.body,
      bodySmall: T.small,
      titleMedium: T.body,
      titleLarge: T.h2,
      labelLarge: btnText,
    ),
    dividerTheme: const DividerThemeData(color: C.garis, thickness: 1, space: 1),
    splashFactory: InkRipple.splashFactory,
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 56),
        backgroundColor: C.daun700,
        foregroundColor: C.putih,
        disabledBackgroundColor: C.garis,
        disabledForegroundColor: C.lumut,
        shape: shape,
        textStyle: btnText,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 56),
        backgroundColor: kacaTebal,
        foregroundColor: C.daun700,
        side: const BorderSide(color: C.daun700),
        shape: shape,
        textStyle: btnText,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(48, 48),
        foregroundColor: C.daun700,
        shape: shape,
        textStyle: const TextStyle(fontFamily: _isi, fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: kacaTebal,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(C.lumut),
      enabledBorder: border(C.lumut),
      focusedBorder: border(C.daun700, 2),
      errorBorder: border(C.bahaya),
      focusedErrorBorder: border(C.bahaya, 2),
      errorStyle: const TextStyle(fontFamily: _isi, fontSize: 15, color: C.bahaya, height: 1.35),
      errorMaxLines: 4,
      helperMaxLines: 4,
      helperStyle: T.small,
      suffixStyle: T.muted,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: C.daun900,
      contentTextStyle: TextStyle(fontFamily: _isi, fontSize: 16, color: C.putih, height: 1.4),
      actionTextColor: C.kunyit,
      behavior: SnackBarBehavior.floating,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: C.putih,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titleTextStyle: T.h2,
      contentTextStyle: T.body,
    ),
    checkboxTheme: const CheckboxThemeData(materialTapTargetSize: MaterialTapTargetSize.padded),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: C.daun700),
  );
}
