import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Tata letak tablet (docs/DESAIN.md, "Tablet"). Semua ambang memakai lebar yang tersedia,
/// bukan jenis perangkat, jadi layar terbagi dan layar lipat ikut benar.

/// Mulai lebar ini navigasi pindah ke samping.
const double railWidth = 720;

/// Mulai lebar ini navigasi samping menampilkan ikon dan label bersebelahan.
const double wideRailWidth = 1000;

/// Lebar isi untuk formulir dan bacaan: baris teks tidak terlalu panjang.
const double maxContentWidth = 720;

/// Lebar isi untuk daftar kartu dan halaman dua panel.
const double maxWideWidth = 1120;

/// Huruf yang diperbesar butuh kolom yang lebih lebar.
double _textScale(BuildContext context) => math.max(1, MediaQuery.textScalerOf(context).scale(16) / 16);

/// Daftar yang menjadi beberapa kolom bila lebarnya cukup. Di HP tetap satu kolom.
/// Kartu sebaris sama tinggi.
class AdaptiveGrid extends StatelessWidget {
  /// Kartu lepas: berjarak, paling banyak tiga kolom.
  const AdaptiveGrid({super.key, required this.children, this.gap = 12})
      : minWidth = 300,
        maxColumns = 3,
        columnGap = 12,
        rows = false;

  /// Baris bergaris bawah di dalam lembar kaca: rapat, paling banyak dua kolom.
  const AdaptiveGrid.rows({super.key, required this.children})
      : minWidth = 320,
        maxColumns = 2,
        columnGap = 32,
        gap = 0,
        rows = true;

  final List<Widget> children;
  final double minWidth, gap, columnGap;
  final int maxColumns;
  final bool rows;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final min = minWidth * _textScale(context);
        var n = ((box.maxWidth + columnGap) / (min + columnGap)).floor().clamp(1, maxColumns);
        if (rows) n = math.min(n, math.max(1, children.length)); // satu baris saja: selebar lembar
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i += n)
            Padding(
              padding: EdgeInsets.only(top: gap),
              child: n == 1
                  ? children[i]
                  : IntrinsicHeight(
                      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        for (var j = i; j < i + n; j++) ...[
                          if (j > i) SizedBox(width: columnGap),
                          Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
                        ],
                      ]),
                    ),
            ),
        ]);
      });
}

/// Dua panel berdampingan bila lebarnya cukup, bertumpuk bila tidak.
/// Susunan widget-nya sama di kedua bentuk, jadi isian dan data tidak hilang saat layar diputar.
class TwoPane extends StatelessWidget {
  const TwoPane({super.key, required this.first, required this.second, this.gap = 16, this.minWidth = 600});
  final List<Widget> first, second;

  /// Jarak antarpanel saat bertumpuk.
  final double gap;

  /// Lebar tersedia paling kecil untuk berdampingan. Naikkan bila barisnya padat.
  final double minWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final side = box.maxWidth >= minWidth * _textScale(context);
        Widget pane(List<Widget> children) => Flexible(
              flex: side ? 1 : 0,
              fit: side ? FlexFit.tight : FlexFit.loose,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: children),
            );
        return Flex(
          direction: side ? Axis.horizontal : Axis.vertical,
          mainAxisSize: side ? MainAxisSize.max : MainAxisSize.min,
          crossAxisAlignment: side ? CrossAxisAlignment.start : CrossAxisAlignment.stretch,
          children: [pane(first), SizedBox(width: side ? 32 : 0, height: side ? 0 : gap), pane(second)],
        );
      });
}
