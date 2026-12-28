import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../core/labels.dart';
import '../core/models.dart';
import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'farmer.dart' show RadioTile;

/// Kalimat kabar dari sebuah laporan petani.
String reportHeadline(Report r) {
  if (r.notes.trim().isNotEmpty) return r.notes.trim();
  final parts = <String>['${activityNoun(r.activity)} selesai.'];
  if (r.heightCm != null) parts.add('Tinggi ${num1(r.heightCm!)} cm.');
  if (r.condition != null) parts.add('Kondisi ${conditionLabel(r.condition).toLowerCase()}.');
  return parts.join(' ');
}

String reportFootnote(Report r) => '${reportStatusLabel(r.status)}, ${agoLabel(r.occurredAt ?? r.createdAt)}';

/// Tab Pohon saya: cincin kemajuan dan kabar terbaru dari petani.
class MyTreesTab extends StatefulWidget {
  const MyTreesTab({super.key, required this.onPlant});
  final VoidCallback onPlant;
  @override
  State<MyTreesTab> createState() => _MyTreesTabState();
}

class _MyTreesTabState extends State<MyTreesTab> {
  List<Investment>? _list;
  Object? _error;
  int? _invested; // total ditanamkan, dari server

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final api = AppScope.of(context).api;
      final page = await api.list('/investments');
      if (!mounted) return;
      // Ringkasan dana hanya pelengkap: bila gagal, daftar pohon tetap tampil.
      api.get('/me/portfolio').then((p) {
        if (mounted && p is Map && p['totalInvested'] is num) setState(() => _invested = (p['totalInvested'] as num).round());
      }).catchError((Object _) {});
      setState(() {
        _list = page.items.map(Investment.new).where((i) => i.status != 'CANCELLED').toList();
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _list;
    if (list == null) {
      return AppPage(children: [
        Semantics(header: true, child: const Text('Pohon saya', style: T.h1)),
        if (_error == null)
          const Padding(padding: EdgeInsets.only(top: 48), child: Center(child: CircularProgressIndicator(semanticsLabel: 'Sedang memuat')))
        else ...[
          const SizedBox(height: 32),
          const Icon(Icons.cloud_off_outlined, color: C.jati, size: 36),
          const SizedBox(height: 12),
          Text(errorMessage(_error!), style: T.body, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SecondaryButton('Coba lagi', icon: Icons.refresh, onPressed: () {
            setState(() => _error = null);
            _load();
          }),
        ],
      ]);
    }
    if (list.isEmpty) {
      return AppPage(
        bottom: PrimaryButton('Mulai tanam', icon: Icons.add, onPressed: widget.onPlant),
        padBottom: false,
        onRefresh: _load,
        children: [
          Semantics(header: true, child: const Text('Pohon saya', style: T.h1)),
          const EmptyState('Anda belum punya pohon. Pilih paket tanam, Cultivator Online yang menanam dan merawatnya.'),
        ],
      );
    }
    if (list.length == 1) return InvestmentView(investment: list.first, onChanged: _load);
    final active = list.where((i) => const {'FUNDED', 'PLANTING', 'GROWING', 'HARVESTED'}.contains(i.status)).toList();
    final trees = active.fold<int>(0, (n, i) => n + i.treeCount);
    return AppPage(
      onRefresh: _load,
      padBottom: false,
      sheet: false,
      children: [
        Semantics(header: true, child: const Text('Pohon saya', style: T.h1)),
        const SizedBox(height: 12),
        MergeSemantics(
          child: Glass(
            kind: GlassKind.dark,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (_invested != null) ...[
                Text('Total ditanamkan', style: T.body.copyWith(color: C.putih)),
                // Angka uang tidak pernah terpotong di tengah: mengecil bila huruf diperbesar.
                FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(rupiah(_invested!), style: T.big.copyWith(fontSize: 32, color: C.putih))),
              ],
              Text('$trees pohon aktif di ${active.length} kebun',
                  style: (_invested == null ? T.h2 : T.body).copyWith(color: C.putih)),
            ]),
          ),
        ),
        for (final i in list)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Panel(
              onTap: () async {
                await Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => InvestmentView(investment: i, onChanged: _load, standalone: true)));
                _load();
              },
              child: Row(children: [
                () {
                  final (f, p) = ringProgress(i.status, i.progressPct);
                  return GrowthRings(filled: f, partial: p, size: 64);
                }(),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(i.displayName, style: T.title),
                    Text('${i.treeCount} pohon', style: T.muted),
                    const SizedBox(height: 4),
                    StatusBadge(investmentStatusLabel(i.status), tone: i.status == 'PENDING_PAYMENT' ? Tone.attention : Tone.neutral),
                  ]),
                ),
                const Icon(Icons.chevron_right, color: C.lumut),
              ]),
            ),
          ),
      ],
    );
  }
}

