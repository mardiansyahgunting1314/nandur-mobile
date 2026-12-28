import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/cached.dart';
import '../core/labels.dart';
import '../core/models.dart';
import '../core/report_queue.dart';
import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'market.dart';
import 'more.dart';
import 'report_flow.dart';

class _TasksData {
  _TasksData(this.tasks, this.investments, this.stale);
  final List<FarmTask> tasks;
  final Map<String, Investment> investments;
  final bool stale;
}

/// Tab Tugas: tugas yang menunggu dan satu tombol besar "Buat laporan".
class TasksTab extends StatefulWidget {
  const TasksTab({super.key});
  @override
  State<TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends State<TasksTab> {
  final _loader = GlobalKey<LoaderState<_TasksData>>();
  ReportQueue? _queue;
  int _sentSeen = 0;

  int _sentCount(ReportQueue q) => q.items.where((r) => r.state == LocalState.sent).length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_queue == null) {
      _queue = AppScope.of(context).queue..addListener(_onQueue);
      _sentSeen = _sentCount(_queue!);
    }
  }

  @override
  void dispose() {
    _queue?.removeListener(_onQueue);
    super.dispose();
  }

  void _onQueue() {
    if (!mounted) return;
    final n = _sentCount(_queue!);
    if (n != _sentSeen) {
      _sentSeen = n;
      _loader.currentState?.reload(); // laporan baru terkirim: tugas ikut diperbarui
    }
    setState(() {});
  }

  Future<_TasksData> _load() async {
    final s = AppScope.of(context);
    final t = await fetchListCached(s.api, s.queue.store, '/tasks', query: {'status': 'TODO'});
    final i = await fetchListCached(s.api, s.queue.store, '/investments');
    final tasks = t.items.map(FarmTask.new).where((e) => e.status != 'DONE').toList()
      ..sort((a, b) => (a.dueDate ?? DateTime(2100)).compareTo(b.dueDate ?? DateTime(2100)));
    return _TasksData(tasks, {for (final e in i.items.map(Investment.new)) e.id: e}, t.stale || i.stale);
  }

  Future<void> _open({FarmTask? task, Investment? inv, LocalReport? draft, Investment? measureMore}) async {
    final result = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => ReportFlow(task: task, taskInvestment: inv, draft: draft, measureMore: measureMore)));
    if (!mounted) return;
    final sample = measureMore ?? (task?.activity == 'PENGUKURAN' ? inv : null);
    if (result == 'sent' && sample != null) {
      final more = await confirm(context,
          title: 'Ukuran pohon tersimpan',
          body: '${AppScope.of(context).api.offline ? '' : 'Dikirim sekarang bila ada sinyal. '}Mau mengukur pohon contoh berikutnya di kebun ini?',
          yes: 'Ukur pohon lain',
          no: 'Selesai');
      if (more && mounted) await _open(measureMore: sample);
    } else if (result == 'sent') {
      toast(context, AppScope.of(context).api.offline ? 'Laporan tersimpan.' : 'Laporan tersimpan. Dikirim sekarang bila ada sinyal.');
    } else if (result == 'draft') {
      toast(context, 'Draf tersimpan di HP. Lanjutkan kapan saja dari Laporan saya.');
    }
  }

  void _openReports() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyReportsScreen()));

  @override
  Widget build(BuildContext context) {
    final q = _queue!;
    final waiting = q.waiting.length, drafts = q.drafts.length, failed = q.failed.length;
    return AppPage(
      onRefresh: () async => _loader.currentState?.reload(),
      wide: true,
      bottom: PrimaryButton('Buat laporan', icon: Icons.photo_camera_outlined, onPressed: () => _open()),
      padBottom: false,
      children: [
        Loader<_TasksData>(
          key: _loader,
          load: _load,
          builder: (context, d, _) {
            // Tugas yang laporannya sudah dibuat di HP tidak ditawarkan lagi.
            final open = d.tasks.where((t) => q.forTask(t.id) == null).toList();
            final lands = {for (final i in d.investments.values) i.package.land.name}..remove('');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(open.isEmpty ? 'Tidak ada tugas' : '${open.length} tugas menunggu', style: T.h1),
                ),
                const SizedBox(height: 4),
                Text(lands.isEmpty ? 'Tugas dari pengelola muncul di sini.' : (lands.length == 1 ? lands.first : '${lands.length} kebun'),
                    style: T.muted),
                const SizedBox(height: 16),
                if (d.stale)
                  const Padding(
                    padding: EdgeInsets.only(bottom: 12),
                    child: Notice('Tidak ada sinyal. Ini daftar tugas terakhir yang tersimpan di HP.',
                        icon: Icons.cloud_off_outlined),
                  ),
                if (waiting > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Notice('$waiting laporan tersimpan di HP, menunggu sinyal', onTap: _openReports),
                  ),
                if (failed > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Notice('$failed laporan perlu diperiksa lagi sebelum bisa dikirim',
                        icon: Icons.error_outline, iconColor: C.bahaya, onTap: _openReports),
                  ),
                if (drafts > 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Notice('$drafts draf laporan belum selesai', icon: Icons.edit_note, onTap: _openReports),
                  ),
                if (open.isEmpty)
                  const EmptyState('Semua tugas sudah dikerjakan. Anda tetap bisa membuat laporan kapan saja.')
                else
                  const Divider(),
                AdaptiveGrid.rows(children: [
                  for (final t in open)
                    () {
                      final (due, late) = dueLabel(t.dueDate);
                      final inv = d.investments[t.investmentId];
                      return ListRow(
                        icon: activityIcon(t.activity),
                        title: t.title,
                        subtitle: inv?.shortName ?? activityNoun(t.activity),
                        trailing: StatusBadge(due, tone: late ? Tone.attention : Tone.neutral),
                        onTap: () => _open(task: t, inv: inv),
                      );
                    }(),
                ]),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: _openReports, child: const Text('Lihat laporan saya')),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// Kata sederhana untuk keadaan laporan di HP.
(String, Tone) localStateLabel(LocalReport r) => switch (r.state) {
      LocalState.draft => ('Draf, belum dikirim', Tone.neutral),
      LocalState.queued => ('Tersimpan di HP, menunggu sinyal', Tone.attention),
      LocalState.failed => ('Belum diterima, perlu diperbaiki', Tone.bad),
      LocalState.sent => ('Terkirim', Tone.good),
    };

/// Laporan saya: yang masih di HP (draf, antrean) dan yang sudah di server.
class MyReportsScreen extends StatefulWidget {
  const MyReportsScreen({super.key});
  @override
  State<MyReportsScreen> createState() => _MyReportsScreenState();
}

class _MyReportsScreenState extends State<MyReportsScreen> {
  final _loader = GlobalKey<LoaderState<List<Report>>>();
  ReportQueue? _queue;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _queue ??= AppScope.of(context).queue..addListener(_changed);
  }

  @override
  void dispose() {
    _queue?.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  Future<void> _edit(LocalReport r) async {
    if (r.state == LocalState.failed) await _queue!.reopen(r);
    if (!mounted) return;
    await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => ReportFlow(draft: r)));
    _loader.currentState?.reload();
  }

  Future<void> _delete(LocalReport r) async {
    final q = _queue!;
    await q.remove(r);
    if (!mounted) return;
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m
        .showSnackBar(SnackBar(
          content: const Text('Draf dihapus.'),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Urungkan', onPressed: () => q.restore(r)),
        ))
        .closed
        .then((_) => q.purge(r));
  }

  Future<void> _revise(Report s) async {
    final existing = _queue!.items.where((r) => r.serverId == s.id && r.state != LocalState.sent).firstOrNull;
    await _edit(existing ??
        LocalReport.revisionOf(s, investmentName: 'Kebun', treeName: s.treeId == null ? 'Semua pohon' : 'Satu pohon'));
  }

  @override
  Widget build(BuildContext context) {
    final q = _queue!;
    final s = AppScope.of(context);
    final local = q.items.where((r) => r.state != LocalState.sent).toList();
    final sentIds = {for (final r in q.items) if (r.state == LocalState.sent) r.clientId};
    return AppPage(
      showBack: true,
      topLabel: 'Laporan saya',
      onRefresh: () async {
        await q.syncNow(force: true);
        await _loader.currentState?.reload();
      },
      bottom: q.waiting.isEmpty
          ? null
          : PrimaryButton('Kirim sekarang', busy: q.syncing, icon: Icons.cloud_upload_outlined, onPressed: () async {
              await q.syncNow(force: true);
              if (!context.mounted) return;
              toast(context, q.waiting.isEmpty ? 'Semua laporan terkirim.' : 'Belum ada sinyal. Laporan tetap aman di HP dan dicoba lagi otomatis.');
              _loader.currentState?.reload();
            }),
      children: [
        if (local.isNotEmpty) ...[
          const Text('Masih di HP ini', style: T.h2),
          const SizedBox(height: 4),
          for (final r in local)
            () {
              final (label, tone) = localStateLabel(r);
              return Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.garis))),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${r.activity.isEmpty ? 'Laporan' : activityLabel(r.activity)}, ${r.treeName.isEmpty ? r.investmentName : r.treeName}',
                      style: T.title),
                  const SizedBox(height: 4),
                  StatusBadge(label, tone: tone),
                  if (r.state == LocalState.failed && r.lastError != null)
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text(r.lastError!, style: T.body)),
                  if (r.state == LocalState.queued && r.lastError != null)
                    Padding(padding: const EdgeInsets.only(top: 6), child: Text('${r.lastError} Akan dicoba lagi otomatis.', style: T.muted)),
                  if (r.state != LocalState.queued)
                    Wrap(spacing: 8, children: [
                      TextButton(onPressed: () => _edit(r), child: Text(r.state == LocalState.draft ? 'Lanjutkan' : 'Perbaiki')),
                      TextButton(onPressed: () => _delete(r), child: const Text('Hapus')),
                    ]),
                ]),
              );
            }(),
          const SizedBox(height: 24),
        ],
        const Text('Sudah dikirim', style: T.h2),
        Loader<List<Report>>(
          key: _loader,
          load: () async => (await s.api.list('/reports')).items.map(Report.new).toList(),
          builder: (context, list, _) {
            if (list.isEmpty && sentIds.isEmpty) {
              return const EmptyState('Belum ada laporan terkirim. Laporan Anda muncul di sini setelah dikirim.');
            }
            return Column(children: [
              for (final r in list)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.garis))),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${activityLabel(r.activity)}, ${dateLabel(r.occurredAt)}', style: T.title),
                        const SizedBox(height: 4),
                        StatusBadge(reportStatusLabel(r.status),
                            tone: r.status == 'NEEDS_REVISION' ? Tone.attention : (r.status == 'APPROVED' ? Tone.good : Tone.neutral)),
                        if (r.reviewNote != null)
                          Padding(padding: const EdgeInsets.only(top: 6), child: Text('Catatan pemeriksa: ${r.reviewNote}', style: T.body)),
                        if (r.status == 'NEEDS_REVISION')
                          TextButton(onPressed: () => _revise(r), child: const Text('Perbaiki laporan ini')),
                      ]),
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

