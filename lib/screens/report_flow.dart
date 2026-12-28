import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/cached.dart';
import '../core/device.dart';
import '../core/labels.dart';
import '../core/models.dart';
import '../core/report_queue.dart';
import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

IconData activityIcon(String a) => switch (a) {
      'PENANAMAN' => Icons.eco_outlined,
      'PEMUPUKAN' => Icons.water_drop_outlined,
      'PERAWATAN' => Icons.spa_outlined,
      'PENGENDALIAN_HAMA' => Icons.bug_report_outlined,
      'PENGUKURAN' => Icons.straighten,
      'PANEN' => Icons.shopping_basket_outlined,
      _ => Icons.assignment_outlined,
    };

/// Buat laporan: satu pertanyaan per layar.
/// 1) Pohon mana? 2) Apa yang dikerjakan? 3) Foto 4) Ukuran dan kondisi 5) Periksa dan kirim.
/// Dari tugas, langkah 1 dan 2 sudah terisi. Setiap isian langsung tersimpan sebagai draf di HP.
class ReportFlow extends StatefulWidget {
  const ReportFlow({super.key, this.task, this.taskInvestment, this.draft, this.measureMore});
  final FarmTask? task;
  final Investment? taskInvestment;
  final LocalReport? draft;

  /// Ukur pohon contoh berikutnya di kebun yang sama (tanpa memilih kebun dan kegiatan lagi).
  final Investment? measureMore;

  @override
  State<ReportFlow> createState() => _ReportFlowState();
}

