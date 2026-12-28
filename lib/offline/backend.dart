import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../core/api.dart' show Json;
import '../core/local_store.dart';

/// NANDUR di dalam HP: menjawab permintaan yang sama dengan nandur-api, tanpa jaringan.
///
/// Aturannya mengikuti `nandur-api/src/services` (harga, dana titipan 40/30/30, bagi hasil).
/// Yang berbeda, karena tidak ada pengelola di HP:
/// - laporan petani, lahan, dan verifikasi petani langsung disetujui;
/// - dana titipan cair sendiri begitu laporan untuk tahapnya disetujui;
/// - kebun, pesanan, dan hasil panen contoh dipegang satu akun petani dan satu akun pembeli,
///   supaya seluruh alur bisa diselesaikan di satu HP.
class OfflineBackend {
  OfflineBackend({required this.openStore, required this.loadSeed, required this.loadPhoto, this.now = DateTime.now});

  final Future<LocalStore> Function() openStore;

  /// Isi `assets/data/awal.json`, dibuat oleh `nandur-api/scripts/ekspor-awal.ts`.
  final Future<String> Function() loadSeed;
  final Future<Uint8List> Function(String name) loadPhoto;
  final DateTime Function() now;

  static const dataFile = 'data_offline.json';
  static const _version = 1;
  static const _sharedEmail = 'demo@nandur.com';
  static const _sharedPassword = 'user123'; // akun contoh, sama dengan nandur-api
  static const _maxUpload = 8 * 1024 * 1024;

  LocalStore? _store;
  Map<String, List<Json>> _db = {};
  String _saved = '';
  Future<void> _tail = Future.value();

  /// Kode atur ulang kata sandi: hanya di memori, 15 menit, 5 percobaan.
  final Map<String, ({String code, DateTime until, int tries})> _codes = {};
  final _random = Random.secure();

  // ---------- pintu masuk ----------

  /// Satu permintaan pada satu waktu. Perubahan ditulis ke HP dulu sebelum dijawab berhasil.
  Future<OfflineReply> handle(OfflineRequest r) => _locked(() async {
        try {
          await _open();
          final reply = await _route(r);
          if (r.method != 'GET') await _save();
          return reply;
        } on OfflineError catch (e) {
          return OfflineReply(e.status, {
            'error': {'code': e.code, 'message': e.message}
          });
        } catch (_) {
          // Penyimpanan penuh atau kesalahan lain: kembali ke keadaan terakhir yang tersimpan.
          if (_store != null) _db = _decode(_saved);
          return OfflineReply(500, {
            'error': {'code': 'LOCAL', 'message': 'Data tidak bisa disimpan di HP ini. Periksa ruang penyimpanan, lalu coba lagi.'}
          });
        }
      });

  /// Foto yang tersimpan di HP atau foto contoh. Berkas pribadi hanya untuk pemiliknya.
  Future<Uint8List?> photo(String id, {String? userId}) async {
    final u = await _locked(() async {
      await _open();
      return _byId('uploads', id);
    });
    if (u == null || (u['visibility'] == 'PRIVATE' && u['ownerId'] != userId)) return null;
    final asset = u['asset'];
    return asset is String ? loadPhoto(asset) : _store!.getBlob('${u['blob']}');
  }

  /// Kembali ke data contoh awal. Akun yang didaftarkan di HP ini dan foto laporannya ikut terhapus.
  Future<void> reset() => _locked(() async {
        await _open();
        final blobs = [for (final u in _db['uploads']!) u['blob']].whereType<String>().toList();
        _db = await _seed();
        _codes.clear();
        await _save();
        for (final b in blobs) {
          await _store!.deleteBlob(b);
        }
      });

  Future<T> _locked<T>(Future<T> Function() job) {
    final done = _tail.then((_) => job());
    _tail = done.then((_) {}, onError: (_) {});
    return done;
  }

  // ---------- simpan dan pulihkan ----------

  Future<void> _open() async {
    if (_store != null) return;
    final store = await openStore();
    final raw = await store.read(dataFile);
    if (raw != null) {
      try {
        _db = _decode(raw);
        _saved = raw;
        // Data dari versi yang masih memakai email contoh lama.
        _t('users').firstWhere((u) => u['isDemo'] == true && u['role'] == 'INVESTOR')['email'] = _sharedEmail;
        // Catatan bawaan sistem dari versi yang masih menyebut pelaksana budidaya "petani".
        for (final l in _t('ledger')) {
          final n = l['note'];
          if (n is String) l['note'] = n.replaceFirst(RegExp(r'^Bagi hasil petani dari '), 'Bagi hasil Cultivator Online dari ');
        }
        _store = store;
        return;
      } catch (_) {
        // Rusak atau versi lain: simpan salinannya, lalu mulai dari data contoh.
        await store.write('$dataFile.rusak', raw);
      }
    }
    _db = await _seed();
    _saved = _encode();
    await store.write(dataFile, _saved);
    _store = store;
  }

  String _encode() => jsonEncode({'versi': _version, 'db': _db});

  Map<String, List<Json>> _decode(String raw) {
    final j = jsonDecode(raw) as Map;
    if (j['versi'] != _version) throw const FormatException('versi data lain');
    final db = {
      for (final e in (j['db'] as Map).entries) '${e.key}': [for (final x in e.value as List) Map<String, dynamic>.from(x as Map)],
    };
    if (!_tables.every(db.containsKey)) throw const FormatException('data tidak lengkap');
    return db;
  }

  Future<void> _save() async {
    final text = _encode();
    if (text == _saved) return;
    await _store!.write(dataFile, text);
    _saved = text;
  }

  static const _tables = [
    'users', 'sessions', 'uploads', 'species', 'careItems', 'lands', 'packages', 'investments', 'trees', 'reports', //
    'tasks', 'harvests', 'harvestInvestments', 'listings', 'demands', 'orders', 'ledger',
  ];

  Future<Map<String, List<Json>>> _seed() async {
    final j = jsonDecode(await loadSeed()) as Map<String, dynamic>;
    // Semua tanggal digeser supaya data contoh selalu terasa baru saat pertama dibuka.
    final shift = now().difference(DateTime.parse('${j['dibuat']}'));
    final date = RegExp(r'^\d{4}-\d\d-\d\dT[\d:.]+Z$');
    Object? move(Object? v) => switch (v) {
          String() when date.hasMatch(v) => _iso(DateTime.parse(v).add(shift)),
          List() => [for (final e in v) move(e)],
          Map() => {for (final e in v.entries) '${e.key}': move(e.value)},
          _ => v,
        };
    final db = <String, List<Json>>{
      for (final t in _tables) t: [for (final x in (j[t] as List?) ?? const []) Map<String, dynamic>.from(move(x) as Map)],
    };
    String shared(String role) => '${db['users']!.firstWhere((u) => u['isDemo'] == true && u['role'] == role)['id']}';
    final farmer = shared('FARMER'), buyer = shared('BUYER');
    for (final t in ['packages', 'tasks', 'reports', 'harvests']) {
      for (final x in db[t]!) {
        x['farmerId'] = farmer;
      }
    }
    for (final x in [...db['listings']!, ...db['orders']!]) {
      x['sellerId'] = farmer;
    }
    for (final x in [...db['orders']!, ...db['demands']!]) {
      x['buyerId'] = buyer;
    }
    _db = db;
    for (final r in db['reports']!.where((r) => r['status'] == 'SUBMITTED').toList()) {
      _approve(r);
      // Laporannya sudah diterima, jadi tugas yang sama tidak perlu diminta lagi.
      final task = db['tasks']!
          .where((t) => t['investmentId'] == r['investmentId'] && t['activity'] == r['activity'] && t['status'] == 'TODO')
          .firstOrNull;
      task?.addAll({'status': 'DONE', 'doneAt': r['createdAt']});
    }
    return db;
  }

