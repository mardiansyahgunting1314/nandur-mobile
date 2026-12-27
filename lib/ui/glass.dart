import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Desain "Kaca" (docs/DESAIN.md): kebun terlihat dari balik kaca rumah semai.

/// Latar "Kebun pagi". [full] untuk masuk, daftar, lupa kata sandi; [calm] untuk layar kerja.
enum Garden { full, calm }

enum GlassKind {
  /// Putih 72%: kartu.
  thin,

  /// Putih 90%: formulir, alur laporan, dialog, panel masuk.
  thick,

  /// Daun-900 78%: navigasi dan kartu ringkasan.
  dark,
}

const _skyTop = Color(0xFFCFE6DA);
const _skyBottom = Color(0xFFF6EFD6);
const _sun = Color(0xFFF2C35A);
const _hillFar = Color(0xFF9CCBB2);
const _treeDark = Color(0xFF174B37);

/// Versi tenang: gambar yang sama, diselimuti kabut pagi.
Color _mist(Color c) => Color.lerp(const Color(0xFFE6EEDD), c, 0.28)!;

/// Latar diam di belakang semua layar. Digambar sekali (RepaintBoundary), tidak ikut bergulir.
class KebunPagi extends StatelessWidget {
  const KebunPagi({super.key, this.kind = Garden.calm, required this.child});
  final Garden kind;
  final Widget child;

  /// Semua warna yang bisa muncul di latar ini. Uji kontras memakai daftar ini
  /// untuk mencari latar terburuk di balik kaca.
  static List<Color> palette(Garden kind) {
    const base = [_sun, _hillFar, C.daun500, C.daun700, _treeDark, C.jati];
    return [_skyTop, _skyBottom, for (final c in base) kind == Garden.calm ? _mist(c) : c];
  }

  static KebunPagi? maybeOf(BuildContext context) => context.findAncestorWidgetOfExactType<KebunPagi>();

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        RepaintBoundary(child: ExcludeSemantics(child: CustomPaint(painter: _GardenPainter(kind)))),
        child,
      ]);
}

class _GardenPainter extends CustomPainter {
  _GardenPainter(this.kind);
  final Garden kind;

  Color _c(Color c) => kind == Garden.calm ? _mist(c) : c;

  /// Tinggi punggung bukit di posisi x (0..1), sebagai bagian dari tinggi layar.
  static double _ridge(double x, double base, double amp, double phase) =>
      base - amp * (0.6 * math.sin((x * 1.6 + phase) * math.pi) + 0.4 * math.sin((x * 3.1 + phase * 2) * math.pi));

  void _hill(Canvas canvas, Size s, double base, double amp, double phase, Color color) {
    final p = Path()..moveTo(0, s.height);
    for (var i = 0; i <= 48; i++) {
      final x = i / 48;
      p.lineTo(x * s.width, _ridge(x, base, amp, phase) * s.height);
    }
    p
      ..lineTo(s.width, s.height)
      ..close();
    canvas.drawPath(p, Paint()..color = _c(color));
  }

  /// Pohon berpijak di punggung bukit: pangkal batang sedikit masuk ke tanah.
  void _tree(Canvas canvas, Size s, double x, double scale, double base, double amp, double phase) {
    final k = scale * s.shortestSide / 390;
    final ground = _ridge(x, base, amp, phase) * s.height + 3 * k;
    final cx = x * s.width, top = ground - 46 * k;
    canvas.drawRect(Rect.fromLTWH(cx - 3 * k, top, 6 * k, 46 * k), Paint()..color = _c(C.jati));
    canvas.drawCircle(Offset(cx, top - 14 * k), 30 * k, Paint()..color = _c(C.daun700));
    canvas.drawCircle(Offset(cx - 20 * k, top + 2 * k), 20 * k, Paint()..color = _c(C.daun500));
    canvas.drawCircle(Offset(cx + 21 * k, top + 2 * k), 19 * k, Paint()..color = _c(_treeDark));
  }