// ---------- Kebun: panen, jual, pesanan pembeli ----------

class _KebunData {
  _KebunData(this.harvests, this.investments, this.orders);
  final List<Harvest> harvests;
  final List<Investment> investments;
  final List<Order> orders;
}

/// Tab Kebun: panen yang dicatat, menjualnya di Pasar, dan pesanan pembeli.
class KebunTab extends StatefulWidget {
  const KebunTab({super.key});
  @override
  State<KebunTab> createState() => _KebunTabState();
}

class _KebunTabState extends State<KebunTab> {
  final _loader = GlobalKey<LoaderState<_KebunData>>();
  List<Investment>? _packages; // kebun yang bisa dicatat panennya; null selama memuat

  Future<_KebunData> _load() async {
    final api = AppScope.of(context).api;
    final h = await api.list('/harvests');
    final i = await api.list('/investments');
    final o = await api.list('/orders');
    final investments = i.items.map(Investment.new).toList();
    final packages = <String, Investment>{
      for (final x in investments)
        if (const {'GROWING', 'HARVESTED', 'PLANTING'}.contains(x.status)) x.package.id: x,
    };
    if (mounted) setState(() => _packages = packages.values.toList());
    return _KebunData(h.items.map(Harvest.new).toList(), investments, o.items.map(Order.new).toList());
  }