  // ---------- bantuan ----------

  String _iso(DateTime d) {
    final u = d.toUtc();
    return DateTime.fromMillisecondsSinceEpoch(u.millisecondsSinceEpoch, isUtc: true).toIso8601String();
  }

  String get _nowIso => _iso(now());

  Uint8List _bytes(int n) => Uint8List.fromList([for (var i = 0; i < n; i++) _random.nextInt(256)]);
  String _token() => base64Url.encode(_bytes(32));

  String _uuid() {
    final b = _bytes(16);
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  List<Json> _t(String table) => _db[table]!;
  Json? _byId(String table, Object? id) => _t(table).where((x) => x['id'] == id).firstOrNull;
  Json _need(String table, Object? id, String what) =>
      _byId(table, id) ?? (throw OfflineError(404, 'NOT_FOUND', '$what tidak ditemukan.'));

  Json _add(String table, Json row) {
    final x = {'id': _uuid(), ...row, 'createdAt': _nowIso};
    _t(table).add(x);
    return x;
  }

  /// PBKDF2-HMAC-SHA256. Kata sandi tidak pernah disimpan apa adanya.
  static String hashPassword(String password, List<int> salt, {int rounds = 10000}) {
    final mac = Hmac(sha256, utf8.encode(password));
    var u = mac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < rounds; i++) {
      u = mac.convert(u).bytes;
      for (var k = 0; k < out.length; k++) {
        out[k] ^= u[k];
      }
    }
    return '$rounds.${base64Url.encode(salt)}.${base64Url.encode(out)}';
  }

  bool _passwordOk(Json user, String password) {
    final saved = user['password'];
    if (saved is! String) return password == _sharedPassword;
    final p = saved.split('.');
    return hashPassword(password, base64Url.decode(p[1]), rounds: int.parse(p[0])) == saved;
  }

  static Never _invalid([String m = 'Isian belum sesuai. Periksa lagi, lalu coba kirim.']) =>
      throw OfflineError(400, 'VALIDATION_ERROR', m);
  static Never _state(String m) => throw OfflineError(409, 'INVALID_STATE', m);
  static Never _conflict(String m) => throw OfflineError(409, 'CONFLICT', m);
  static Never _forbidden([String m = 'Anda tidak punya izin untuk ini.']) => throw OfflineError(403, 'FORBIDDEN', m);

  static String _text(Json b, String k, {int min = 1, int max = 500, String? or}) {
    final v = b[k];
    if (v == null && or != null) return or;
    if (v is! String || v.trim().length < min || v.trim().length > max) _invalid();
    return v.trim();
  }

  static num _num(Json b, String k, {num min = 0, num max = 1e12, bool above = false, bool whole = false}) {
    final v = b[k];
    if (v is! num || !v.isFinite || v < min || v > max || (above && v <= min) || (whole && v != v.roundToDouble())) _invalid();
    return whole ? v.round() : v;
  }

  static num? _numOrNull(Json b, String k, {num min = 0, num max = 1e12, bool above = false}) =>
      b[k] == null ? null : _num(b, k, min: min, max: max, above: above);

  static String _one(Json b, String k, List<String> options) => options.contains(b[k]) ? '${b[k]}' : _invalid();

  String _when(Json b, String k) {
    final d = b[k] is String ? DateTime.tryParse('${b[k]}') : null;
    if (d == null) _invalid();
    if (d.isAfter(now().add(const Duration(days: 1)))) _invalid('Tanggal tidak boleh di masa depan.');
    return _iso(d);
  }

  static String _email(Json b) {
    final e = b['email'];
    if (e is! String || !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(e.trim())) _invalid('Alamat email tidak sah.');
    return e.trim().toLowerCase();
  }

  List<String> _uploads(Json b, String k, String owner, {int max = 6}) {
    final v = b[k] ?? const [];
    if (v is! List || v.length > max) _invalid();
    for (final id in v) {
      if (_byId('uploads', id)?['ownerId'] != owner) _invalid('Ada foto yang tidak ditemukan. Unggah ulang.');
    }
    return [for (final id in v) '$id'];
  }

  // ---------- uang (bilangan bulat rupiah, sama dengan nandur-api/src/lib/money.ts) ----------

  static const _fertilizer = {'HEMAT': 90, 'STANDAR': 100, 'INTENSIF': 120};
  static const _care = {'DASAR': 100, 'LENGKAP': 115};
  static int _pct(int amount, int pct) => (amount * pct + 50) ~/ 100;

  static const _disclaimer =
      'Proyeksi hasil adalah perkiraan berupa rentang, bukan janji. Hasil panen dan harga jual bisa lebih rendah karena cuaca, hama, penyakit, atau pasar. Hasil tidak dijamin.';

  Json _quote(Json p, Json b) {
    final n = b['treeCount'] as int;
    final unit = ((p['pricePerTree'] as int) * _fertilizer[b['fertilizerPlan']]! * _care[b['carePlan']]! + 5000) ~/ 10000;
    final subtotal = unit * n, fee = _pct(subtotal, 5);
    return {'treeCount': n, 'unitPrice': unit, 'subtotal': subtotal, 'managementFee': fee, 'total': subtotal + fee};
  }

  void _ledger(String type, int amount, {String? investmentId, String? orderId, String? userId, String? milestone, required String note}) =>
      _add('ledger', {
        'type': type, 'amount': amount, 'investmentId': investmentId, 'orderId': orderId, 'userId': userId, 'milestone': milestone, 'note': note, //
      });

  static const _milestones = {
    'PLANTING': (['PENANAMAN'], 'tahap tanam (40%)'),
    'GROWING': (['PEMUPUKAN', 'PERAWATAN'], 'tahap tumbuh (30%)'),
    'PRE_HARVEST': (['PENGUKURAN'], 'tahap menjelang panen (30%)'),
  };