  @override
  void paint(Canvas canvas, Size s) {
    final all = Offset.zero & s;
    canvas.drawRect(
        all,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [_skyTop, _skyBottom])
              .createShader(all));
    // Matahari kunyit yang lembut di kanan atas.
    final sunAt = Offset(s.width * 0.8, s.height * 0.2), r = s.shortestSide * 0.42;
    final sun = _c(_sun);
    canvas.drawCircle(
        sunAt,
        r,
        Paint()
          ..shader = RadialGradient(colors: [sun, sun.withValues(alpha: 0.6), sun.withValues(alpha: 0)], stops: const [0, 0.35, 1])
              .createShader(Rect.fromCircle(center: sunAt, radius: r)));
    _hill(canvas, s, 0.60, 0.035, 0.2, _hillFar);
    const mid = (0.71, 0.03, 1.1);
    _hill(canvas, s, mid.$1, mid.$2, mid.$3, C.daun500);
    // Layar kerja: tanpa pohon, supaya tidak ada bentuk di balik kartu dan teks.
    if (kind == Garden.full) {
      for (final (x, k) in const [(0.09, 1.3), (0.22, 0.9), (0.80, 1.2), (0.94, 1.5), (0.62, 0.8)]) {
        _tree(canvas, s, x, k, mid.$1, mid.$2, mid.$3);
      }
    }
    _hill(canvas, s, 0.86, 0.025, 0.7, C.daun700);
  }

  @override
  bool shouldRepaint(_GardenPainter old) => old.kind != kind;
}

/// Tanda bahwa isi berada di dalam lembar kaca, supaya kotak di dalamnya
/// tidak menjadi kaca di atas kaca.
class InSheet extends InheritedWidget {
  const InSheet({super.key, required super.child});
  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<InSheet>() != null;
  @override
  bool updateShouldNotify(InSheet old) => false;
}

const glassShadow = BoxShadow(color: Color(0x2412372A), offset: Offset(0, 12), blurRadius: 32);

/// Permukaan kaca. Buram sungguhan ([blur]) hanya untuk navigasi, dialog, dan panel masuk.
/// Bila pengguna memilih kontras tinggi, kaca menjadi padat.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    this.kind = GlassKind.thin,
    this.blur = false,
    this.radius = 22,
    this.padding,
    this.shadow = true,
    this.borderColor,
    required this.child,
  });
  final GlassKind kind;
  final bool blur;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final bool shadow;
  final Color? borderColor;
  final Widget child;

  static bool solid(BuildContext context) => MediaQuery.highContrastOf(context);

  static Color fill(BuildContext context, GlassKind kind) {
    final dark = kind == GlassKind.dark;
    if (solid(context)) return dark ? C.daun900 : C.putih;
    return switch (kind) {
      GlassKind.thin => const Color(0xB8FFFFFF),
      GlassKind.thick => const Color(0xE6FFFFFF),
      GlassKind.dark => const Color(0xC712372A),
    };
  }

  @override
  Widget build(BuildContext context) {
    final r = BorderRadius.circular(radius);
    final dark = kind == GlassKind.dark;
    final solid = Glass.solid(context);
    final edge = borderColor ?? (solid ? (dark ? C.daun900 : C.lumut) : (dark ? const Color(0x29FFFFFF) : const Color(0xB3FFFFFF)));
    Widget surface = DecoratedBox(
      decoration: BoxDecoration(color: fill(context, kind), borderRadius: r, border: Border.all(color: edge, width: borderColor == C.daun700 ? 2 : 1)),
      child: CustomPaint(
        foregroundPainter: solid || dark ? null : _Sheen(radius),
        child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
      ),
    );
    if (blur && !solid) {
      surface = ClipRRect(
        borderRadius: r,
        child: BackdropFilter(filter: ImageFilter.blur(sigmaX: kind == GlassKind.thick ? 24 : 20, sigmaY: kind == GlassKind.thick ? 24 : 20), child: surface),
      );
    }
    if (!shadow) return surface;
    return DecoratedBox(decoration: BoxDecoration(borderRadius: r, boxShadow: const [glassShadow]), child: surface);
  }
}

/// Garis dalam terang di sisi atas kaca.
class _Sheen extends CustomPainter {
  _Sheen(this.radius);
  final double radius;

  @override
  void paint(Canvas canvas, Size s) {
    final rr = RRect.fromRectAndRadius((Offset.zero & s).deflate(1.5), Radius.circular(math.max(0, radius - 1.5)));
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, s.width, math.min(s.height, radius)));
    canvas.drawRRect(
        rr,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xCCFFFFFF));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Sheen old) => old.radius != radius;
}