class _ReportFlowState extends State<ReportFlow> {
  late LocalReport r;
  late int _minStep;
  ReportQueue? _queue;
  final _height = TextEditingController();
  final _diameter = TextEditingController();
  final _inputName = TextEditingController();
  final _inputDose = TextEditingController();
  final _notes = TextEditingController();
  final Map<String, Uint8List> _thumbs = {};
  String? _error;
  String? _photoError;
  String? _locNote;
  bool _busy = false;
  bool _showAllTrees = false;
  bool _showMore = false;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    if (widget.draft != null) {
      r = widget.draft!;
      _minStep = r.isRevision || (r.taskId != null && !_sample) ? 2 : 0;
    } else {
      r = LocalReport(clientId: newClientId(), createdAt: DateTime.now());
      if (t != null) {
        final inv = widget.taskInvestment;
        r
          ..taskId = t.id
          ..taskTitle = t.title
          ..investmentId = t.investmentId
          ..investmentName = inv?.shortName ?? 'Kebun'
          ..treeName = inv == null ? 'Semua pohon' : 'Semua ${inv.treeCount} pohon ${inv.package.species.name}'
          ..activity = t.activity
          ..step = 2;
        _minStep = 2;
        // Tugas mengukur: satu laporan untuk satu pohon contoh. Laporan ukuran
        // tanpa pohon akan dianggap server berlaku untuk semua pohon di kebun.
        if (_sample) {
          r
            ..treeName = ''
            ..step = 0;
          _minStep = 0;
        }
      } else if (widget.measureMore != null) {
        final inv = widget.measureMore!;
        r
          ..investmentId = inv.id
          ..investmentName = inv.shortName
          ..activity = 'PENGUKURAN';
        _minStep = 0;
      } else {
        _minStep = 0;
      }
    }
    if (r.heightCm != null) _height.text = num1(r.heightCm!);
    if (r.diameterCm != null) _diameter.text = num1(r.diameterCm!);
    _inputName.text = r.inputName;
    _inputDose.text = r.inputDose;
    _notes.text = r.notes;
    _showMore = r.notes.isNotEmpty || r.hasFlower || r.hasFruit;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_queue == null) {
      _queue = AppScope.of(context).queue;
      _loadThumbs();
    }
  }

  @override
  void dispose() {
    for (final c in [_height, _diameter, _inputName, _inputDose, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadThumbs() async {
    for (final p in r.photos) {
      if (p.blob != null && !_thumbs.containsKey(p.blob)) {
        final b = await _queue!.photoBytes(p);
        if (b != null) _thumbs[p.blob!] = b;
      }
    }
    if (mounted) setState(() {});
  }

  bool get _hasContent => r.photos.isNotEmpty || (widget.task == null && r.investmentId.isNotEmpty) || r.isRevision;

  /// Simpan draf ke HP. Dipanggil setiap ada perubahan.
  Future<void> _save() async {
    if (_hasContent || _queue!.byId(r.clientId) != null) await _queue!.save(r);
  }

  /// Mengukur: wajib memilih satu pohon.
  bool get _sample => r.activity == 'PENGUKURAN';

  /// Kegiatan sudah ditentukan (dari tugas atau "ukur pohon lain"): langkah 2 dilewati.
  bool get _activityFixed => r.taskId != null || widget.measureMore != null;

  void _go(int step) {
    setState(() {
      r.step = step;
      _error = null;
    });
    _save();
  }

  void _back() {
    FocusScope.of(context).unfocus();
    if (r.step > _minStep) {
      _go(r.step == 2 && _activityFixed ? 0 : r.step - 1);
    } else {
      Navigator.of(context).pop(_queue!.byId(r.clientId) != null && r.state == LocalState.draft ? 'draft' : null);
    }
  }

  // ---------- Langkah 3: foto ----------

  Future<void> _photo({required bool camera, bool replace = false}) async {
    final device = AppScope.of(context).device;
    setState(() => _photoError = null);
    try {
      final p = camera ? await device.takePhoto() : await device.pickPhoto();
      if (p == null) return; // dibatalkan pengguna
      if (replace && r.photos.isNotEmpty) await _queue!.removePhoto(r, r.photos.last);
      final lp = await _queue!.addPhoto(r, p.bytes, ext: p.ext);
      _thumbs[lp.blob!] = p.bytes;
      if (mounted) setState(() {});
      if (r.lat == null) _locate();
    } on DeviceDenied catch (e) {
      if (mounted) setState(() => _photoError = e.message);
    }
  }

  /// Lokasi diminta saat foto pertama diambil. Bila ditolak, laporan tetap bisa dikirim.
  Future<void> _locate() async {
    final device = AppScope.of(context).device;
    try {
      final (lat, lng) = await device.currentLocation();
      r
        ..lat = lat
        ..lng = lng;
      _locNote = null;
      await _save();
    } on DeviceDenied catch (e) {
      _locNote = e.message;
    }
    if (mounted) setState(() {});
  }

  // ---------- Langkah 4: ukuran dan kondisi ----------

  bool get _measures => r.activity == 'PENGUKURAN';
  bool get _usesInput => r.activity == 'PEMUPUKAN' || r.activity == 'PENGENDALIAN_HAMA';

  void _readFields() {
    r
      ..heightCm = _measures ? parseNum(_height.text) : null
      ..diameterCm = _measures ? parseNum(_diameter.text) : null
      ..inputName = _usesInput ? _inputName.text : ''
      ..inputDose = _usesInput ? _inputDose.text : ''
      ..notes = _notes.text;
  }

  Future<void> _checkMeasures() async {
    FocusScope.of(context).unfocus();
    _readFields();
    String? err;
    final odd = <String>[];
    if (_measures) {
      final h = r.heightCm, d = r.diameterCm;
      if (_height.text.trim().isEmpty) {
        err = 'Tinggi pohon belum diisi. Ukur dari tanah sampai pucuk, dalam cm.';
      } else if (h == null || h <= 0) {
        err = 'Tinggi pohon harus angka lebih dari 0, misalnya 325.';
      } else if (_diameter.text.trim().isNotEmpty && (d == null || d <= 0)) {
        err = 'Diameter batang harus angka lebih dari 0, misalnya 8,2. Kosongkan bila tidak diukur.';
      } else {
        if (h > 6000) odd.add('Tinggi ${num1(h)} cm berarti lebih dari 60 meter.');
        if (r.lastHeightCm != null && h < r.lastHeightCm!) {
          odd.add('Tinggi ${num1(h)} cm lebih pendek dari ukuran lalu (${num1(r.lastHeightCm!)} cm).');
        }
        if (d != null && d > 300) odd.add('Diameter ${num1(d)} cm berarti batangnya lebih dari 3 meter.');
        if (d != null && d > h) odd.add('Diameter batang lebih besar daripada tinggi pohon.');
      }
    }
    err ??= r.condition == null ? 'Pilih kondisi pohon: Baik, Cukup, atau Buruk.' : null;
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    if (odd.isNotEmpty) {
      final ok = await confirm(context,
          title: 'Angkanya sudah benar?', body: odd.join('\n'), yes: 'Ya, sudah benar', no: 'Ubah angka');
      if (!ok || !mounted) return;
    }
    r.occurredAt ??= DateTime.now();
    _go(4);
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    _readFields();
    await _queue!.submit(r);
    if (mounted) Navigator.of(context).pop('sent');
  }

  // ---------- Tampilan ----------

  @override
  Widget build(BuildContext context) {
    final step = r.step.clamp(0, 4);
    final (title, children, bottom) = switch (step) {
      0 => _stepTree(),
      1 => _stepActivity(),
      2 => _stepPhoto(),
      3 => _stepMeasure(),
      _ => _stepReview(),
    };
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppPage(
        showBack: true,
        onBack: _back,
        topLabel: 'Langkah ${step + 1} dari 5',
        thick: true,
        scrollKey: ValueKey('langkah$step'),
        header: Semantics(
          label: 'Langkah ${step + 1} dari 5',
          child: Row(children: [
            for (var i = 0; i < 5; i++)
              Expanded(
                child: Container(
                  height: 6,
                  margin: EdgeInsets.only(right: i < 4 ? 6 : 0),
                  decoration: BoxDecoration(color: i <= step ? C.daun500 : C.garis, borderRadius: BorderRadius.circular(3)),
                ),
              ),
          ]),
        ),
        bottom: bottom,
        children: [
          const SizedBox(height: 12),
          Semantics(header: true, child: Text(title, style: T.h1)),
          const SizedBox(height: 12),
          if (r.isRevision && r.reviewNote != null && step >= 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice('Catatan pemeriksa: ${r.reviewNote}', icon: Icons.edit_note, iconColor: C.jati),
            ),
          ...children,
        ],
      ),
    );
  }

  (String, List<Widget>, Widget?) _stepTree() {
    final s = AppScope.of(context);
    Widget invList() => Loader<Fetched>(
          key: const ValueKey('inv'),
          load: () => fetchListCached(s.api, s.queue.store, '/investments'),
          builder: (c, f, _) {
            final list = f.items.map(Investment.new).where((i) => !const {'PENDING_PAYMENT', 'CANCELLED', 'COMPLETED'}.contains(i.status)).toList();
            if (list.isEmpty) return const EmptyState('Belum ada kebun yang Anda kerjakan. Kebun muncul di sini setelah ada penanam yang membayar.');
            if (list.length == 1 && r.investmentId.isEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) => _pickInvestment(list.first));
            }
            return Column(children: [
              for (final i in list)
                ListRow(
                    icon: Icons.park_outlined,
                    title: i.displayName,
                    subtitle: '${i.treeCount} pohon',
                    trailing: const Icon(Icons.chevron_right, color: C.lumut),
                    onTap: () => _pickInvestment(i)),
            ]);
          },
        );
    if (r.investmentId.isEmpty) {
      return ('Kebun mana?', [const Text('Pilih kebun yang Anda kerjakan.', style: T.muted), invList()], null);
    }
    return (
      _sample ? 'Pohon mana yang diukur?' : 'Pohon mana?',
      [
        Text(r.investmentName, style: T.muted),
        if (_sample)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Notice('Ukur satu pohon contoh, lalu kirim. Ulangi untuk pohon contoh berikutnya.', icon: Icons.straighten),
          ),
        Loader<Fetched>(
          key: ValueKey('trees${r.investmentId}'),
          load: () => fetchListCached(s.api, s.queue.store, '/investments/${r.investmentId}/trees'),
          builder: (c, f, _) {
            var trees = f.items.map(Tree.new).toList();
            // Pohon yang terakhir dilaporkan di urutan atas.
            final recent = [for (final q in s.queue.items) if (q.treeId != null) q.treeId!];
            int rank(Tree t) => recent.contains(t.id) ? recent.indexOf(t.id) : 9999;
            trees.sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : a.number.compareTo(b.number));
            final shown = _showAllTrees ? trees : trees.take(4).toList();
            return Column(children: [
              if (!_sample)
                ListRow(
                  icon: Icons.forest_outlined,
                  title: 'Semua pohon',
                  subtitle: '${trees.length} pohon di kebun ini',
                  trailing: const Icon(Icons.chevron_right, color: C.lumut),
                  onTap: () => _pickTree(null, 'Semua ${trees.length} pohon')),
              for (final t in shown)
                ListRow(
                    icon: Icons.park_outlined,
                    title: t.displayName,
                    subtitle: [
                      treeStatusLabel(t.status),
                      if (t.latestHeightCm != null) 'tinggi ${num1(t.latestHeightCm!)} cm',
                    ].join(', '),
                    trailing: const Icon(Icons.chevron_right, color: C.lumut),
                    onTap: () => _pickTree(t, t.displayName)),
              if (!_showAllTrees && trees.length > shown.length)
                ListRow(
                    icon: Icons.more_horiz,
                    title: 'Pohon lain',
                    subtitle: '${trees.length - shown.length} pohon lagi',
                    onTap: () => setState(() => _showAllTrees = true)),
            ]);
          },
        ),
      ],
      null,
    );
  }

  void _pickInvestment(Investment i) {
    setState(() {
      r
        ..investmentId = i.id
        ..investmentName = i.displayName;
    });
    _save();
  }

  void _pickTree(Tree? t, String name) {
    r
      ..treeId = t?.id
      ..treeName = name
      ..lastHeightCm = t?.latestHeightCm
      ..lastDiameterCm = t?.latestDiameterCm;
    _go(_activityFixed || (_sample && t != null) ? 2 : 1);
  }

  (String, List<Widget>, Widget?) _stepActivity() {
    Widget tile(String a) => Expanded(
          child: Semantics(
            button: true,
            selected: r.activity == a,
            child: Panel(
              color: r.activity == a ? C.daun100 : C.putih,
              borderColor: r.activity == a ? C.daun700 : C.garis,
              onTap: () {
                r.activity = a;
                // Ukuran satu pohon tidak boleh tercatat untuk semua pohon.
                _go(_sample && r.treeId == null ? 0 : 2);
              },
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 80),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(activityIcon(a), color: C.daun700, size: 28),
                    const SizedBox(height: 16),
                    Text(activityLabel(a), style: T.title),
                  ],
                ),
              ),
            ),
          ),
        );
    return (
      'Apa yang Anda kerjakan?',
      [
        for (var i = 0; i < activities.length; i += 2)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                tile(activities[i]),
                const SizedBox(width: 12),
                tile(activities[i + 1]),
              ]),
            ),
          ),
      ],
      null,
    );
  }

  (String, List<Widget>, Widget?) _stepPhoto() {
    final device = AppScope.of(context).device;
    final has = r.photos.isNotEmpty;
    final last = has ? r.photos.last : null;
    return (
      'Foto pohonnya',
      [
        const Text('Berdirilah kira-kira 3 langkah dari pohon, sampai pucuknya terlihat.', style: T.muted),
        const SizedBox(height: 16),
        // Di layar lebar foto dibatasi tingginya, supaya petunjuk dan tombol tetap terlihat.
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: math.max(240, MediaQuery.sizeOf(context).height * 0.45)),
            child: AspectRatio(
              aspectRatio: 1.15,
              child: has
                  ? Photo(bytes: last!.blob == null ? null : _thumbs[last.blob], url: last.url, kind: ArtKind.tree, label: 'Foto pohon')
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: const PlaceholderArt(kind: ArtKind.tree, label: 'Belum ada foto pohon'),
                    ),
            ),
          ),
        ),
        if (has) ...[
          const SizedBox(height: 8),
          Text('${r.photos.length} foto tersimpan di HP.', style: T.muted),
          if (r.photos.length < 4)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                  onPressed: () => _photo(camera: device.hasCamera), child: const Text('Tambah foto lain')),
            ),
        ],
        if (!has && device.hasCamera)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => _photo(camera: false), child: const Text('Pilih dari galeri')),
          ),
        if (!device.hasCamera && !has)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('Perangkat ini tidak memakai kamera langsung. Pilih berkas foto yang sudah ada.', style: T.muted),
          ),
        ErrorText(_photoError),
        if (_locNote != null && has)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Notice('$_locNote Ketuk untuk mencoba lagi.',
                icon: Icons.location_off_outlined, onTap: _locate),
          ),
      ],
      has
          ? Column(mainAxisSize: MainAxisSize.min, children: [
              PrimaryButton('Pakai foto ini', onPressed: () => _go(3)),
              const SizedBox(height: 10),
              SecondaryButton(device.hasCamera ? 'Ambil ulang' : 'Ganti foto',
                  icon: Icons.photo_camera_outlined, onPressed: () => _photo(camera: device.hasCamera, replace: true)),
            ])
          : PrimaryButton(device.hasCamera ? 'Ambil foto' : 'Pilih foto',
              icon: Icons.photo_camera_outlined, onPressed: () => _photo(camera: device.hasCamera)),
    );
  }

  Widget _numField(TextEditingController c, {required String label, String? helper}) => TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')), LengthLimitingTextInputFormatter(7)],
        style: T.h2.copyWith(fontFeatures: tabular),
        decoration: InputDecoration(suffixText: 'cm', helperText: helper, semanticCounterText: ''),
        onChanged: (_) {
          _readFields();
          _save();
        },
      );

  (String, List<Widget>, Widget?) _stepMeasure() {
    return (
      _measures ? 'Ukuran dan kondisi' : 'Kondisi pohon',
      [
        if (_measures) ...[
          const FieldLabel('Tinggi pohon'),
          Semantics(
            label: 'Tinggi pohon, dalam cm',
            child: _numField(_height,
                label: 'Tinggi pohon',
                helper: r.lastHeightCm == null ? 'Dari tanah sampai pucuk.' : 'Ukuran lalu: ${num1(r.lastHeightCm!)} cm'),
          ),
          const FieldLabel('Diameter batang'),
          Semantics(
            label: 'Diameter batang, dalam cm',
            child: _numField(_diameter,
                label: 'Diameter batang',
                helper: r.lastDiameterCm == null
                    ? 'Ukur setinggi dada.'
                    : 'Ukur setinggi dada. Ukuran lalu: ${num1(r.lastDiameterCm!)} cm'),
          ),
        ],
        if (_usesInput) ...[
          FieldLabel(r.activity == 'PEMUPUKAN' ? 'Nama pupuk' : 'Nama obat'),
          Semantics(
            label: r.activity == 'PEMUPUKAN' ? 'Nama pupuk' : 'Nama obat',
            child: TextField(
                controller: _inputName,
                textCapitalization: TextCapitalization.sentences,
                onChanged: (_) {
                  _readFields();
                  _save();
                }),
          ),
          const FieldLabel('Takaran'),
          Semantics(
            label: 'Takaran',
            child: TextField(
                controller: _inputDose,
                decoration: const InputDecoration(helperText: 'Contoh: 200 gram per pohon.'),
                onChanged: (_) {
                  _readFields();
                  _save();
                }),
          ),
        ],
        const FieldLabel('Kondisi pohon'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in const ['BAIK', 'CUKUP', 'BURUK'])
            Semantics(
              inMutuallyExclusiveGroup: true,
              checked: r.condition == c,
              button: true,
              child: Panel(
                color: r.condition == c ? C.daun100 : C.putih,
                borderColor: r.condition == c ? C.daun700 : C.garis,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                onTap: () {
                  setState(() {
                    r.condition = c;
                    _error = null;
                  });
                  _save();
                },
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(r.condition == c ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      color: r.condition == c ? C.daun700 : C.lumut, size: 22),
                  const SizedBox(width: 8),
                  Text(conditionLabel(c), style: T.title),
                ]),
              ),
            ),
        ]),
        ErrorText(_error),
        const SizedBox(height: 8),
        if (!_showMore)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(onPressed: () => setState(() => _showMore = true), child: const Text('Tambah catatan')),
          )
        else ...[
          const FieldLabel('Catatan'),
          Semantics(
            label: 'Catatan',
            child: TextField(
                controller: _notes,
                maxLines: 3,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(helperText: 'Boleh dikosongkan.', counterText: ''),
                onChanged: (_) {
                  _readFields();
                  _save();
                }),
          ),
          CheckboxListTile(
            value: r.hasFlower,
            onChanged: (v) {
              setState(() => r.hasFlower = v ?? false);
              _save();
            },
            title: const Text('Sedang berbunga', style: T.body),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
          CheckboxListTile(
            value: r.hasFruit,
            onChanged: (v) {
              setState(() => r.hasFruit = v ?? false);
              _save();
            },
            title: const Text('Sedang berbuah', style: T.body),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
        ],
      ],
      PrimaryButton('Lanjut', onPressed: _checkMeasures),
    );
  }

  (String, List<Widget>, Widget?) _stepReview() {
    return (
      'Sudah benar?',
      [
        InfoRow('Pohon', r.treeName.isEmpty ? 'Semua pohon' : r.treeName),
        InfoRow('Kegiatan', activityLabel(r.activity)),
        InfoRow('Foto', '${r.photos.length} foto'),
        if (r.heightCm != null) InfoRow('Tinggi', '${num1(r.heightCm!)} cm'),
        if (r.diameterCm != null) InfoRow('Diameter batang', '${num1(r.diameterCm!)} cm'),
        if (r.inputName.trim().isNotEmpty) InfoRow(r.activity == 'PEMUPUKAN' ? 'Pupuk' : 'Obat', r.inputName.trim()),
        if (r.inputDose.trim().isNotEmpty) InfoRow('Takaran', r.inputDose.trim()),
        InfoRow('Kondisi', conditionLabel(r.condition)),
        if (r.notes.trim().isNotEmpty) InfoRow('Catatan', r.notes.trim()),
        InfoRow('Lokasi', r.lat == null ? 'Tidak dicatat' : 'Tercatat'),
        const SizedBox(height: 16),
        Notice(
            AppScope.of(context).api.offline
                ? 'Laporan disimpan di HP ini. Tidak perlu internet.'
                : 'Tidak ada sinyal? Laporan tetap aman di HP dan terkirim sendiri nanti.',
            boxed: false),
      ],
      PrimaryButton(r.isRevision ? 'Kirim perbaikan' : 'Kirim laporan', busy: _busy, onPressed: _send),
    );
  }
}