  /// Cairkan satu tahap bila syaratnya sudah ada dan belum pernah cair.
  void _release(Json inv, String milestone) {
    final (activities, label) = _milestones[milestone]!;
    if (_t('ledger').any((e) => e['type'] == 'RELEASE_TO_FARMER' && e['investmentId'] == inv['id'] && e['milestone'] == milestone)) return;
    if (!_t('reports').any((r) => r['investmentId'] == inv['id'] && r['status'] == 'APPROVED' && activities.contains(r['activity']))) return;
    final subtotal = inv['subtotal'] as int;
    final a = subtotal * 40 ~/ 100, b = subtotal * 30 ~/ 100;
    final amount = switch (milestone) { 'PLANTING' => a, 'GROWING' => b, _ => subtotal - a - b };
    if ((inv['escrowBalance'] as int) < amount) return;
    inv['escrowBalance'] = (inv['escrowBalance'] as int) - amount;
    _ledger('RELEASE_TO_FARMER', amount,
        investmentId: inv['id'], userId: _byId('packages', inv['packageId'])!['farmerId'], milestone: milestone, note: 'Pencairan $label untuk ${inv['code']}');
  }

  // ---------- bentuk jawaban ----------

  String? _url(Object? id) => id == null ? null : '/v1/uploads/$id';
  Json _person(Object? id) => {'id': id, 'name': _byId('users', id)?['name'] ?? ''};

  Json _vUser(Json u) => {
        for (final k in ['id', 'name', 'email', 'phone', 'role', 'verificationStatus', 'createdAt']) k: u[k],
        'isDemo': u['isDemo'] == true,
        if (u['isDemo'] == true) 'demo': true,
      };
  Json _vSpecies(Json s) => {...s, 'imageUrl': _url(s['imageUploadId'])};
  Json _vLand(Json l, {bool own = false}) =>
      {...l, 'ownerName': _person(l['ownerId'])['name'], if (!own) 'documents': null, if (!own) 'rejectionReason': null};
  Json _vPackage(Json p) => {
        ...p,
        'species': _vSpecies(_byId('species', p['speciesId'])!),
        'land': _vLand(_byId('lands', p['landId'])!),
        'farmer': _person(p['farmerId']),
      };
  Json _vInvestment(Json i) {
    final p = _byId('packages', i['packageId'])!;
    return {...i, 'package': _vPackage(p), 'progressPct': _progress(i, p['durationMonths'] as int)};
  }

  int _progress(Json i, int months) {
    switch (i['status']) {
      case 'FUNDED':
        return 20;
      case 'PLANTING':
        return 30;
      case 'GROWING':
        final planted = DateTime.tryParse('${i['plantedAt']}');
        if (planted == null || months <= 0) return 40;
        final age = now().difference(planted).inMinutes / (30.44 * 24 * 60);
        return 40 + ((age / months).clamp(0, 1) * 40).round();
      case 'HARVESTED':
        return 90;
      case 'COMPLETED':
        return 100;
      default:
        return 0;
    }
  }

  Json _vTree(Json t) {
    final i = _byId('investments', t['investmentId'])!;
    final s = _byId('species', _byId('packages', i['packageId'])!['speciesId'])!;
    return {...t, 'speciesName': s['name'], 'latestPhotoUrl': _url(t['latestPhotoUploadId'])};
  }

  Json _vReport(Json r) => {
        ...r,
        'farmer': _person(r['farmerId']),
        'photos': [for (final id in r['photoIds'] as List) {'id': id, 'url': _url(id)}],
      };
  Json _vTask(Json t) => {...t, 'investmentCode': _byId('investments', t['investmentId'])!['code']};
  Json _vHarvest(Json h) => {
        ...h,
        'packageTitle': _byId('packages', h['packageId'])!['title'],
        'listingId': _t('listings').where((l) => l['harvestId'] == h['id']).firstOrNull?['id'],
      };
  Json _vListing(Json l) {
    final h = _byId('harvests', l['harvestId'])!, p = _byId('packages', h['packageId'])!, land = _byId('lands', p['landId'])!;
    return {
      ...l,
      'productType': h['productType'],
      'unit': h['unit'],
      'speciesName': _byId('species', p['speciesId'])!['name'],
      'province': land['province'],
      'regency': land['regency'],
      'photoUrl': _url(l['photoUploadId']),
    };
  }

  Json _vOrder(Json o) => {...o, 'listing': _vListing(_byId('listings', o['listingId'])!), 'buyer': _person(o['buyerId'])};
  Json _vDemand(Json d) => {...d, 'buyer': _person(d['buyerId'])};

  // ---------- rute ----------

  static OfflineReply _ok(Object? data, [int status = 200]) => OfflineReply(status, {'data': data});

  OfflineReply _list(OfflineRequest r, Iterable<Json> rows, Json Function(Json) view, {String by = 'createdAt', bool newest = true}) {
    final all = rows.indexed.toList()
      ..sort((a, b) {
        final c = Comparable.compare(a.$2[by] as Comparable, b.$2[by] as Comparable);
        final d = c != 0 ? c : a.$1.compareTo(b.$1); // urutan masuk bila waktunya sama
        return newest ? -d : d;
      });
    final size = (int.tryParse(r.query['pageSize'] ?? '') ?? 20).clamp(1, 100), page = max(1, int.tryParse(r.query['page'] ?? '') ?? 1);
    return OfflineReply(200, {
      'data': [for (final x in all.skip((page - 1) * size).take(size)) view(x.$2)],
      'meta': {'page': page, 'pageSize': size, 'total': all.length},
    });
  }