/// Satu kebun milik penanam: cincin besar, status, kabar terbaru.
class InvestmentView extends StatelessWidget {
  const InvestmentView({super.key, required this.investment, required this.onChanged, this.standalone = false});
  final Investment investment;
  final Future<void> Function() onChanged;
  final bool standalone;

  @override
  Widget build(BuildContext context) {
    final i = investment;
    final api = AppScope.of(context).api;
    final (filled, partial) = ringProgress(i.status, i.progressPct);
    final pending = i.status == 'PENDING_PAYMENT';
    void push(Widget w) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => w));
    return AppPage(
      showBack: standalone,
      topLabel: standalone ? 'Pohon saya' : null,
      onRefresh: onChanged,
      padBottom: standalone,
      bottom: pending
          ? PrimaryButton('Lanjutkan pembayaran', onPressed: () async {
              final nav = Navigator.of(context);
              await nav.push(MaterialPageRoute(builder: (_) => PayScreen(investment: i)));
              await onChanged();
              if (standalone && nav.mounted) nav.pop();
            })
          : PrimaryButton('Lihat semua kabar', onPressed: () => push(ReportFeedScreen(investment: i))),
      children: [
        Semantics(header: true, child: Text(i.displayName, style: T.h1)),
        const SizedBox(height: 16),
        Center(child: GrowthRings(filled: filled, partial: partial, size: 220)),
        const SizedBox(height: 12),
        Text(investmentStatusLabel(i.status), style: T.h2, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(investmentStageHint(i.status), style: T.muted, textAlign: TextAlign.center),
        const SizedBox(height: 16),
        if (!pending)
          Loader<List<Report>>(
            key: ValueKey('kabar${i.id}'),
            padding: const EdgeInsets.only(top: 8),
            load: () async => (await api.list('/investments/${i.id}/reports', pageSize: 5)).items.map(Report.new).toList(),
            builder: (context, reports, _) {
              if (reports.isEmpty) {
                return const Panel(
                    child: Text('Belum ada kabar dari Cultivator Online. Kabar pertama muncul setelah pohon ditanam.', style: T.muted));
              }
              final r = reports.first;
              return Panel(
                onTap: () => push(ReportFeedScreen(investment: i)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Kabar terbaru dari Cultivator Online', style: T.label),
                  const SizedBox(height: 6),
                  Text(reportHeadline(r), style: T.body, maxLines: 4, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 6),
                  Text(reportFootnote(r), style: T.small),
                ]),
              );
            },
          ),
        const SizedBox(height: 8),
        if (!pending)
          ListRow(
            icon: Icons.map_outlined,
            title: 'Peta pohon',
            subtitle: '${i.treeCount} pohon ${i.package.species.name}',
            trailing: const Icon(Icons.chevron_right, color: C.lumut),
            onTap: () => push(TreeMapScreen(investment: i)),
          ),
        InfoRow('Dana titipan', rupiah(i.escrowBalance)),
        InfoRow('Bagi hasil Anda', '${i.shareInvestorPct}%'),
      ],
    );
  }
}

