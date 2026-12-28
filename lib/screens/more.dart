import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/cached.dart';
import '../core/config.dart';
import '../core/device.dart';
import '../core/labels.dart';
import '../core/models.dart';
import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'farmer.dart' show RadioTile, decimalOnly, digitsOnly;

// Fitur lanjutan yang dibuka dari Akun, Kebun, atau Pesanan (tab tetap tiga):
// lahan, verifikasi petani, permintaan pembeli, panduan perawatan, dan debug.

Widget _input(String label, TextEditingController c,
        {String? helper, TextInputType? keyboard, List<TextInputFormatter>? formatters, int lines = 1, String? suffix, TextCapitalization caps = TextCapitalization.sentences}) =>
    Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
      FieldLabel(label),
      Semantics(
        label: label,
        child: TextField(
          controller: c,
          keyboardType: keyboard,
          inputFormatters: formatters,
          maxLines: lines,
          textInputAction: lines == 1 ? TextInputAction.next : null,
          textCapitalization: caps,
          decoration: InputDecoration(helperText: helper, helperMaxLines: 3, suffixText: suffix),
        ),
      ),
    ]);

Tone _statusTone(String s) => switch (s) {
      'VERIFIED' => Tone.good,
      'REJECTED' => Tone.bad,
      'SUBMITTED' || 'PENDING' => Tone.attention,
      _ => Tone.neutral,
    };

/// Unggah satu berkas pribadi (dokumen, KTP) dan tampilkan hasilnya dalam satu baris.
class _UploadRow extends StatefulWidget {
  const _UploadRow({required this.title, required this.hint, required this.uploadId, required this.onUploaded, this.public = false});
  final String title, hint;
  final String? uploadId;
  final bool public;
  final ValueChanged<String> onUploaded;
  @override
  State<_UploadRow> createState() => _UploadRowState();
}

class _UploadRowState extends State<_UploadRow> {
  bool _busy = false;
  String? _error;

  Future<void> _pick() async {
    final s = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Izin kamera diminta sistem tepat di sini. Tanpa kamera (atau ditolak): pilih dari galeri.
      PickedPhoto? p;
      try {
        p = s.device.hasCamera ? await s.device.takePhoto() : await s.device.pickPhoto();
      } on DeviceDenied {
        p = await s.device.pickPhoto();
      }
      if (p == null) return;
      final id = await s.api.upload(p.bytes, 'berkas.${p.ext}', public: widget.public);
      widget.onUploaded(id);
    } on DeviceDenied catch (e) {
      _error = e.message;
    } catch (e) {
      _error = errorMessage(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.uploadId != null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ListRow(
        icon: done ? Icons.check_circle : Icons.photo_camera_outlined,
        title: widget.title,
        subtitle: _busy ? 'Sedang mengunggah…' : (done ? 'Sudah diunggah. Ketuk untuk mengganti.' : widget.hint),
        trailing: const Icon(Icons.chevron_right, color: C.lumut),
        onTap: _busy ? null : _pick,
      ),
      ErrorText(_error),
    ]);
  }
}

// ---------- Lahan ----------

/// Kebun > Lahan saya (petani) dan Akun > Lahan saya (penanam).
class LandsScreen extends StatefulWidget {
  const LandsScreen({super.key});
  @override
  State<LandsScreen> createState() => _LandsScreenState();
}

class _LandsScreenState extends State<LandsScreen> {
  final _loader = GlobalKey<LoaderState<List<Land>>>();