  Future<OfflineReply> _route(OfflineRequest r) async {
    final parts = r.path.split('/').where((e) => e.isNotEmpty).toList();
    if (parts case ['health']) return const OfflineReply(200, {'ok': true});
    final b = r.body;
    final session = r.token == null ? null : _t('sessions').where((s) => s['access'] == r.token).firstOrNull;
    final me = session == null ? null : _byId('users', session['userId']);

    // Tanpa masuk
    switch ((r.method, parts)) {
      case ('POST', ['auth', final step]):
        final reply = _auth(step, b, me);
        if (reply != null) return reply;
      case ('GET', ['species']):
        return _list(r, _t('species'), _vSpecies, by: 'name', newest: false);
      case ('GET', ['care-items']):
        return _list(r, _t('careItems'), (x) => x, by: 'sortOrder', newest: false);
      case ('GET', ['packages']):
        return _list(r, _t('packages').where((p) => _visible(p, me) && p['status'] == 'OPEN'), _vPackage);
      case ('GET', ['listings']):
        return _list(r, _t('listings').where((l) => l['status'] == 'OPEN'), _vListing);
    }

    if (me == null) throw OfflineError(401, 'UNAUTHENTICATED', 'Anda perlu masuk lagi.');
    final uid = '${me['id']}';
    void role(List<String> allowed) {
      if (!allowed.contains(me['role'])) _forbidden();
    }

    switch ((r.method, parts)) {
      case ('GET', ['me']):
        return _ok(_vUser(me));
      case ('POST', ['demo', 'switch-role']):
        if (me['isDemo'] != true) _forbidden('Ganti peran hanya tersedia untuk akun contoh.');
        final to = _one(b, 'role', ['INVESTOR', 'FARMER', 'BUYER']);
        _t('sessions').remove(session);
        return _ok(_enter(_t('users').firstWhere((u) => u['isDemo'] == true && u['role'] == to)));
      case ('POST', ['me', 'verification']):
        role(['FARMER']);
        if (me['verificationStatus'] == 'VERIFIED') _state('Akun Anda sudah terverifikasi.');
        final ktp = _uploads({'k': [b['ktpUploadId']]}, 'k', uid).single;
        final id = _text(b, 'idNumber', min: 16, max: 16), account = _text(b, 'bankAccount', min: 5, max: 30);
        final bank = _text(b, 'bankName', min: 2, max: 80), holder = _text(b, 'bankHolder', min: 2, max: 100);
        // Hanya empat angka terakhir yang disimpan: tidak ada pengelola yang perlu melihatnya di HP ini.
        me.addAll({
          'idNumberLast4': id.substring(12), 'bankAccountLast4': account.substring(max(0, account.length - 4)), //
          'bankName': bank, 'bankHolder': holder, 'ktpUploadId': ktp, 'verificationStatus': 'VERIFIED',
        });
        return _ok(_vUser(me));
      case ('POST', ['uploads']):
        return _upload(r, uid);

      // Lahan
      case ('GET', ['lands']):
        role(['FARMER', 'INVESTOR']);
        return _list(r, _t('lands').where((l) => l['ownerId'] == uid), (l) => _vLand(l, own: true));
      case ('POST', ['lands']):
        role(['FARMER', 'INVESTOR']);
        final l = _add('lands', {
          ..._landInput(b, uid),
          'ownerId': uid, 'purpose': me['role'] == 'FARMER' ? 'PARTNER' : 'OWN_SERVICE', 'status': 'DRAFT', 'rejectionReason': null, //
        });
        return _ok(_vLand(l, own: true), 201);
      case ('PATCH', ['lands', final id]):
        final l = _ownLand(id, uid);
        if (l['status'] != 'DRAFT' && l['status'] != 'REJECTED') _state('Lahan yang sedang ditinjau atau sudah lolos tidak bisa diubah.');
        final merged = _landInput({...l, ...b}, uid);
        l.addAll(merged);
        return _ok(_vLand(l, own: true));
      case ('POST', ['lands', final id, 'submit']):
        final l = _ownLand(id, uid);
        if (l['status'] != 'DRAFT' && l['status'] != 'REJECTED') _state('Lahan ini sudah diajukan atau sudah lolos verifikasi.');
        l.addAll({'status': 'VERIFIED', 'rejectionReason': null});
        return _ok(_vLand(l, own: true));

      // Penanam
      case ('POST', ['investments', 'quote']):
        role(['INVESTOR']);
        final (p, input) = _order(b, me);
        final n = input['treeCount'] as int;
        return _ok({
          ..._quote(p, input),
          'projectionLow': (p['projectionLowPerTree'] as int) * n, 'projectionHigh': (p['projectionHighPerTree'] as int) * n, //
          'disclaimer': _disclaimer,
        });
      case ('POST', ['investments']):
        role(['INVESTOR']);
        final (p, input) = _order(b, me);
        if (b['agree'] != true) _invalid('Anda perlu menyetujui perjanjian sebelum memesan.');
        p['availableSlots'] = (p['availableSlots'] as int) - (input['treeCount'] as int);
        if (p['availableSlots'] == 0) p['status'] = 'FULL';
        final i = _add('investments', {
          'code': _code(), 'investorId': uid, 'packageId': p['id'], ...input, ..._quote(p, input), 'status': 'PENDING_PAYMENT', //
          for (final k in ['shareInvestorPct', 'shareFarmerPct', 'sharePlatformPct']) k: p[k],
          'escrowBalance': 0, 'agreedAt': _nowIso, 'paidAt': null, 'plantedAt': null,
        });
        return _ok(_vInvestment(i), 201);
      case ('GET', ['investments']):
        role(['INVESTOR', 'FARMER']);
        return _list(r, _t('investments').where((i) => _mayRead(i, me) && (r.query['status'] == null || i['status'] == r.query['status'])),
            _vInvestment);
      case ('GET', ['investments', final id]):
        return _ok(_vInvestment(_investment(id, me)));
      case ('GET', ['investments', final id, 'trees']):
        _investment(id, me);
        return _list(r, _t('trees').where((t) => t['investmentId'] == id), _vTree, by: 'seq', newest: false);
      case ('GET', ['investments', final id, 'reports']):
        _investment(id, me);
        return _list(r, _t('reports').where((x) => x['investmentId'] == id), _vReport);
      case ('GET', ['investments', final id, 'ledger']):
        _investment(id, me);
        return _list(r, _t('ledger').where((x) => x['investmentId'] == id), (x) => x);
      case ('POST', ['investments', final id, 'pay-simulated']):
        final i = _investment(id, me);
        if (i['investorId'] != uid) _forbidden();
        if (i['status'] == 'CANCELLED') _state('Investasi ini sudah dibatalkan dan tidak bisa dibayar.');
        if (i['status'] == 'PENDING_PAYMENT') _pay(i);
        return _ok(_vInvestment(i));
      case ('POST', ['investments', final id, 'cancel']):
        final i = _investment(id, me);
        if (i['investorId'] != uid) _forbidden();
        if (i['status'] != 'PENDING_PAYMENT') _state('Hanya investasi yang belum dibayar yang bisa dibatalkan.');
        i['status'] = 'CANCELLED';
        final p = _byId('packages', i['packageId'])!;
        p['availableSlots'] = (p['availableSlots'] as int) + (i['treeCount'] as int);
        if (p['status'] == 'FULL') p['status'] = 'OPEN';
        return _ok(_vInvestment(i));
      case ('GET', ['trees', final id]):
        final t = _need('trees', id, 'Pohon');
        _investment(t['investmentId'], me);
        final reports = _t('reports')
            .where((x) => x['treeId'] == id || (x['treeId'] == null && x['investmentId'] == t['investmentId']))
            .toList()
          ..sort((x, y) => '${y['createdAt']}'.compareTo('${x['createdAt']}'));
        return _ok({..._vTree(t), 'reports': [for (final x in reports) _vReport(x)]});
      case ('GET', ['me', 'portfolio']):
        role(['INVESTOR']);
        return _ok(_portfolio(uid));

      // Petani
      case ('GET', ['tasks']):
        role(['FARMER']);
        final mine = _t('tasks').where((t) => t['farmerId'] == uid && (r.query['status'] == null || t['status'] == r.query['status']));
        return _list(r, mine, _vTask, by: 'dueDate', newest: false);
      case ('POST', ['tasks', final id, 'done']):
        role(['FARMER']);
        final t = _need('tasks', id, 'Tugas');
        if (t['farmerId'] != uid) _forbidden();
        if (t['status'] != 'DONE') t.addAll({'status': 'DONE', 'doneAt': _nowIso});
        return _ok(_vTask(t));
      case ('GET', ['reports']):
        role(['FARMER']);
        return _list(r, _t('reports').where((x) => x['farmerId'] == uid), _vReport);
      case ('POST', ['reports']):
        role(['FARMER']);
        return _createReport(b, uid);
      case ('PATCH', ['reports', final id]):
        role(['FARMER']);
        final x = _need('reports', id, 'Laporan');
        if (x['farmerId'] != uid) _forbidden();
        if (x['status'] != 'NEEDS_REVISION') _state('Laporan hanya bisa diubah bila pengelola meminta perbaikan.');
        x.addAll(_reportInput({...x, ...b}, uid, x['investmentId']));
        _approve(x);
        return _ok(_vReport(x));
      case ('GET', ['harvests']):
        role(['FARMER']);
        return _list(r, _t('harvests').where((h) => h['farmerId'] == uid), _vHarvest, by: 'harvestedAt');
      case ('POST', ['harvests']):
        role(['FARMER']);
        return _createHarvest(b, uid);
      case ('POST', ['listings']):
        role(['FARMER']);
        final h = _need('harvests', b['harvestId'], 'Panen');
        if (h['farmerId'] != uid) _forbidden('Panen ini bukan milik Anda.');
        if (_t('listings').any((l) => l['harvestId'] == h['id'])) _conflict('Panen ini sudah dijual di Pasar.');
        final l = _add('listings', {
          'harvestId': h['id'], 'sellerId': uid, 'title': _text(b, 'title', min: 3, max: 120), 'quantity': h['quantity'], //
          'availableQuantity': h['quantity'], 'pricePerUnit': _num(b, 'pricePerUnit', above: true, whole: true),
          'shippingNote': _text(b, 'shippingNote', min: 0, or: ''), 'status': 'OPEN',
          'photoUploadId': b['photoId'] == null ? null : _uploads({'k': [b['photoId']]}, 'k', uid).single,
        });
        return _ok(_vListing(l), 201);

      // Pasar
      case ('GET', ['orders']):
        return _list(r, _t('orders').where((o) => o['buyerId'] == uid || o['sellerId'] == uid), _vOrder);
      case ('POST', ['orders']):
        role(['BUYER']);
        final q = _num(b, 'quantity', above: true, whole: true), address = _text(b, 'shippingAddress', min: 5);
        final l = _need('listings', b['listingId'], 'Hasil panen');
        if (l['status'] != 'OPEN') _state('Hasil panen ini sudah habis atau ditutup.');
        if (q > (l['availableQuantity'] as num)) {
          _conflict('Stok tersisa hanya ${l['availableQuantity']}. Kurangi jumlah pesanan lalu coba lagi.');
        }
        l['availableQuantity'] = (l['availableQuantity'] as num) - q;
        if (l['availableQuantity'] == 0) l['status'] = 'SOLD';
        final o = _add('orders', {
          'listingId': l['id'], 'buyerId': uid, 'sellerId': l['sellerId'], 'quantity': q, 'total': q * (l['pricePerUnit'] as num), //
          'status': 'PENDING', 'shippingAddress': address, 'completedAt': null,
        });
        return _ok(_vOrder(o), 201);
      case ('POST', ['orders', final id, final step]):
        return _ok(_vOrder(_orderStep(_need('orders', id, 'Pesanan'), step, uid)));
      case ('GET', ['demands']):
        role(['BUYER', 'FARMER']);
        return _list(r, _t('demands').where((d) => me['role'] == 'BUYER' ? d['buyerId'] == uid : d['status'] == 'OPEN'), _vDemand);
      case ('POST', ['demands']):
        role(['BUYER']);
        final type = _one(b, 'type', ['ONE_TIME', 'REGULAR']);
        final d = _add('demands', {
          'buyerId': uid, 'type': type, 'commodity': _text(b, 'commodity', min: 2, max: 120), //
          'productType': _one(b, 'productType', _products), 'volume': _num(b, 'volume', above: true), 'unit': _text(b, 'unit', max: 20),
          'intensity': type == 'REGULAR' ? _text(b, 'intensity', max: 120) : null,
          'targetPrice': _num(b, 'targetPrice', above: true, whole: true),
          'specification': _text(b, 'specification', min: 0, max: 1000, or: ''), 'status': 'OPEN',
        });
        return _ok(_vDemand(d), 201);
      case ('POST', ['demands', final id, 'close']):
        role(['BUYER']);
        final d = _need('demands', id, 'Permintaan');
        if (d['buyerId'] != uid) _forbidden();
        if (d['status'] == 'CLOSED') _state('Permintaan ini sudah ditutup.');
        d['status'] = 'CLOSED';
        return _ok(_vDemand(d));
      case ('POST', ['auth', 'change-password']):
        if (me['isDemo'] == true) _sharedAccount();
        if (!_passwordOk(me, _text(b, 'currentPassword', max: 200))) {
          throw OfflineError(400, 'WRONG_PASSWORD', 'Kata sandi saat ini salah. Periksa lagi lalu coba ulang.');
        }
        me['password'] = hashPassword(_newPassword(b, 'newPassword'), _bytes(16));
        _t('sessions').removeWhere((s) => s['userId'] == uid && s != session);
        return const OfflineReply(204, null);
    }
    throw OfflineError(404, 'NOT_FOUND', 'Data tidak ditemukan. Mungkin sudah dihapus.');
  }