class ReportFeedScreen extends StatelessWidget {
  const ReportFeedScreen({super.key, required this.investment});
  final Investment investment;

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    return AppPage(
      showBack: true,
      topLabel: 'Kabar dari Cultivator Online',
      children: [
        Semantics(header: true, child: Text(investment.displayName, style: T.h1)),
        Loader<List<Report>>(
          load: () async => (await api.list('/investments/${investment.id}/reports')).items.map(Report.new).toList(),
          builder: (context, list, _) {
            if (list.isEmpty) return const EmptyState('Belum ada kabar dari Cultivator Online.');
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final r in list)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Panel(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      AspectRatio(
                        aspectRatio: 16 / 9,
                        child: Photo(
                            url: r.photos.isEmpty ? null : r.photos.first.url,
                            kind: ArtKind.tree,
                            label: 'Foto ${activityNoun(r.activity).toLowerCase()}'),
                      ),
                      const SizedBox(height: 10),
                      Text('${activityNoun(r.activity)}, ${dateLabel(r.occurredAt)}', style: T.title),
                      Text(reportHeadline(r), style: T.body),
                      if (r.heightCm != null || r.diameterCm != null)
                        Text(
                            [
                              if (r.heightCm != null) 'Tinggi ${num1(r.heightCm!)} cm',
                              if (r.diameterCm != null) 'diameter batang ${num1(r.diameterCm!)} cm',
                            ].join(', '),
                            style: T.muted.copyWith(fontFeatures: tabular)),
                      const SizedBox(height: 6),
                      StatusBadge(reportStatusLabel(r.status), tone: r.status == 'APPROVED' ? Tone.good : Tone.neutral),
                      if (r.recommendation != null)
                        Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text('Saran pengelola: ${r.recommendation}', style: T.muted)),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

/// Peta sederhana letak pohon dari koordinat GPS, tanpa mengunduh peta.
class TreeMapScreen extends StatelessWidget {
  const TreeMapScreen({super.key, required this.investment});
  final Investment investment;

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    return AppPage(
      showBack: true,
      topLabel: 'Peta pohon',
      children: [
        Semantics(header: true, child: Text(investment.displayName, style: T.h1)),
        Loader<List<Tree>>(
          load: () async => (await api.list('/investments/${investment.id}/trees')).items.map(Tree.new).toList(),
          builder: (context, trees, _) {
            if (trees.isEmpty) return const EmptyState('Pohon muncul di sini setelah pembayaran diterima.');
            final placed = trees.where((t) => t.lat != null && t.lng != null).toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const SizedBox(height: 12),
              if (placed.isEmpty)
                const Notice('Cultivator Online belum menandai letak pohon. Peta muncul setelah pohon ditanam dan ditandai.',
                    icon: Icons.location_off_outlined)
              else ...[
                AspectRatio(
                  aspectRatio: 1.2,
                  child: Semantics(
                    label: 'Peta letak ${placed.length} pohon di ${investment.package.land.name}',
                    image: true,
                    child: Container(
                      decoration: BoxDecoration(
                          color: C.putih, border: Border.all(color: C.garis), borderRadius: BorderRadius.circular(12)),
                      child: CustomPaint(painter: _MapPainter(placed)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                const Wrap(spacing: 16, runSpacing: 4, children: [
                  _Legend(C.daun500, 'Hidup'),
                  _Legend(C.kunyit, 'Sakit'),
                  _Legend(C.bahaya, 'Mati'),
                  _Legend(C.lumut, 'Belum ditanam atau sudah dipanen'),
                ]),
                if (placed.length < trees.length)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text('${trees.length - placed.length} pohon belum ditandai letaknya.', style: T.muted),
                  ),
              ],
              const SizedBox(height: 16),
              for (final t in trees)
                ListRow(
                  leading: SizedBox(
                      width: 56,
                      height: 56,
                      child: Photo(url: t.latestPhotoUrl, kind: ArtKind.tree, label: 'Foto ${t.displayName}', radius: 6)),
                  title: t.displayName,
                  subtitle: [
                    treeStatusLabel(t.status),
                    if (t.latestHeightCm != null) 'tinggi ${num1(t.latestHeightCm!)} cm',
                  ].join(', '),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

Color _treeColor(String status) => switch (status) {
      'ALIVE' => C.daun500,
      'SICK' => C.kunyit,
      'DEAD' => C.bahaya,
      _ => C.lumut,
    };

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.text);
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Flexible(child: Text(text, style: T.small)),
      ]);
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.trees);
  final List<Tree> trees;

  @override
  void paint(Canvas canvas, Size size) {
    const pad = 28.0;
    final lats = trees.map((t) => t.lat!), lngs = trees.map((t) => t.lng!);
    final minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
    final minLng = lngs.reduce(math.min), maxLng = lngs.reduce(math.max);
    // Skala sama untuk kedua arah supaya bentuk kebun tidak gepeng.
    final k = math.cos((minLat + maxLat) / 2 * math.pi / 180);
    final w = math.max((maxLng - minLng) * k, 1e-6), h = math.max(maxLat - minLat, 1e-6);
    final s = math.min((size.width - 2 * pad) / w, (size.height - 2 * pad) / h);
    final ox = (size.width - w * s) / 2, oy = (size.height - h * s) / 2;
    final contour = Paint()
      ..style = PaintingStyle.stroke
      ..color = C.daun100
      ..strokeWidth = 2;
    for (var i = 1; i <= 3; i++) {
      final y = size.height * i / 4;
      canvas.drawPath(
          Path()
            ..moveTo(0, y)
            ..cubicTo(size.width * .3, y - 18, size.width * .6, y + 18, size.width, y - 6),
          contour);
    }
    final r = trees.length > 40 ? 5.0 : 8.0;
    for (final t in trees) {
      final p = Offset(ox + (t.lng! - minLng) * k * s, oy + (maxLat - t.lat!) * s);
      canvas.drawCircle(p, r, Paint()..color = _treeColor(t.status));
      canvas.drawCircle(
          p,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..color = C.putih
            ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(_MapPainter old) => old.trees != trees;
}

// ---------- Tanam ----------

/// Tab Tanam: pilih paket.
class PlantTab extends StatefulWidget {
  const PlantTab({super.key, required this.onPlanted});
  final VoidCallback onPlanted;
  @override
  State<PlantTab> createState() => _PlantTabState();
}

class _PlantTabState extends State<PlantTab> {
  final _loader = GlobalKey<LoaderState<List<Package>>>();

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    return AppPage(
      onRefresh: () async => _loader.currentState?.reload(),
      padBottom: false,
      sheet: false,
      children: [
        Semantics(header: true, child: const Text('Tanam pohon', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Pilih paket. Cultivator Online menanam dan merawat, Anda memantau dari sini.', style: T.body),
        Loader<List<Package>>(
          key: _loader,
          load: () async =>
              (await api.list('/packages')).items.map(Package.new).where((p) => p.availableSlots > 0).toList(),
          builder: (context, list, _) {
            if (list.isEmpty) {
              return const EmptyState('Belum ada paket tanam yang dibuka. Coba lihat lagi nanti.', art: ArtKind.land);
            }
            return Column(children: [
              for (final p in list)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Panel(
                    padding: const EdgeInsets.all(12),
                    onTap: () async {
                      final done = await Navigator.of(context)
                          .push<bool>(MaterialPageRoute(builder: (_) => PlantFlow(package: p)));
                      if (done == true) widget.onPlanted();
                    },
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(
                          width: 76,
                          height: 76,
                          child: Photo(url: p.species.imageUrl, kind: ArtKind.tree, label: 'Foto ${p.species.name}', radius: 12)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.displayName, style: T.title),
                          Text('${rupiah(p.pricePerTree)} per pohon', style: T.strong.copyWith(fontFeatures: tabular)),
                          Text('Sisa ${p.availableSlots} pohon${p.land.place.isEmpty ? '' : ', ${p.land.place}'}', style: T.muted),
                        ]),
                      ),
                    ]),
                  ),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

/// Alur Tanam: paket > jumlah pohon > periksa biaya dan setuju > bayar (simulasi).
class PlantFlow extends StatefulWidget {
  const PlantFlow({super.key, required this.package});
  final Package package;
  @override
  State<PlantFlow> createState() => _PlantFlowState();
}

class _PlantFlowState extends State<PlantFlow> {
  int _step = 0;
  late int _count = widget.package.minTrees;
  late String _spacing = widget.package.spacingOptions.isEmpty ? '3x3' : widget.package.spacingOptions.first;
  String _fert = 'STANDAR', _care = 'DASAR', _harvest = 'SEKALIGUS';
  bool _options = false, _agree = false, _busy = false;
  Quote? _quote;
  String? _error;

  Package get p => widget.package;
  int get _max => math.max(p.availableSlots, p.minTrees);

  Map<String, dynamic> get _body => {
        'packageId': p.id,
        'treeCount': _count,
        'spacing': _spacing,
        'fertilizerPlan': _fert,
        'carePlan': _care,
        'harvestMethod': _harvest,
      };

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  /// Harga selalu dihitung server.
  Future<void> _getQuote() => _run(() async {
        final q = await AppScope.of(context).api.post('/investments/quote', body: _body);
        if (!mounted) return;
        setState(() {
          _quote = Quote(Map<String, dynamic>.from(q as Map));
          _agree = false;
          _step = 2;
        });
      });

  Future<void> _order() async {
    if (!_agree) {
      setState(() => _error = 'Centang persetujuan di atas dulu untuk melanjutkan.');
      return;
    }
    await _run(() async {
      final nav = Navigator.of(context);
      final j = await AppScope.of(context).api.post('/investments', body: {..._body, 'agree': true});
      if (!nav.mounted) return;
      final paid = await nav.push<bool>(MaterialPageRoute(
          builder: (_) => PayScreen(investment: Investment(Map<String, dynamic>.from(j as Map)))));
      if (nav.mounted) nav.pop(paid ?? true);
    });
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _step--;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final (label, children, bottom) = switch (_step) {
      0 => _package(),
      1 => _countStep(),
      _ => _cost(),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppPage(
          showBack: true,
          onBack: _back,
          topLabel: label,
          scrollKey: ValueKey('langkah$_step'),
          bottom: bottom,
          children: children),
    );
  }

  (String, List<Widget>, Widget) _package() => (
        'Langkah 1 dari 3',
        [
          AspectRatio(
              aspectRatio: 16 / 9, child: Photo(url: p.species.imageUrl, kind: ArtKind.tree, label: 'Foto ${p.species.name}')),
          const SizedBox(height: 16),
          Semantics(header: true, child: Text(p.displayName, style: T.h1)),
          if (p.description.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(p.description, style: T.body)),
          InfoRow('Harga', '${rupiah(p.pricePerTree)} per pohon'),
          InfoRow('Bagi hasil Anda', '${p.shareInvestorPct}%'),
          if (p.species.harvestYearsMin > 0)
            InfoRow('Perkiraan panen', '${p.species.harvestYearsMin} sampai ${p.species.harvestYearsMax} tahun'),
          if (p.land.place.isNotEmpty) InfoRow('Lokasi', p.land.place),
          if (p.farmerName.isNotEmpty) InfoRow('Cultivator Online', p.farmerName),
          InfoRow('Sisa', '${p.availableSlots} pohon'),
        ],
        PrimaryButton('Pilih paket ini', onPressed: () => setState(() => _step = 1)),
      );

  Widget _stepper(IconData icon, String tip, VoidCallback? onTap) => IconButton.outlined(
        onPressed: onTap,
        icon: Icon(icon),
        tooltip: tip,
        iconSize: 28,
        constraints: const BoxConstraints(minWidth: 56, minHeight: 56),
        style: IconButton.styleFrom(
            foregroundColor: C.daun700,
            side: const BorderSide(color: C.daun700),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6))),
      );

  (String, List<Widget>, Widget) _countStep() => (
        'Langkah 2 dari 3',
        [
          Semantics(header: true, child: const Text('Berapa pohon?', style: T.h1)),
          const SizedBox(height: 4),
          Text('Paling sedikit ${p.minTrees}, paling banyak $_max pohon.', style: T.muted),
          const SizedBox(height: 24),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            _stepper(Icons.remove, 'Kurangi satu pohon', _count > p.minTrees ? () => setState(() => _count--) : null),
            Expanded(
              child: Semantics(
                label: '$_count pohon',
                liveRegion: true,
                child: ExcludeSemantics(child: Text('$_count', style: T.big, textAlign: TextAlign.center)),
              ),
            ),
            _stepper(Icons.add, 'Tambah satu pohon', _count < _max ? () => setState(() => _count++) : null),
          ]),
          const SizedBox(height: 12),
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (final n in [5, 10, 25])
              if (_count + n <= _max) TextButton(onPressed: () => setState(() => _count += n), child: Text('Tambah $n')),
          ]),
          const SizedBox(height: 12),
          Text('${rupiah(p.pricePerTree)} per pohon. Total pasti dihitung di langkah berikutnya.',
              style: T.muted, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          if (!_options)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: () => setState(() => _options = true),
                  child: const Text('Ubah jarak tanam, pupuk, dan perawatan')),
            )
          else ...[
            const Text('Semua sudah diisi nilai anjuran. Ubah hanya bila perlu.', style: T.muted),
            if (p.spacingOptions.length > 1) ...[
              const FieldLabel('Jarak tanam (meter)'),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final s in p.spacingOptions.take(6))
                  RadioTile(
                      label: s.replaceAll('x', ' x '),
                      selected: _spacing == s,
                      compact: true,
                      onTap: () => setState(() => _spacing = s)),
              ]),
            ],
            const FieldLabel('Pupuk'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in const ['HEMAT', 'STANDAR', 'INTENSIF'])
                RadioTile(
                    label: fertilizerPlanLabel(s), selected: _fert == s, compact: true, onTap: () => setState(() => _fert = s)),
            ]),
            const FieldLabel('Perawatan'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in const ['DASAR', 'LENGKAP'])
                RadioTile(label: carePlanLabel(s), selected: _care == s, compact: true, onTap: () => setState(() => _care = s)),
            ]),
            const FieldLabel('Cara panen'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final s in const ['SEKALIGUS', 'BERTAHAP'])
                RadioTile(
                    label: harvestMethodLabel(s),
                    selected: _harvest == s,
                    compact: true,
                    onTap: () => setState(() => _harvest = s)),
            ]),
          ],
          ErrorText(_error),
        ],
        PrimaryButton('Periksa biaya', busy: _busy, onPressed: _getQuote),
      );

  (String, List<Widget>, Widget) _cost() {
    final q = _quote!;
    return (
      '${p.species.name}, ${q.treeCount} pohon',
      [
        const SizedBox(height: 8),
        const Text('Total yang Anda bayar', style: T.muted),
        Semantics(header: true, child: Text(rupiah(q.total), style: T.big)),
        const SizedBox(height: 8),
        InfoRow('${q.treeCount} pohon x ${rupiah(q.unitPrice)}', rupiah(q.subtotal)),
        InfoRow('Biaya pengelolaan', rupiah(q.managementFee)),
        InfoRow('Bagi hasil Anda', '${p.shareInvestorPct}%'),
        if (q.projectionHigh > 0)
          InfoRow('Perkiraan hasil Anda', '${rupiah(q.projectionLow)} sampai ${rupiah(q.projectionHigh)}'),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
              onPressed: () => setState(() {
                    _step = 1;
                    _options = true;
                    _error = null;
                  }),
              child: const Text('Ubah jarak tanam, pupuk, dan perawatan')),
        ),
        Panel(
          borderColor: C.jati,
          child: Text(
              q.disclaimer.isEmpty
                  ? 'Hasil panen tidak dijamin. Cuaca, hama, dan harga pasar dapat mengurangi hasil Anda.'
                  : q.disclaimer,
              style: T.body),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _agree,
          onChanged: (v) => setState(() {
            _agree = v ?? false;
            _error = null;
          }),
          title: const Text('Saya sudah membaca dan menyetujui perjanjian bagi hasil.', style: T.body),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
        ),
        ErrorText(_error),
      ],
      PrimaryButton('Setuju dan lanjut bayar', busy: _busy, onPressed: _order),
    );
  }
}

