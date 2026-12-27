import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Path SVG sederhana (M L H V Q C Z, koordinat mutlak) menjadi [Path].
Path svgPath(String d) {
  final p = Path();
  final tokens = RegExp(r'[MLHVQCZ]|-?\d*\.?\d+').allMatches(d).map((m) => m.group(0)!).toList();
  final isCmd = RegExp(r'[MLHVQCZ]');
  var i = 0;
  var cmd = '';
  double x = 0, y = 0;
  double n() => double.parse(tokens[i++]);
  while (i < tokens.length) {
    if (isCmd.hasMatch(tokens[i])) cmd = tokens[i++];
    switch (cmd) {
      case 'M':
        x = n();
        y = n();
        p.moveTo(x, y);
        cmd = 'L';
      case 'L':
        x = n();
        y = n();
        p.lineTo(x, y);
      case 'H':
        x = n();
        p.lineTo(x, y);
      case 'V':
        y = n();
        p.lineTo(x, y);
      case 'Q':
        final a = n(), b = n();
        x = n();
        y = n();
        p.quadraticBezierTo(a, b, x, y);
      case 'C':
        final a = n(), b = n(), c = n(), e = n();
        x = n();
        y = n();
        p.cubicTo(a, b, c, e, x, y);
      case 'Z':
        p.close();
      default:
        i++;
    }
  }
  return p;
}

// Geometri logo resmi, disalin apa adanya dari assets/logo/mark-terbalik.svg,
// mark.svg, dan logo-terbalik.svg (kotak pandang 100 x 100). Jangan diubah di
// sini: ubah sumbernya, lalu salin lagi.
const _ringRadii = [12.0, 23.0, 34.0];
const _leafKunyit = 'M50 44C50 24 62 11 83 11C83 32 71 44 50 44Z';
const _leafPutih = 'M50 50C50 35 40 25 22 25C22 41 32 50 50 50Z';
const _wordmark = 'M4.09 0V-19.72V-32.55H11.41L11.35 -22.82H12.59Q14.94 -33.42 23.99 -33.42Q29.64 -33.42 32.58 -29.45Q35.53 -25.48 35.53 -16.99V0H26.54V-16Q26.54 -21.2 25.02 -23.59Q23.5 -25.98 20.58 -25.98Q18.1 -25.98 16.43 -24.46Q14.76 -22.94 13.92 -20.4Q13.08 -17.86 13.02 -14.76V0ZM50.47 0.87Q46.38 0.87 43.77 -1.52Q41.17 -3.91 41.17 -8.43Q41.17 -11.97 42.97 -14.01Q44.76 -16.06 48.27 -17.14Q51.77 -18.23 56.73 -18.97Q59.71 -19.41 61.1 -19.96Q62.5 -20.52 62.5 -22.38Q62.5 -24.12 61.26 -25.36Q60.02 -26.6 57.35 -26.6Q54.68 -26.6 52.61 -25.2Q50.53 -23.81 49.85 -20.96L41.97 -23.37Q43.46 -28.4 47.49 -30.91Q51.52 -33.42 57.54 -33.42Q64.6 -33.42 67.95 -29.91Q71.3 -26.41 71.3 -18.97V-13.39Q71.3 -6.7 71.98 0H64.11Q63.86 -1.55 63.64 -3.53Q63.43 -5.52 63.3 -7.63H62.19Q60.88 -4.09 57.88 -1.61Q54.87 0.87 50.47 0.87ZM54.25 -5.58Q56.61 -5.58 59.02 -7.19Q61.44 -8.8 62.68 -11.84L62.62 -15.93Q60.76 -15.13 58.56 -14.76Q56.36 -14.38 54.34 -13.98Q52.33 -13.58 51.06 -12.65Q49.79 -11.72 49.79 -9.73Q49.79 -7.81 51.03 -6.7Q52.27 -5.58 54.25 -5.58ZM78.74 0V-19.72V-32.55H86.06L85.99 -22.82H87.23Q89.59 -33.42 98.64 -33.42Q104.28 -33.42 107.23 -29.45Q110.17 -25.48 110.17 -16.99V0H101.18V-16Q101.18 -21.2 99.66 -23.59Q98.15 -25.98 95.23 -25.98Q92.75 -25.98 91.08 -24.46Q89.4 -22.94 88.57 -20.4Q87.73 -17.86 87.67 -14.76V0ZM129.33 0.87Q125.18 0.87 122.14 -1.24Q119.1 -3.35 117.43 -7.19Q115.75 -11.04 115.75 -16.31Q115.75 -21.27 117.24 -25.11Q118.73 -28.95 121.64 -31.12Q124.56 -33.29 128.9 -33.29Q133.67 -33.29 136.21 -30.66Q138.76 -28.02 140 -23.25H141.42Q140.8 -26.16 140.37 -28.98Q139.93 -31.81 139.93 -33.79V-44.33H148.86V-16V0H141.42V-9.42H140.18Q138.07 0.87 129.33 0.87ZM132.31 -6.45Q134.97 -6.45 136.65 -7.94Q138.32 -9.42 139.13 -11.59Q139.93 -13.76 139.93 -15.69V-16.86Q139.93 -18.85 139.03 -20.99Q138.14 -23.13 136.43 -24.61Q134.73 -26.1 132.18 -26.1Q128.84 -26.1 126.98 -23.37Q125.12 -20.65 125.12 -16.31Q125.12 -11.84 127.07 -9.14Q129.02 -6.45 132.31 -6.45ZM167.77 0.87Q156.3 0.87 156.3 -14.82V-32.55H165.23V-15.93Q165.23 -6.51 171 -6.51Q173.29 -6.51 174.87 -8.03Q176.45 -9.55 177.29 -12.15Q178.13 -14.76 178.19 -17.98V-32.55H187.12V-13.27V0H179.92L179.86 -10.17H178.75Q177.38 -4.34 174.81 -1.74Q172.24 0.87 167.77 0.87ZM194.93 0V-15.75V-32.55H202.31L202.37 -21.45H203.55Q204.23 -27.59 206.68 -30.44Q209.13 -33.29 214.02 -33.29Q214.58 -33.29 215.23 -33.26Q215.88 -33.23 216.75 -33.05L216.38 -23.56Q215.45 -23.99 214.33 -24.18Q213.22 -24.37 212.35 -24.37Q208.69 -24.37 206.62 -21.92Q204.54 -19.47 203.92 -15V0Z';