  // ---------- masuk dan kata sandi ----------

  static Never _sharedAccount() => throw OfflineError(
      409, 'DEMO_ACCOUNT', 'Kata sandi akun bersama ini tidak bisa diubah. Daftar akun sendiri untuk memakai fitur ini.');

  static String _newPassword(Json b, String k) {
    final v = b[k];
    if (v is! String || v.length < 8 || v.length > 200) _invalid('Kata sandi paling sedikit 8 karakter.');
    return v;
  }

  Json _enter(Json user) {
    final s = {'access': _token(), 'refresh': _token(), 'userId': user['id']};
    _t('sessions').add(s);
    return {'user': _vUser(user), 'accessToken': s['access'], 'refreshToken': s['refresh']};
  }

  /// Null: bukan langkah tanpa masuk (misalnya ganti kata sandi).
  OfflineReply? _auth(String step, Json b, Json? me) {
    Json? byEmail(String e) => _t('users').where((u) => u['email'] == e).firstOrNull;
    switch (step) {
      case 'login':
        final u = byEmail('${b['email']}'.trim().toLowerCase());
        if (u == null || !_passwordOk(u, '${b['password']}')) {
          throw OfflineError(401, 'UNAUTHENTICATED', 'Email atau kata sandi salah. Periksa lagi lalu coba masuk.');
        }
        return _ok(_enter(u));
      case 'register':
        final email = _email(b);
        final row = {
          'name': _text(b, 'name', min: 2, max: 100), 'email': email, 'phone': _text(b, 'phone', min: 8, max: 20), //
          'role': _one(b, 'role', ['INVESTOR', 'FARMER', 'BUYER']), 'verificationStatus': 'UNSUBMITTED', 'isDemo': false,
        };
        final password = _newPassword(b, 'password');
        if (byEmail(email) != null) _conflict('Email ini sudah terdaftar. Silakan masuk, atau pakai email lain.');
        return _ok(_enter(_add('users', {...row, 'password': hashPassword(password, _bytes(16))})), 201);
      case 'refresh':
        final s = _t('sessions').where((s) => s['refresh'] == b['refreshToken']).firstOrNull;
        if (s == null) throw OfflineError(401, 'UNAUTHENTICATED', 'Sesi Anda sudah berakhir. Silakan masuk lagi.');
        s.addAll({'access': _token(), 'refresh': _token()});
        return _ok({'accessToken': s['access'], 'refreshToken': s['refresh']});
      case 'logout':
        _t('sessions').removeWhere((s) => s['refresh'] == b['refreshToken']);
        return const OfflineReply(204, null);
      case 'forgot-password':
        final u = byEmail(_email(b));
        if (u == null) return _ok({'sent': true}, 202);
        if (u['isDemo'] == true) _sharedAccount();
        final code = '${_random.nextInt(1000000)}'.padLeft(6, '0');
        _codes['${u['id']}'] = (code: code, until: now().add(const Duration(minutes: 15)), tries: 0);
        return _ok({'sent': true, 'demoCode': code}, 202);
      case 'reset-password':
        final u = byEmail(_email(b));
        if (u?['isDemo'] == true) _sharedAccount();
        final password = _newPassword(b, 'password');
        final id = '${u?['id']}';
        final c = _codes[id];
        if (c == null || now().isAfter(c.until) || c.tries >= 5 || c.code != '${b['code']}'.trim()) {
          if (c != null) _codes[id] = (code: c.code, until: c.until, tries: c.tries + 1);
          throw OfflineError(400, 'INVALID_CODE', 'Kode salah atau sudah tidak berlaku. Minta kode baru lalu coba lagi.');
        }
        _codes.remove(id);
        u!['password'] = hashPassword(password, _bytes(16));
        _t('sessions').removeWhere((s) => s['userId'] == id);
        return const OfflineReply(204, null);
    }
    return null;
  }