  Future<void> _push(Widget w) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => w));
    if (ok == true) _loader.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      onRefresh: () async => _loader.currentState?.reload(),
      wide: true,
      padBottom: false,
      bottom: PrimaryButton('Catat panen',
          icon: Icons.add,
          onPressed: (_packages ?? const []).isEmpty ? null : () => _push(HarvestForm(packages: _packages!))),
      children: [
        Loader<_KebunData>(
          key: _loader,
          load: _load,
          builder: (context, d, reload) {
            final incoming = d.orders.where((o) => o.status == 'PENDING' || o.status == 'CONFIRMED').toList();
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Semantics(header: true, child: const Text('Kebun', style: T.h1)),
              const SizedBox(height: 4),
              const Text('Catat panen, jual di Pasar, dan layani pesanan pembeli.', style: T.muted),
              const SizedBox(height: 20),
              TwoPane(gap: 24, minWidth: 800, first: [
                if (incoming.isNotEmpty) ...[
                  const Text('Pesanan pembeli', style: T.h2),
                  for (final o in incoming) OrderRow(order: o, seller: true, onChanged: reload),
                  const SizedBox(height: 24),
                ],
                const Text('Panen', style: T.h2),
                if (d.harvests.isEmpty)
                  const EmptyState('Belum ada panen yang dicatat. Catat panen supaya bisa dijual di Pasar.', art: ArtKind.produce),
                for (final h in d.harvests)
                  ListRow(
                    icon: Icons.shopping_basket_outlined,
                    title: '${num1(h.quantity)} ${h.unit} ${productTypeLabel(h.productType).toLowerCase()}',
                    subtitle: '${h.packageTitle}, ${dateLabel(h.harvestedAt)}',
                    trailing: h.listingId != null
                        ? const StatusBadge('Dijual di Pasar', tone: Tone.good)
                        : TextButton(onPressed: () => _push(SellForm(harvest: h)), child: const Text('Jual')),
                  ),
                if (_packages != null && _packages!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text('Panen bisa dicatat setelah ada kebun yang sudah ditanam.', style: T.muted),
                  ),
              ], second: [
                const Text('Lainnya', style: T.h2),
                ListRow(
                    icon: Icons.landscape_outlined,
                    title: 'Lahan saya',
                    subtitle: 'Ajukan lahan baru untuk ditanami',
                    trailing: const Icon(Icons.chevron_right, color: C.lumut),
                    onTap: () => _push(const LandsScreen())),
                ListRow(
                    icon: Icons.campaign_outlined,
                    title: 'Permintaan pembeli',
                    subtitle: 'Lihat apa yang sedang dicari',
                    trailing: const Icon(Icons.chevron_right, color: C.lumut),
                    onTap: () => _push(const DemandsScreen())),
              ]),
            ]);
          },
        ),
      ],
    );
  }
}