/// Logo NANDUR: tunas di atas setengah lingkar tahun.
/// [progress] 0..1 untuk animasi pembuka: cincin melebar dulu, batang naik, daun membuka.
class NandurMark extends StatelessWidget {
  const NandurMark({super.key, this.size = 96, this.progress = 1, this.onDark = false});
  final double size;
  final double progress;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Logo NANDUR',
        image: true,
        child: CustomPaint(size: Size.square(size), painter: _MarkPainter(progress, onDark)),
      );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.t, this.onDark);
  final double t;
  final bool onDark;

  static double _seg(double t, double a, double b) =>
      Curves.easeOutCubic.transform(((t - a) / (b - a)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..color = onDark ? const Color(0xFF7DBE9C) : C.daun500;
    final ink = onDark ? C.putih : C.daun900;
    for (var i = 0; i < 3; i++) {
      final k = _seg(t, i * 0.14, 0.3 + i * 0.14);
      if (k <= 0) continue;
      // Setengah lingkaran bawah, tumbuh dari titik terbawah ke dua sisi.
      canvas.drawArc(Rect.fromCircle(center: const Offset(50, 54), radius: _ringRadii[i]),
          math.pi / 2 - k * math.pi / 2, k * math.pi, false, ring);
    }
    final stem = _seg(t, 0.5, 0.68);
    if (stem > 0) {
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..strokeCap = StrokeCap.round
        ..color = ink;
      canvas.drawLine(const Offset(50, 54), Offset(50, 54 - 7 * stem), p);
    }
    void leaf(String d, Offset base, Color color, double k) {
      if (k <= 0) return;
      canvas.save();
      canvas.translate(base.dx, base.dy);
      canvas.scale(k);
      canvas.translate(-base.dx, -base.dy);
      canvas.drawPath(svgPath(d), Paint()..color = color);
      canvas.restore();
    }

    leaf(_leafPutih, const Offset(50, 50), ink, _seg(t, 0.62, 0.92));
    leaf(_leafKunyit, const Offset(50, 44), C.kunyit, _seg(t, 0.7, 1));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.t != t || old.onDark != onDark;
}

/// Tulisan "nandur" dari logo resmi.
class NandurWordmark extends StatelessWidget {
  const NandurWordmark({super.key, this.height = 40, this.color = C.putih});
  final double height;
  final Color color;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'NANDUR',
        image: true,
        child: CustomPaint(size: Size(height * 4.6, height), painter: _WordPainter(color)),
      );
}

class _WordPainter extends CustomPainter {
  _WordPainter(this.color);
  final Color color;
  static final Path _path = svgPath(_wordmark);
  static final Rect _box = _path.getBounds();

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width / _box.width, size.height / _box.height);
    canvas.translate((size.width - _box.width * s) / 2, (size.height - _box.height * s) / 2);
    canvas.scale(s);
    canvas.translate(-_box.left, -_box.top);
    canvas.drawPath(_path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_WordPainter old) => old.color != color;
}

// ---------- Lingkar Tahun: penanda kemajuan ----------

const ringStages = ['Dana', 'Tanam', 'Tumbuh', 'Panen', 'Hasil'];

/// Berapa cincin sudah penuh dan seberapa jauh cincin yang sedang berjalan.
(int, double) ringProgress(String status, int progressPct) => switch (status) {
      'PENDING_PAYMENT' => (0, 0.3),
      'FUNDED' => (1, 0.15),
      'PLANTING' => (1, 0.55),
      'GROWING' => (2, (progressPct / 100).clamp(0.12, 0.95)),
      'HARVESTED' => (4, 0.5),
      'COMPLETED' => (5, 0),
      _ => (0, 0),
    };