  Future<OfflineReply> _upload(OfflineRequest r, String uid) async {
    final f = r.file;
    if (f == null || f.isEmpty) _invalid('Berkas wajib disertakan.');
    if (f.length > _maxUpload) _invalid('Ukuran berkas maksimal 8 MB.');
    final visibility = _one(r.body, 'visibility', ['PUBLIC', 'PRIVATE']);
    bool starts(List<int> h, [int at = 0]) => f.length >= at + h.length && [for (var i = 0; i < h.length; i++) f[at + i] == h[i]].every((e) => e);
    final ext = starts([0xff, 0xd8, 0xff])
        ? 'jpg'
        : starts([0x89, 0x50, 0x4e, 0x47])
            ? 'png'
            : starts([0x52, 0x49, 0x46, 0x46]) && starts([0x57, 0x45, 0x42, 0x50], 8)
                ? 'webp'
                : _invalid('Jenis berkas tidak didukung. Gunakan JPG, PNG, atau WEBP.');
    final u = _add('uploads', {'ownerId': uid, 'visibility': visibility, 'blob': await _store!.putBlob('offline', f, ext)});
    return _ok({'id': u['id'], 'url': _url(u['id'])}, 201);
  }

  // ---------- lahan ----------

  Json _ownLand(String id, String uid) {
    final l = _need('lands', id, 'Lahan');
    if (l['ownerId'] != uid) _forbidden();
    return l;
  }

  Json _landInput(Json b, String uid) {
    final elevation = _num(b, 'elevationM', min: -10, max: 5000, whole: true);
    final docs = b['documents'] ?? const [];
    if (docs is! List) _invalid();
    _uploads({'k': [for (final d in docs) d is Map ? d['uploadId'] : null]}, 'k', uid, max: 10);
    return {
      for (final (k, max) in [('name', 120), ('province', 80), ('regency', 80), ('district', 80), ('address', 300), ('soilType', 120)])
        k: _text(b, k, max: max),
      'areaHa': _num(b, 'areaHa', above: true, max: 10000),
      'elevationM': elevation,
      'zone': elevation < 400 ? 'RENDAH' : (elevation < 700 ? 'MENENGAH' : 'TINGGI'),
      'soilPh': _numOrNull(b, 'soilPh', max: 14),
      'lat': _num(b, 'lat', min: -90, max: 90),
      'lng': _num(b, 'lng', min: -180, max: 180),
      'access': _text(b, 'access', min: 0, or: ''),
      'infrastructure': b['infrastructure'] is List ? b['infrastructure'] : const [],
      'existingTrees': '${b['existingTrees'] ?? ''}',
      'photoIds': _uploads(b, 'photoIds', uid, max: 10),
      'documents': docs,
    };
  }

  // ---------- penanam ----------

  bool _visible(Json p, Json? me) =>
      p['status'] != 'DRAFT' && (p['reservedForUserId'] == null || p['reservedForUserId'] == me?['id']);

  bool _mayRead(Json i, Json me) => i['investorId'] == me['id'] || _byId('packages', i['packageId'])!['farmerId'] == me['id'];

  Json _investment(Object? id, Json me) {
    final i = _need('investments', id, 'Investasi');
    if (!_mayRead(i, me)) _forbidden('Investasi ini bukan milik Anda.');
    return i;
  }

  /// Paket yang boleh dipesan dan isian yang sudah diperiksa.
  (Json, Json) _order(Json b, Json me) {
    final input = {
      'treeCount': _num(b, 'treeCount', min: 1, max: 100000, whole: true),
      'spacing': _text(b, 'spacing', max: 20),
      'fertilizerPlan': _one(b, 'fertilizerPlan', _fertilizer.keys.toList()),
      'carePlan': _one(b, 'carePlan', _care.keys.toList()),
      'harvestMethod': _one(b, 'harvestMethod', ['SEKALIGUS', 'BERTAHAP']),
    };
    final p = _need('packages', b['packageId'], 'Paket tanam');
    if (!_visible(p, me)) throw OfflineError(404, 'NOT_FOUND', 'Paket tanam tidak ditemukan.');
    if (p['status'] == 'FULL') _conflict('Paket ini sudah penuh. Pilih paket lain.');
    if (p['status'] != 'OPEN') _state('Paket ini sudah ditutup. Pilih paket lain.');
    final n = input['treeCount'] as int;
    if (n < (p['minTrees'] as int)) _invalid('Jumlah pohon paling sedikit ${p['minTrees']} untuk paket ini.');
    if (!(p['spacingOptions'] as List).contains(input['spacing'])) {
      _invalid('Jarak tanam harus salah satu dari: ${(p['spacingOptions'] as List).join(', ')}.');
    }
    if (n > (p['availableSlots'] as int)) {
      _conflict('Slot tersisa hanya ${p['availableSlots']} pohon. Kurangi jumlah pohon lalu coba lagi.');
    }
    return (p, input);
  }