List<TextInputFormatter> get digitsOnly => [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(9)];
List<TextInputFormatter> get decimalOnly =>
    [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(8)];

class HarvestForm extends StatefulWidget {
  const HarvestForm({super.key, required this.packages});
  final List<Investment> packages;
  @override
  State<HarvestForm> createState() => _HarvestFormState();
}

class _HarvestFormState extends State<HarvestForm> {
  late String _packageId = widget.packages.first.package.id;
  String _type = 'BUAH';
  final _qty = TextEditingController();
  final _unit = TextEditingController(text: 'kg');
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    final q = parseNum(_qty.text);
    if (q == null || q <= 0) {
      setState(() => _error = 'Isi jumlah panen dengan angka lebih dari 0, misalnya 120.');
      return;
    }
    if (_unit.text.trim().isEmpty) {
      setState(() => _error = 'Isi satuannya, misalnya kg atau batang.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.post('/harvests', body: {
        'packageId': _packageId,
        'productType': _type,
        'quantity': q,
        'unit': _unit.text.trim(),
        'harvestedAt': DateTime.now().toUtc().toIso8601String(),
        'notes': '',
      });
      if (!mounted) return;
      toast(context, 'Panen tercatat. Sekarang bisa dijual di Pasar.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      showBack: true,
      topLabel: 'Catat panen',
      bottom: PrimaryButton('Simpan panen', busy: _busy, onPressed: _submit),
      children: [
        Semantics(header: true, child: const Text('Apa yang dipanen hari ini?', style: T.h1)),
        if (widget.packages.length > 1) ...[
          const FieldLabel('Dari kebun'),
          for (final i in widget.packages)
            RadioTile(label: i.displayName, selected: _packageId == i.package.id, onTap: () => setState(() => _packageId = i.package.id)),
        ] else
          Padding(padding: const EdgeInsets.only(top: 8), child: Text(widget.packages.first.displayName, style: T.muted)),
        const FieldLabel('Jenis hasil'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in const ['BUAH', 'KAYU', 'LAIN'])
            RadioTile(label: productTypeLabel(t), selected: _type == t, compact: true, onTap: () {
              setState(() {
                _type = t;
                if (_unit.text == 'kg' && t == 'KAYU') _unit.text = 'batang';
                if (_unit.text == 'batang' && t != 'KAYU') _unit.text = 'kg';
              });
            }),
        ]),
        const FieldLabel('Jumlah'),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            flex: 3,
            child: Semantics(
              label: 'Jumlah panen',
              child: TextField(
                  controller: _qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: decimalOnly,
                  style: T.h2.copyWith(fontFeatures: tabular)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: Semantics(label: 'Satuan', child: TextField(controller: _unit, decoration: const InputDecoration(helperText: 'Satuan'))),
          ),
        ]),
        ErrorText(_error),
      ],
    );
  }
}