String ringSemantics(int filled, double partial) {
  final parts = <String>[];
  for (var i = 0; i < ringStages.length; i++) {
    final s = i < filled ? 'selesai' : (i == filled && partial > 0 ? 'sedang berjalan' : 'belum');
    parts.add('${ringStages[i]} $s');
  }
  return 'Kemajuan, ${parts.join(', ')}';
}

/// Lima cincin, satu per tahap. Yang selesai terisi hijau, yang berjalan
/// terisi sebagian warna kunyit, sisanya garis tipis.
class GrowthRings extends StatelessWidget {
  const GrowthRings({super.key, required this.filled, this.partial = 0.55, this.size = 200});
  final int filled;
  final double partial;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
        label: ringSemantics(filled, partial),
        image: true,
        child: CustomPaint(size: Size.square(size), painter: _RingsPainter(filled, partial)),
      );
}

class _RingsPainter extends CustomPainter {
  _RingsPainter(this.filled, this.partial);
  final int filled;
  final double partial;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 100);
    for (var i = 0; i < 5; i++) {
      final r = 9.0 + i * 9;
      // Sedikit tak beraturan seperti kayu asli.
      final pts = <Offset>[];
      for (var k = 0; k <= 72; k++) {
        final a = 2 * math.pi * k / 72 - math.pi / 2;
        final rr = r + r * (0.022 * math.sin(3 * a + i * 0.5) + 0.01 * math.sin(5 * a + i));
        pts.add(Offset(50 + rr * math.cos(a), 50 + rr * math.sin(a)));
      }
      Paint stroke(Color c, double w) => Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round
        ..color = c
        ..strokeWidth = w;
      if (i < filled) {
        canvas.drawPath(Path()..addPolygon(pts, true), stroke(C.daun500, 5));
      } else {
        canvas.drawPath(Path()..addPolygon(pts, true), stroke(const Color(0xFF8FA398), 1.6));
        if (i == filled && partial > 0) {
          final part = pts.sublist(0, (72 * partial).floor() + 1);
          canvas.drawPath(Path()..addPolygon(part, false), stroke(C.kunyit, 5));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_RingsPainter old) => old.filled != filled || old.partial != partial;
}

// ---------- Gambar pengganti bila foto belum ada ----------

enum ArtKind { tree, land, produce }

/// Ilustrasi NANDUR (cincin, daun, kontur lahan) untuk tempat foto yang kosong.
class PlaceholderArt extends StatelessWidget {
  const PlaceholderArt({super.key, required this.kind, required this.label});
  final ArtKind kind;
  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        image: true,
        child: ColoredBox(
          color: C.daun100,
          child: CustomPaint(painter: _ArtPainter(kind), child: const SizedBox.expand()),
        ),
      );
}

class _ArtPainter extends CustomPainter {
  _ArtPainter(this.kind);
  final ArtKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / 100;
    canvas.translate((size.width - 100 * s) / 2, (size.height - 100 * s) / 2);
    canvas.scale(s);
    Paint line(Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = c;
    final fill = Paint()..color = C.daun700;
    final gold = Paint()..color = C.kunyit;
    void halfRings(Offset c, List<double> radii) {
      for (final r in radii) {
        canvas.drawArc(Rect.fromCircle(center: c, radius: r), 0, math.pi, false, line(C.daun500));
      }
    }

    switch (kind) {
      case ArtKind.tree:
        halfRings(const Offset(50, 68), const [10, 19]);
        canvas.drawLine(const Offset(50, 68), const Offset(50, 46), line(C.daun700));
        canvas.drawPath(svgPath('M50 48C50 34 58 26 72 26C72 40 64 48 50 48Z'), gold);
        canvas.drawPath(svgPath('M50 56C50 44 43 37 30 37C30 49 37 56 50 56Z'), fill);
      case ArtKind.land:
        for (var i = 0; i < 4; i++) {
          final y = 42.0 + i * 12;
          final p = Path()
            ..moveTo(14, y + 6)
            ..cubicTo(30, y - 8, 42, y + 10, 56, y)
            ..cubicTo(68, y - 8, 78, y + 4, 86, y - 2);
          canvas.drawPath(p, line(i == 0 ? C.jati : C.daun500));
        }
        canvas.drawPath(svgPath('M50 34C50 24 56 18 66 18C66 28 60 34 50 34Z'), gold);
      case ArtKind.produce:
        halfRings(const Offset(50, 52), const [12, 22, 32]);
        canvas.drawLine(const Offset(18, 52), const Offset(82, 52), line(C.daun700));
        canvas.drawPath(svgPath('M50 46C50 34 57 27 69 27C69 39 62 46 50 46Z'), gold);
        canvas.drawPath(svgPath('M50 46C50 37 45 31 35 31C35 41 40 46 50 46Z'), fill);
    }
  }

  @override
  bool shouldRepaint(_ArtPainter old) => old.kind != kind;
}