  String _code() {
    const letters = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    while (true) {
      final c = 'NDR-${[for (var i = 0; i < 6; i++) letters[_random.nextInt(letters.length)]].join()}';
      if (!_t('investments').any((i) => i['code'] == c)) return c;
    }
  }

  void _pay(Json i) {
    final p = _byId('packages', i['packageId'])!, sp = _byId('species', p['speciesId'])!['name'], n = i['treeCount'] as int;
    i.addAll({'status': 'FUNDED', 'paidAt': _nowIso, 'escrowBalance': i['subtotal']});
    _ledger('DEPOSIT', i['total'], investmentId: i['id'], userId: i['investorId'], note: 'Setoran dana titipan ${i['code']} (simulasi)');
    _ledger('MANAGEMENT_FEE', i['managementFee'], investmentId: i['id'], note: 'Biaya manajemen 5% untuk ${i['code']}');
    for (var k = 1; k <= n; k++) {
      _add('trees', {
        'code': '${i['code']}-${'$k'.padLeft(3, '0')}', 'investmentId': i['id'], 'seq': k, 'status': 'PLANNED', 'lat': null, 'lng': null, //
        'plantedAt': null, 'latestHeightCm': null, 'latestDiameterCm': null, 'latestPhotoUploadId': null,
      });
    }
    for (final (title, activity, days, how) in [
      (
        'Tanam $n pohon $sp', 'PENANAMAN', 14, //
        'Siapkan lubang tanam dengan jarak ${i['spacing']} meter, tanam bibit, lalu kirim laporan dengan foto. Catat lokasi tiap pohon bila memungkinkan.'
      ),
      (
        'Pupuk pertama $sp', 'PEMUPUKAN', 45, //
        'Beri pupuk sesuai paket ${'${i['fertilizerPlan']}'.toLowerCase()}. Tulis nama pupuk dan takarannya di laporan.'
      ),
      ('Ukur tinggi dan diameter $sp', 'PENGUKURAN', 90, 'Ukur tinggi pohon dan diameter batang setinggi dada, lalu foto pohonnya.'),
    ]) {
      _add('tasks', {
        'investmentId': i['id'], 'farmerId': p['farmerId'], 'title': title, 'activity': activity, 'instructions': how, //
        'dueDate': _iso(now().add(Duration(days: days))), 'status': 'TODO', 'doneAt': null,
      });
    }
  }

  Json _portfolio(String uid) {
    final mine = _t('investments').where((i) => i['investorId'] == uid).toList();
    final active = {for (final i in mine) if (_active.contains(i['status'])) i['id']};
    int sum(Iterable<Json> rows, String k) => rows.fold(0, (s, x) => s + (x[k] as num).round());
    return {
      'totalInvested': sum(mine.where((i) => i['status'] != 'PENDING_PAYMENT' && i['status'] != 'CANCELLED'), 'total'),
      'activeTrees': _t('trees').where((t) => active.contains(t['investmentId']) && t['status'] != 'DEAD' && t['status'] != 'HARVESTED').length,
      'activeInvestments': active.length,
      'totalPayout': sum(_t('ledger').where((e) => e['type'] == 'PAYOUT_INVESTOR' && e['userId'] == uid), 'amount'),
      'escrowBalance': sum(mine, 'escrowBalance'),
    };
  }

  // ---------- petani ----------

  static const _active = ['FUNDED', 'PLANTING', 'GROWING', 'HARVESTED'];
  static const _products = ['BUAH', 'KAYU', 'LAIN'];
  static const _conditions = ['BAIK', 'CUKUP', 'BURUK'];

  Json _reportInput(Json b, String uid, Object? investmentId) {
    final tree = b['treeId'];
    if (tree != null && _byId('trees', tree)?['investmentId'] != investmentId) {
      _invalid('Pohon yang dipilih bukan bagian dari investasi ini.');
    }
    if ((b['lat'] == null) != (b['lng'] == null)) _invalid('Lokasi belum lengkap. Catat ulang lokasinya.');
    return {
      'treeId': tree,
      'activity': _one(b, 'activity', ['PENANAMAN', 'PEMUPUKAN', 'PERAWATAN', 'PENGENDALIAN_HAMA', 'PENGUKURAN', 'PANEN']),
      'occurredAt': _when(b, 'occurredAt'),
      'notes': _text(b, 'notes', min: 0, max: 2000, or: ''),
      'heightCm': _numOrNull(b, 'heightCm', above: true, max: 10000),
      'diameterCm': _numOrNull(b, 'diameterCm', above: true, max: 1000),
      for (final k in ['condition', 'leafCondition', 'stemCondition']) k: b[k] == null ? null : _one(b, k, _conditions),
      'hasFlower': b['hasFlower'] == true,
      'hasFruit': b['hasFruit'] == true,
      for (final k in ['inputName', 'inputDose']) k: b[k] == null ? null : _text(b, k, min: 0, max: 120),
      'lat': _numOrNull(b, 'lat', min: -90, max: 90),
      'lng': _numOrNull(b, 'lng', min: -180, max: 180),
      'photoIds': _uploads(b, 'photoIds', uid),
    };
  }

  OfflineReply _createReport(Json b, String uid) {
    final clientId = _text(b, 'clientId', min: 36, max: 36);
    final old = _t('reports').where((x) => x['clientId'] == clientId).firstOrNull;
    if (old != null) return old['farmerId'] == uid ? _ok(_vReport(old)) : _conflict('Kode laporan ini sudah dipakai. Buat laporan baru.');
    final i = _need('investments', b['investmentId'], 'Investasi');
    if (_byId('packages', i['packageId'])!['farmerId'] != uid) _forbidden('Investasi ini tidak Anda kerjakan.');
    if (!_active.contains(i['status'])) _state('Investasi ini belum dibayar atau sudah selesai, jadi belum bisa dilaporkan.');
    final x = _add('reports', {
      'clientId': clientId, 'investmentId': i['id'], 'farmerId': uid, ..._reportInput(b, uid, i['id']), //
      'status': 'SUBMITTED', 'reviewNote': null, 'recommendation': null,
    });
    _approve(x);
    return _ok(_vReport(x), 201);
  }