  Future<void> _add([Land? fix]) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => LandForm(land: fix)));
    if (ok == true && mounted) {
      toast(context, 'Lahan sudah diajukan. Kami kabari setelah diperiksa.');
      _loader.currentState?.reload();
    }
  }

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    return AppPage(
      showBack: true,
      topLabel: 'Lahan saya',
      wide: true,
      onRefresh: () async => _loader.currentState?.reload(),
      bottom: PrimaryButton('Ajukan lahan', icon: Icons.add, onPressed: _add),
      children: [
        Semantics(header: true, child: const Text('Lahan saya', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Lahan diperiksa dulu sebelum bisa ditanami.', style: T.muted),
        Loader<List<Land>>(
          key: _loader,
          load: () async => (await api.list('/lands')).items.map(Land.new).toList(),
          builder: (context, list, _) {
            if (list.isEmpty) {
              return const EmptyState('Belum ada lahan. Ajukan lahan Anda supaya bisa ditanami.', art: ArtKind.land);
            }
            return AdaptiveGrid.rows(children: [
              for (final l in list)
                ListRow(
                  icon: Icons.landscape_outlined,
                  title: l.name,
                  subtitle: [
                    '${num1(l.areaHa)} ha${l.place.isEmpty ? '' : ', ${l.place}'}',
                    if (l.editable) landStatusLabel(l.status),
                    if (l.status == 'REJECTED' && l.rejectionReason != null) 'Alasan: ${l.rejectionReason}',
                  ].join('\n'),
                  // Ditolak atau belum diajukan: satu tombol untuk memperbaiki dan mengajukan ulang.
                  trailing: l.editable
                      ? TextButton(onPressed: () => _add(l), child: const Text('Perbaiki'))
                      : StatusBadge(landStatusLabel(l.status), tone: _statusTone(l.status)),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

/// Ajukan lahan, tiga langkah pendek: 1) Di mana? 2) Seperti apa? 3) Foto dan dokumen.
/// Dengan [land]: memperbaiki lahan yang ditolak atau belum diajukan, isian lama sudah terisi.
class LandForm extends StatefulWidget {
  const LandForm({super.key, this.land});
  final Land? land;
  @override
  State<LandForm> createState() => _LandFormState();
}

class _LandFormState extends State<LandForm> {
  int _step = 0;
  final _name = TextEditingController();
  final _province = TextEditingController();
  final _regency = TextEditingController();
  final _district = TextEditingController();
  final _address = TextEditingController();
  final _area = TextEditingController();
  final _elevation = TextEditingController();
  String? _soil;
  (double, double)? _at;
  bool _locating = false;
  String? _photoId, _certId, _ktpId;
  String? _landId; // sudah tersimpan di server; kirim ulang tidak membuat lahan kedua
  String? _error;
  bool _busy = false;

  bool get _fixing => widget.land != null;

  @override
  void initState() {
    super.initState();
    final l = widget.land;
    if (l == null) return;
    _landId = l.id;
    _name.text = l.name;
    _province.text = l.province;
    _regency.text = l.regency;
    _district.text = l.district;
    _address.text = l.address;
    _area.text = num1(l.areaHa);
    _elevation.text = '${l.elevationM}';
    _soil = l.soilType.isEmpty ? null : l.soilType;
    if (l.lat != null && l.lng != null) _at = (l.lat!, l.lng!);
  }

  @override
  void dispose() {
    for (final c in [_name, _province, _regency, _district, _address, _area, _elevation]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _locate() async {
    setState(() {
      _locating = true;
      _error = null;
    });
    try {
      final at = await AppScope.of(context).device.currentLocation();
      if (mounted) setState(() => _at = at);
    } on DeviceDenied catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  String? _check() {
    if (_step == 0) {
      if (_name.text.trim().length < 2) return 'Isi nama lahan, misalnya Kebun Lereng Timur.';
      if ([_province, _regency, _district, _address].any((c) => c.text.trim().isEmpty)) {
        return 'Isi provinsi, kabupaten, kecamatan, dan alamat lahan.';
      }
      if (_at == null) return 'Ketuk "Pakai lokasi saya" saat Anda berada di lahan.';
    } else if (_step == 1) {
      if ((parseNum(_area.text) ?? 0) <= 0) return 'Isi luas lahan dalam hektare, misalnya 0,5.';
      if (_elevation.text.trim().isEmpty) return 'Isi perkiraan ketinggian lahan, misalnya 700.';
      if (_soil == null) return 'Pilih jenis tanah yang paling mirip.';
    } else {
      if (_certId == null && !_fixing) return 'Foto dulu sertifikat atau surat bukti lahan.';
    }
    return null;
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {
        _step -= 1;
        _error = null;
      });
    }
  }

  Future<void> _next() async {
    final err = _check();
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    if (_step < 2) {
      FocusScope.of(context).unfocus();
      setState(() {
        _step += 1;
        _error = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final api = AppScope.of(context).api;
    final nav = Navigator.of(context);
    try {
      final fields = {
        'name': _name.text.trim(),
        'province': _province.text.trim(),
        'regency': _regency.text.trim(),
        'district': _district.text.trim(),
        'address': _address.text.trim(),
        'areaHa': parseNum(_area.text),
        'elevationM': int.parse(_elevation.text.trim()),
        'soilType': _soil,
        'lat': _at!.$1,
        'lng': _at!.$2,
      };
      final documents = [
        if (_certId != null) {'type': 'SERTIFIKAT', 'uploadId': _certId},
        if (_ktpId != null) {'type': 'KTP', 'uploadId': _ktpId},
      ];
      if (_fixing) {
        // Foto dan dokumen lama tetap dipakai kecuali diganti di langkah 3.
        await api.patch('/lands/$_landId', body: {
          ...fields,
          if (_photoId != null) 'photoIds': [_photoId],
          if (documents.isNotEmpty) 'documents': documents,
        });
      } else if (_landId == null) {
        final land = await api.post('/lands', body: {...fields, 'photoIds': [?_photoId], 'documents': documents});
        _landId = land is Map ? '${land['id']}' : null;
      }
      if (_landId == null) throw ApiException(502, 'BAD_RESPONSE', 'Jawaban server tidak dikenali. Coba lagi.');
      await api.post('/lands/$_landId/submit');
      if (nav.mounted) nav.pop(true);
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
    final body = switch (_step) {
      0 => [
          Semantics(header: true, child: const Text('Lahan di mana?', style: T.h1)),
          if (widget.land?.rejectionReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Notice('Alasan ditolak: ${widget.land!.rejectionReason}', icon: Icons.info_outline),
            ),
          _input('Nama lahan', _name, helper: 'Contoh: Kebun Lereng Timur'),
          _input('Provinsi', _province, caps: TextCapitalization.words),
          _input('Kabupaten atau kota', _regency, caps: TextCapitalization.words),
          _input('Kecamatan', _district, caps: TextCapitalization.words),
          _input('Alamat atau patokan', _address, lines: 2),
          const SizedBox(height: 16),
          if (_at != null)
            Notice('Lokasi lahan sudah dicatat.', icon: Icons.check_circle_outline, iconColor: C.daun700)
          else
            SecondaryButton(_locating ? 'Mencari lokasi…' : 'Pakai lokasi saya',
                icon: Icons.my_location, onPressed: _locating ? null : _locate),
        ],
      1 => [
          Semantics(header: true, child: const Text('Lahannya seperti apa?', style: T.h1)),
          _input('Luas lahan', _area,
              keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: decimalOnly, suffix: 'hektare', helper: '1 hektare = 10.000 meter persegi'),
          _input('Ketinggian', _elevation,
              keyboard: TextInputType.number, formatters: digitsOnly, suffix: 'meter', helper: 'Perkiraan saja, di atas permukaan laut'),
          const FieldLabel('Jenis tanah'),
          for (final t in soilTypes)
            RadioTile(label: t, selected: _soil == t, onTap: () => setState(() => _soil = t)),
        ],
      _ => [
          Semantics(header: true, child: const Text('Foto dan dokumen', style: T.h1)),
          const SizedBox(height: 4),
          const Text('Dokumen hanya dilihat petugas pemeriksa.', style: T.muted),
          _UploadRow(
              title: 'Sertifikat atau surat bukti lahan',
              hint: _fixing ? 'Yang lama tetap dipakai. Ketuk untuk mengganti.' : 'Wajib. Foto halaman depannya.',
              uploadId: _certId,
              onUploaded: (id) => setState(() => _certId = id)),
          _UploadRow(
              title: 'Foto lahan',
              hint: _fixing ? 'Yang lama tetap dipakai. Ketuk untuk mengganti.' : 'Boleh dilewati.',
              public: true,
              uploadId: _photoId,
              onUploaded: (id) => setState(() => _photoId = id)),
          _UploadRow(
              title: 'KTP pemilik lahan',
              hint: 'Boleh dilewati.',
              uploadId: _ktpId,
              onUploaded: (id) => setState(() => _ktpId = id)),
        ],
    };
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AppPage(
        showBack: true,
        onBack: _back,
        topLabel: 'Langkah ${_step + 1} dari 3',
        thick: true,
        scrollKey: ValueKey(_step),
        bottom: PrimaryButton(_step == 2 ? (_fixing ? 'Ajukan ulang' : 'Ajukan lahan') : 'Lanjut', busy: _busy, onPressed: _next),
        children: [...body, ErrorText(_error)],
      ),
    );
  }
}

// ---------- Verifikasi petani ----------

/// Akun > Verifikasi petani: nomor KTP, foto KTP, dan rekening untuk bagi hasil.
class VerificationScreen extends StatefulWidget {
  const VerificationScreen({super.key});
  @override
  State<VerificationScreen> createState() => _VerificationScreenState();
}

class _VerificationScreenState extends State<VerificationScreen> {
  final _nik = TextEditingController();
  final _bank = TextEditingController();
  final _account = TextEditingController();
  final _holder = TextEditingController();
  String? _ktpId;
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_nik, _bank, _account, _holder]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    String? err;
    if (_nik.text.length != 16) {
      err = 'Nomor KTP terdiri dari 16 angka.';
    } else if (_ktpId == null) {
      err = 'Foto dulu KTP Anda.';
    } else if (_bank.text.trim().isEmpty || _account.text.trim().length < 5 || _holder.text.trim().isEmpty) {
      err = 'Isi nama bank, nomor rekening, dan nama pemilik rekening.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final s = AppScope.of(context);
    try {
      await s.api.post('/me/verification', body: {
        'idNumber': _nik.text,
        'bankName': _bank.text.trim(),
        'bankAccount': _account.text.trim(),
        'bankHolder': _holder.text.trim(),
        'ktpUploadId': _ktpId,
      });
      await s.session.refreshProfile();
      if (mounted) {
        toast(context, 'Data sudah dikirim. Kami periksa dulu.');
        setState(() => _busy = false);
      }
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
    final status = AppScope.of(context).session.user?.verificationStatus ?? 'UNSUBMITTED';
    final canSend = status == 'UNSUBMITTED' || status == 'REJECTED';
    return AppPage(
      showBack: true,
      topLabel: 'Akun',
      thick: true,
      bottom: canSend ? PrimaryButton('Kirim untuk diperiksa', busy: _busy, onPressed: _send) : null,
      children: [
        Semantics(header: true, child: const Text('Verifikasi Cultivator Online', style: T.h1)),
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerLeft, child: StatusBadge(verificationLabel(status), tone: _statusTone(status))),
        const SizedBox(height: 12),
        Text(
            switch (status) {
              'PENDING' => 'Data Anda sedang diperiksa. Biasanya selesai dalam beberapa hari kerja. Tidak ada yang perlu Anda lakukan.',
              'VERIFIED' => 'Akun Anda sudah terverifikasi. Bagi hasil dikirim ke rekening yang Anda daftarkan.',
              'REJECTED' => 'Data sebelumnya belum bisa diterima. Periksa lagi, lalu kirim ulang.',
              _ => 'Supaya bagi hasil bisa dikirim ke rekening Anda, kami perlu memastikan identitas Anda.',
            },
            style: T.body),
        if (canSend) ...[
          _input('Nomor KTP (NIK)', _nik,
              keyboard: TextInputType.number,
              formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(16)],
              helper: '16 angka'),
          const SizedBox(height: 8),
          _UploadRow(
              title: 'Foto KTP',
              hint: 'Hanya dilihat petugas pemeriksa.',
              uploadId: _ktpId,
              onUploaded: (id) => setState(() => _ktpId = id)),
          _input('Nama bank', _bank, helper: 'Contoh: BRI', caps: TextCapitalization.characters),
          _input('Nomor rekening', _account, keyboard: TextInputType.number, formatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(20)]),
          _input('Nama pemilik rekening', _holder, helper: 'Sesuai buku tabungan', caps: TextCapitalization.words),
          ErrorText(_error),
        ],
      ],
    );
  }
}

// ---------- Permintaan pembeli ----------

/// Pembeli: permintaan saya, bisa membuat dan menutup. Petani: permintaan yang masih dicari.
class DemandsScreen extends StatefulWidget {
  const DemandsScreen({super.key});
  @override
  State<DemandsScreen> createState() => _DemandsScreenState();
}

class _DemandsScreenState extends State<DemandsScreen> {
  final _loader = GlobalKey<LoaderState<List<Demand>>>();

  Future<void> _add() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const DemandForm()));
    if (ok == true && mounted) {
      toast(context, 'Permintaan sudah dipasang. Cultivator Online bisa melihatnya.');
      _loader.currentState?.reload();
    }
  }

  Future<void> _close(Demand d) async {
    final ok = await confirm(context,
        title: 'Tutup permintaan ini?',
        body: 'Permintaan ${d.commodity} tidak akan terlihat lagi oleh Cultivator Online. Ini tidak bisa dibuka kembali.',
        yes: 'Tutup permintaan');
    if (!ok || !mounted) return;
    try {
      await AppScope.of(context).api.post('/demands/${d.id}/close');
      _loader.currentState?.reload();
    } catch (e) {
      if (mounted) toast(context, errorMessage(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final buyer = s.session.user?.role == 'BUYER';
    return AppPage(
      showBack: true,
      topLabel: buyer ? 'Pesanan' : 'Kebun',
      wide: true,
      onRefresh: () async => _loader.currentState?.reload(),
      bottom: buyer ? PrimaryButton('Buat permintaan', icon: Icons.add, onPressed: _add) : null,
      children: [
        Semantics(header: true, child: Text(buyer ? 'Permintaan saya' : 'Permintaan pembeli', style: T.h1)),
        const SizedBox(height: 4),
        Text(
            buyer
                ? 'Tulis hasil panen yang Anda cari. Cultivator Online yang punya bisa menjualnya di Pasar.'
                : 'Ini yang sedang dicari pembeli. Punya hasilnya? Catat panen, lalu jual di Pasar.',
            style: T.muted),
        Loader<List<Demand>>(
          key: _loader,
          load: () async => (await s.api.list('/demands')).items.map(Demand.new).toList(),
          builder: (context, list, _) {
            if (list.isEmpty) {
              return EmptyState(buyer ? 'Belum ada permintaan. Buat permintaan pertama Anda.' : 'Belum ada permintaan dari pembeli. Coba lihat lagi nanti.',
                  art: ArtKind.produce);
            }
            return AdaptiveGrid.rows(children: [
              for (final d in list)
                ListRow(
                  icon: Icons.campaign_outlined,
                  title: '${d.commodity}, ${num1(d.volume)} ${d.unit}',
                  subtitle: [
                    '${demandTypeLabel(d.type)}${d.intensity == null ? '' : ' (${d.intensity})'}, harapan ${rupiah(d.targetPrice)} per ${d.unit}',
                    if (d.specification.isNotEmpty) d.specification,
                    if (buyer) demandStatusLabel(d.status) else if (d.buyerName.isNotEmpty) 'Pembeli: ${d.buyerName}',
                  ].join('\n'),
                  trailing: buyer && d.status == 'OPEN' ? TextButton(onPressed: () => _close(d), child: const Text('Tutup')) : null,
                ),
            ]);
          },
        ),
      ],
    );
  }
}

class DemandForm extends StatefulWidget {
  const DemandForm({super.key});
  @override
  State<DemandForm> createState() => _DemandFormState();
}

class _DemandFormState extends State<DemandForm> {
  final _commodity = TextEditingController();
  final _volume = TextEditingController();
  final _price = TextEditingController();
  final _spec = TextEditingController();
  String _product = 'BUAH';
  String _type = 'ONE_TIME';
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_commodity, _volume, _price, _spec]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _unit => _product == 'KAYU' ? 'm3' : 'kg';

  Future<void> _send() async {
    final volume = parseNum(_volume.text) ?? 0, price = int.tryParse(_price.text) ?? 0;
    String? err;
    if (_commodity.text.trim().length < 2) {
      err = 'Isi hasil panen yang Anda cari, misalnya durian.';
    } else if (volume <= 0) {
      err = 'Isi jumlah yang Anda butuhkan.';
    } else if (price <= 0) {
      err = 'Isi harga yang Anda harapkan per $_unit.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    try {
      await AppScope.of(context).api.post('/demands', body: {
        'type': _type,
        'commodity': _commodity.text.trim(),
        'productType': _product,
        'volume': volume,
        'unit': _unit,
        'intensity': _type == 'REGULAR' ? 'Setiap bulan' : null,
        'targetPrice': price,
        'specification': _spec.text.trim(),
      });
      if (nav.mounted) nav.pop(true);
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
  Widget build(BuildContext context) => AppPage(
        showBack: true,
        topLabel: 'Permintaan saya',
        thick: true,
        bottom: PrimaryButton('Pasang permintaan', busy: _busy, onPressed: _send),
        children: [
          Semantics(header: true, child: const Text('Anda mencari apa?', style: T.h1)),
          _input('Hasil panen', _commodity, helper: 'Contoh: durian montong'),
          const FieldLabel('Jenis'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final p in const ['BUAH', 'KAYU', 'LAIN'])
              RadioTile(label: productTypeLabel(p), selected: _product == p, compact: true, onTap: () => setState(() => _product = p)),
          ]),
          _input('Jumlah', _volume,
              keyboard: const TextInputType.numberWithOptions(decimal: true), formatters: decimalOnly, suffix: _unit),
          _input('Harga harapan per $_unit', _price, keyboard: TextInputType.number, formatters: digitsOnly, helper: 'Dalam rupiah, tanpa titik'),
          const FieldLabel('Seberapa sering'),
          RadioTile(label: 'Sekali beli', selected: _type == 'ONE_TIME', onTap: () => setState(() => _type = 'ONE_TIME')),
          RadioTile(label: 'Rutin setiap bulan', selected: _type == 'REGULAR', onTap: () => setState(() => _type = 'REGULAR')),
          _input('Catatan (boleh kosong)', _spec, lines: 2, helper: 'Contoh: matang pohon, kirim ke Semarang'),
          ErrorText(_error),
        ],
      );
}

// ---------- Panduan perawatan ----------

/// Akun > Panduan perawatan. Setelah pernah dibuka, tetap bisa dibaca tanpa sinyal.
class CareGuideScreen extends StatefulWidget {
  const CareGuideScreen({super.key});
  @override
  State<CareGuideScreen> createState() => _CareGuideScreenState();
}

class _CareGuideScreenState extends State<CareGuideScreen> {
  final _loader = GlobalKey<LoaderState<Fetched>>();
  String? _open;

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AppPage(
      showBack: true,
      topLabel: 'Akun',
      onRefresh: () async => _loader.currentState?.reload(),
      children: [
        Semantics(header: true, child: const Text('Panduan perawatan', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Pupuk, obat, dan cara merawat pohon. Ketuk untuk membaca.', style: T.muted),
        Loader<Fetched>(
          key: _loader,
          load: () => fetchListCached(s.api, s.queue.store, '/care-items'),
          builder: (context, f, _) {
            final items = f.items.map(CareItem.new).toList();
            if (items.isEmpty) return const EmptyState('Panduan belum tersedia. Coba lihat lagi nanti.');
            return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (f.stale)
                const Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Notice('Tidak ada sinyal. Ini panduan yang terakhir tersimpan di HP.'),
                ),
              for (final cat in careCategories)
                if (items.any((i) => i.category == cat)) ...[
                  Padding(padding: const EdgeInsets.only(top: 20), child: Text(careCategoryLabel(cat), style: T.h2)),
                  for (final i in items.where((i) => i.category == cat)) ...[
                    ListRow(
                      title: i.name,
                      subtitle: i.purpose,
                      trailing: Icon(_open == i.id ? Icons.expand_less : Icons.expand_more, color: C.lumut),
                      onTap: () => setState(() => _open = _open == i.id ? null : i.id),
                    ),
                    if (_open == i.id)
                      Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (final (label, value) in [
                            ('Manfaat', i.benefit),
                            ('Takaran', i.dosage),
                            ('Cara pakai', i.method),
                            ('Waktu', i.timing),
                            ('Kisaran harga', i.priceNote),
                          ])
                            if (value.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: MergeSemantics(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                    Text(label, style: T.small),
                                    Text(value, style: T.body),
                                  ]),
                                ),
                              ),
                        ]),
                      ),
                  ],
                ],
            ]);
          },
        ),
      ],
    );
  }
}

// ---------- Debug (hanya mode demo) ----------

/// Akun > Debug. Tidak pernah memuat kata sandi, token, kode, atau nomor identitas.
class DebugScreen extends StatefulWidget {
  const DebugScreen({super.key});
  @override
  State<DebugScreen> createState() => _DebugScreenState();
}

class _DebugScreenState extends State<DebugScreen> {
  String? _ping;
  bool _busy = false;

  Future<void> _test() async {
    final api = AppScope.of(context).api;
    setState(() => _busy = true);
    final w = Stopwatch()..start();
    String result;
    try {
      await api.ping();
      result = 'Tersambung, ${w.elapsedMilliseconds} milidetik';
    } catch (e) {
      result = 'Gagal: ${errorMessage(e)}';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _ping = result;
      });
    }
  }

  /// Hanya tanpa server: semua data di HP kembali ke data contoh awal, lalu keluar.
  Future<void> _reset() async {
    final s = AppScope.of(context);
    final yes = await confirm(context,
        title: 'Mulai ulang data contoh?',
        body: 'Pesanan, laporan, dan akun yang dibuat di HP ini akan terhapus dan tidak bisa dikembalikan.',
        yes: 'Hapus dan mulai ulang',
        no: 'Kembali');
    if (!yes || !mounted) return;
    setState(() => _busy = true);
    try {
      await s.api.local!.reset();
      for (final r in s.queue.items.toList()) {
        await s.queue.remove(r);
        await s.queue.purge(r);
      }
      await s.session.logout();
    } catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        toast(context, errorMessage(e));
      }
    }
  }

  /// Teks yang sama dengan yang tampil di layar.
  String _info() {
    final s = AppScope.of(context);
    final q = s.queue;
    final lastFail = [...q.failed, ...q.waiting].map((r) => r.lastError).whereType<String>().lastOrNull;
    return [
      'NANDUR $appVersion${demoBuild ? ' (pratinjau)' : ''}',
      if (s.api.offline) 'Data: di HP ini, tanpa server' else ...['Server: ${s.api.baseUri}', 'Sambungan: ${_ping ?? 'belum dites'}'],
      'Peran: ${roleLabel(s.session.user?.role ?? '')}',
      'Antrean laporan: ${q.waiting.length} menunggu, ${q.drafts.length} draf, ${q.failed.length} gagal',
      'Kegagalan terakhir: ${lastFail ?? 'tidak ada'}',
      'Catatan kejadian (${s.api.events.length}):',
      for (final e in s.api.events.reversed) '$e',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final q = s.queue;
    final lastFail = [...q.failed, ...q.waiting].map((r) => r.lastError).whereType<String>().lastOrNull;
    final messenger = ScaffoldMessenger.of(context);
    return AppPage(
      showBack: true,
      topLabel: 'Akun',
      thick: true,
      bottom: Column(mainAxisSize: MainAxisSize.min, children: [
        PrimaryButton('Salin info', icon: Icons.copy, onPressed: () async {
          await Clipboard.setData(ClipboardData(text: _info()));
          messenger.showSnackBar(const SnackBar(content: Text('Info disalin. Tempel di pesan untuk tim NANDUR.')));
        }),
        const SizedBox(height: 10),
        if (s.api.offline)
          SecondaryButton('Mulai ulang data contoh', icon: Icons.restart_alt, onPressed: _busy ? null : _reset)
        else
          SecondaryButton(_busy ? 'Mengetes…' : 'Tes sambungan', icon: Icons.wifi_tethering, onPressed: _busy ? null : _test),
      ]),
      children: [
        Semantics(header: true, child: const Text('Diagnostik', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Untuk mencari sebab bila ada yang tidak berjalan. Tidak memuat kata sandi atau data pribadi.', style: T.muted),
        const SizedBox(height: 8),
        InfoRow('Versi aplikasi', appVersion),
        if (s.api.offline)
          const InfoRow('Data', 'Di HP ini, tanpa server')
        else ...[
          InfoRow('Alamat server', '${s.api.baseUri}'),
          InfoRow('Sambungan', _ping ?? 'Belum dites'),
        ],
        InfoRow('Peran', roleLabel(s.session.user?.role ?? '')),
        InfoRow('Antrean laporan', '${q.waiting.length} menunggu, ${q.drafts.length} draf, ${q.failed.length} gagal'),
        InfoRow('Kegagalan terakhir', lastFail ?? 'Tidak ada'),
        const SizedBox(height: 20),
        const Text('Catatan kejadian', style: T.h2),
        const SizedBox(height: 4),
        if (s.api.events.isEmpty) const Text('Belum ada kejadian.', style: T.muted),
        for (final e in s.api.events.reversed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Text('$e', style: T.small.copyWith(color: e.status == 0 || e.status >= 400 ? C.bahaya : C.tinta, fontFeatures: tabular)),
          ),
      ],
    );
  }
}
