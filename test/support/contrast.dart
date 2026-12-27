import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nandur/ui/glass.dart';

double contrastRatio(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (x > y ? x + 0.05 : y + 0.05) / (x > y ? y + 0.05 : x + 0.05);
}

/// Kontras semua teks di layar, dihitung dari warna (bukan piksel, supaya sama di macOS dan Linux).
///
/// Untuk teks di atas kaca: semua lapisan tembus pandang di antara teks dan latar ditumpuk,
/// lalu dihitung terhadap SETIAP warna latar "Kebun pagi". Yang diperiksa adalah hasil terburuk,
/// yaitu seandainya bagian tergelap (atau paling terang) gambar tepat berada di balik teks.
/// Mengembalikan kontras terendah yang ditemukan.
double expectTextContrast(WidgetTester tester) {
  var checked = 0;
  var lowest = double.infinity;
  for (final e in find.byType(RichText).evaluate()) {
    final span = (e.widget as RichText).text;
    final style = span.style;
    final text = span.toPlainText().trim();
    if (style?.color == null || text.isEmpty) continue;
    if ((style!.fontFamily ?? '').contains('Icons')) continue;
    final layers = <Color>[]; // dari yang terdekat dengan teks
    List<Color>? bases;
    var disabled = false;
    e.visitAncestorElements((a) {
      final w = a.widget;
      if (w is ButtonStyleButton && !w.enabled) disabled = true;
      if (bases != null) return true;
      if (w is KebunPagi) {
        bases = KebunPagi.palette(w.kind);
        return true;
      }
      final Color? c = switch (w) {
        Material(type: != MaterialType.transparency, :final color) => color,
        ColoredBox(:final color) => color,
        DecoratedBox(decoration: BoxDecoration(:final color)) => color,
        _ => null,
      };
      if (c == null || c.a == 0) return true;
      if (c.a == 1) {
        bases = [c];
      } else {
        layers.add(c);
      }
      return true;
    });
    if (disabled) continue;
    expect(bases, isNotNull, reason: 'Latar "$text" tidak ditemukan');
    final size = style.fontSize ?? 14;
    final large = size >= 24 || (size >= 18.66 && (style.fontWeight?.value ?? 400) >= 700);
    for (final base in bases!) {
      var bg = base;
      for (final l in layers.reversed) {
        bg = Color.alphaBlend(l, bg);
      }
      final ratio = contrastRatio(Color.alphaBlend(style.color!, bg), bg);
      if (ratio < lowest) lowest = ratio;
      expect(ratio, greaterThanOrEqualTo(large ? 3.0 : 4.5),
          reason: 'Kontras "$text" hanya ${ratio.toStringAsFixed(2)} di atas latar terburuk $base (${layers.length} lapis kaca)');
    }
    checked++;
  }
  expect(checked, greaterThan(0));
  return lowest;
}