  void _approve(Json r) {
    r.addAll({'status': 'APPROVED', 'reviewNote': null});
    final i = _byId('investments', r['investmentId'])!;
    final trees = _t('trees').where((t) => r['treeId'] == null ? t['investmentId'] == i['id'] : t['id'] == r['treeId']);
    final photo = (r['photoIds'] as List).firstOrNull;
    if (r['activity'] == 'PENANAMAN' && (i['status'] == 'FUNDED' || i['status'] == 'PLANTING')) {
      i.addAll({'status': 'GROWING', 'plantedAt': i['plantedAt'] ?? r['occurredAt']});
    }
    for (final t in trees) {
      if (r['activity'] == 'PENANAMAN' && t['status'] == 'PLANNED') t.addAll({'status': 'ALIVE', 'plantedAt': r['occurredAt']});
      if (r['activity'] == 'PENGUKURAN') {
        if (r['heightCm'] != null) t['latestHeightCm'] = r['heightCm'];
        if (r['diameterCm'] != null) t['latestDiameterCm'] = r['diameterCm'];
      }
      if (photo != null) t['latestPhotoUploadId'] = photo;
      if (r['treeId'] != null && r['lat'] != null && t['lat'] == null) t.addAll({'lat': r['lat'], 'lng': r['lng']});
    }
    _release(i, 'PLANTING');
    _release(i, 'GROWING');
  }

  OfflineReply _createHarvest(Json b, String uid) {
    final row = {
      'packageId': b['packageId'], 'farmerId': uid, 'productType': _one(b, 'productType', _products), //
      'quantity': _num(b, 'quantity', above: true, whole: true), 'unit': _text(b, 'unit', max: 20),
      'harvestedAt': _when(b, 'harvestedAt'), 'notes': _text(b, 'notes', min: 0, max: 1000, or: ''),
    };
    final p = _need('packages', b['packageId'], 'Paket tanam');
    if (p['farmerId'] != uid) _forbidden('Paket ini tidak Anda kerjakan.');
    final joined = _t('investments').where((i) => i['packageId'] == p['id'] && (i['status'] == 'GROWING' || i['status'] == 'HARVESTED')).toList();
    if (joined.isEmpty) _state('Belum ada pohon yang tumbuh pada paket ini, jadi panen belum bisa dicatat.');
    final h = _add('harvests', row);
    for (final i in joined) {
      _t('harvestInvestments').add({'harvestId': h['id'], 'investmentId': i['id']});
      i['status'] = 'HARVESTED';
      _release(i, 'PRE_HARVEST');
    }
    return _ok(_vHarvest(h), 201);
  }

  // ---------- pesanan dan bagi hasil ----------

  Json _orderStep(Json o, String step, String uid) {
    final seller = o['sellerId'] == uid, buyer = o['buyerId'] == uid;
    switch (step) {
      case 'confirm' || 'ship':
        if (!seller) _forbidden('Hanya penjual yang bisa melakukan ini.');
        final confirm = step == 'confirm';
        if (o['status'] != (confirm ? 'PENDING' : 'CONFIRMED')) {
          _state(confirm ? 'Pesanan hanya bisa dikonfirmasi saat masih menunggu.' : 'Pesanan harus dikonfirmasi dulu sebelum dikirim.');
        }
        o['status'] = confirm ? 'CONFIRMED' : 'SHIPPED';
      case 'complete':
        if (!buyer) _forbidden('Hanya pembeli yang bisa menyelesaikan pesanan.');
        if (o['status'] == 'COMPLETED') return o;
        if (o['status'] != 'SHIPPED') _state('Pesanan baru bisa diselesaikan setelah dikirim penjual.');
        o.addAll({'status': 'COMPLETED', 'completedAt': _nowIso});
        _share(o);
      case 'cancel':
        if (!buyer && !seller) _forbidden();
        if (o['status'] != 'PENDING' && o['status'] != 'CONFIRMED') _state('Pesanan yang sudah dikirim, selesai, atau batal tidak bisa dibatalkan.');
        o['status'] = 'CANCELLED';
        final l = _byId('listings', o['listingId'])!;
        l['availableQuantity'] = (l['availableQuantity'] as num) + (o['quantity'] as num);
        if (l['status'] == 'SOLD') l['status'] = 'OPEN';
      default:
        throw OfflineError(404, 'NOT_FOUND', 'Data tidak ditemukan. Mungkin sudah dihapus.');
    }
    return o;
  }

  /// Komisi 5%, sisanya menurut persentase tiap investasi dan jumlah pohon. Sisa pembulatan ke NANDUR.
  void _share(Json o) {
    final l = _byId('listings', o['listingId'])!;
    final gross = (o['total'] as num).round(), commission = _pct(gross, 5), net = gross - commission;
    final links = _t('harvestInvestments');
    final joined = [for (final x in links) if (x['harvestId'] == l['harvestId']) _byId('investments', x['investmentId'])!];
    final trees = joined.fold(0, (s, i) => s + (i['treeCount'] as int));
    final label = 'penjualan "${l['title']}"';
    _ledger('SALE_COMMISSION', commission, orderId: o['id'], note: 'Komisi 5% dari $label');
    var farmerPart = BigInt.zero, paid = 0;
    final denom = BigInt.from(max(1, trees) * 100);
    for (final i in joined) {
      final base = BigInt.from(net) * BigInt.from(i['treeCount'] as int);
      farmerPart += base * BigInt.from(i['shareFarmerPct'] as int);
      final part = (base * BigInt.from(i['shareInvestorPct'] as int) ~/ denom).toInt();
      paid += part;
      _ledger('PAYOUT_INVESTOR', part, orderId: o['id'], investmentId: i['id'], userId: i['investorId'], note: 'Bagi hasil penanam dari $label');
    }
    final farmer = (farmerPart ~/ denom).toInt();
    _ledger('PAYOUT_FARMER', farmer, orderId: o['id'], userId: o['sellerId'], note: 'Bagi hasil Cultivator Online dari $label');
    _ledger('PAYOUT_PLATFORM', net - farmer - paid, orderId: o['id'], note: 'Bagian NANDUR dari $label (termasuk sisa pembulatan)');

    // Selesai bila semua panennya sudah habis terjual dan tidak ada pesanan yang masih berjalan.
    for (final i in joined) {
      final harvests = {for (final x in links) if (x['investmentId'] == i['id']) x['harvestId']};
      final sold = [for (final x in _t('listings')) if (harvests.contains(x['harvestId'])) x];
      final ids = {for (final x in sold) x['id']};
      final open = _t('orders').any((x) => ids.contains(x['listingId']) && ['PENDING', 'CONFIRMED', 'SHIPPED'].contains(x['status']));
      if (sold.length == harvests.length && sold.every((x) => x['availableQuantity'] == 0) && !open && i['status'] == 'HARVESTED') {
        i['status'] = 'COMPLETED';
      }
    }
  }
}

class OfflineRequest {
  const OfflineRequest(this.method, this.path, {this.query = const {}, this.body = const {}, this.token, this.file});
  final String method, path;
  final Map<String, String> query;
  final Json body;
  final String? token;
  final Uint8List? file;
}

class OfflineReply {
  const OfflineReply(this.status, this.body);
  final int status;
  final Json? body;
}

class OfflineError implements Exception {
  OfflineError(this.status, this.code, this.message);
  final int status;
  final String code, message;
}