/// Pilihan tunggal dengan sasaran sentuh besar.
class RadioTile extends StatelessWidget {
  const RadioTile({super.key, required this.label, required this.selected, required this.onTap, this.compact = false, this.subtitle});
  final String label;
  final String? subtitle;
  final bool selected;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: T.title),
      if (subtitle != null) Text(subtitle!, style: T.muted),
    ]);
    return Padding(
      padding: EdgeInsets.only(bottom: compact ? 0 : 8),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: selected,
        button: true,
        child: Panel(
          color: selected ? C.daun100 : C.putih,
          borderColor: selected ? C.daun700 : C.garis,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          onTap: onTap,
          child: Row(mainAxisSize: compact ? MainAxisSize.min : MainAxisSize.max, children: [
            Icon(selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: selected ? C.daun700 : C.lumut, size: 22),
            const SizedBox(width: 8),
            compact ? text : Expanded(child: text),
          ]),
        ),
      ),
    );
  }
}

class SellForm extends StatefulWidget {
  const SellForm({super.key, required this.harvest});
  final Harvest harvest;
  @override
  State<SellForm> createState() => _SellFormState();
}

class _SellFormState extends State<SellForm> {
  late final _title = TextEditingController(
      text: '${productTypeLabel(widget.harvest.productType)} ${widget.harvest.packageTitle}'.trim());
  final _price = TextEditingController();
  final _ship = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    final h = widget.harvest;
    final price = int.tryParse(_price.text) ?? 0;
    if (_title.text.trim().isEmpty) {
      setState(() => _error = 'Isi nama barang yang dijual.');
      return;
    }
    if (price <= 0) {
      setState(() => _error = 'Isi harga per ${h.unit} dalam rupiah, misalnya 25000.');
      return;
    }
    final ok = await confirm(context,
        title: 'Jual di Pasar?',
        body: '${num1(h.quantity)} ${h.unit} dengan harga ${rupiah(price)} per ${h.unit}. Pembeli bisa langsung memesan.',
        yes: 'Ya, jual');
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.post('/listings',
          body: {'harvestId': h.id, 'title': _title.text.trim(), 'pricePerUnit': price, 'shippingNote': _ship.text.trim()});
      if (!mounted) return;
      toast(context, 'Hasil panen sudah tampil di Pasar.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorMessage(e);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final h = widget.harvest;
    return AppPage(
      showBack: true,
      topLabel: 'Jual di Pasar',
      bottom: PrimaryButton('Jual di Pasar', busy: _busy, onPressed: _submit),
      children: [
        Semantics(header: true, child: Text('Jual ${num1(h.quantity)} ${h.unit}', style: T.h1)),
        const FieldLabel('Nama barang'),
        Semantics(label: 'Nama barang', child: TextField(controller: _title, textCapitalization: TextCapitalization.sentences)),
        FieldLabel('Harga per ${h.unit}'),
        Semantics(
          label: 'Harga per ${h.unit}, dalam rupiah',
          child: TextField(
              controller: _price,
              keyboardType: TextInputType.number,
              inputFormatters: digitsOnly,
              style: T.h2.copyWith(fontFeatures: tabular),
              decoration: const InputDecoration(prefixText: 'Rp ')),
        ),
        const FieldLabel('Cara kirim'),
        Semantics(
          label: 'Cara kirim',
          child: TextField(
              controller: _ship,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(helperText: 'Contoh: diambil di kebun, atau diantar sampai kecamatan.')),
        ),
        ErrorText(_error),
      ],
    );
  }
}