/// Pembayaran. Di tahap ini selalu simulasi.
class PayScreen extends StatefulWidget {
  const PayScreen({super.key, required this.investment});
  final Investment investment;
  @override
  State<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends State<PayScreen> {
  bool _busy = false, _paid = false;
  String? _error;

  Future<void> _pay() async {
    final i = widget.investment;
    final ok = await confirm(context,
        title: 'Bayar ${rupiah(i.total)}?',
        body: 'Ini simulasi, tidak ada uang yang berpindah. Setelah ini Cultivator Online mendapat tugas menanam.',
        yes: 'Ya, bayar');
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.post('/investments/${i.id}/pay-simulated');
      if (mounted) setState(() => _paid = true);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _cancel() async {
    final i = widget.investment;
    final ok = await confirm(context,
        title: 'Batalkan pesanan?',
        body: 'Pesanan ${i.shortName} dibatalkan dan pohonnya dilepas untuk penanam lain.',
        yes: 'Ya, batalkan');
    if (!ok || !mounted) return;
    try {
      await AppScope.of(context).api.post('/investments/${i.id}/cancel');
      if (!mounted) return;
      toast(context, 'Pesanan dibatalkan.');
      Navigator.of(context).pop(false);
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.investment;
    if (_paid) {
      return PopScope(
        canPop: false,
        child: AppPage(
          bottom: PrimaryButton('Lihat pohon saya', onPressed: () => Navigator.of(context).pop(true)),
          children: [
            const SizedBox(height: 24),
            const Center(child: GrowthRings(filled: 1, partial: 0.15, size: 180)),
            const SizedBox(height: 16),
            Semantics(
                header: true,
                liveRegion: true,
                child: const Text('Pembayaran diterima', style: T.h1, textAlign: TextAlign.center)),
            const SizedBox(height: 8),
            Text('${i.shortName}. Cultivator Online akan mulai menanam, dan kabar pertama muncul di Pohon saya.',
                style: T.muted, textAlign: TextAlign.center),
          ],
        ),
      );
    }
    return AppPage(
      showBack: true,
      topLabel: i.shortName,
      bottom: PrimaryButton('Bayar sekarang (simulasi)', busy: _busy, onPressed: _pay),
      children: [
        const SizedBox(height: 8),
        const Text('Yang harus dibayar', style: T.muted),
        Semantics(header: true, child: Text(rupiah(i.total), style: T.big)),
        const SizedBox(height: 16),
        const Notice('Simulasi, tidak ada uang yang berpindah. Pembayaran sungguhan belum dibuka.',
            icon: Icons.info_outline, iconColor: C.jati),
        const SizedBox(height: 12),
        const Text(
            'Dana Anda dicatat sebagai dana titipan dan dicairkan ke Cultivator Online bertahap, hanya setelah laporannya disetujui.',
            style: T.body),
        ErrorText(_error),
        Align(alignment: Alignment.centerLeft, child: TextButton(onPressed: _cancel, child: const Text('Batalkan pesanan'))),
      ],
    );
  }
}
