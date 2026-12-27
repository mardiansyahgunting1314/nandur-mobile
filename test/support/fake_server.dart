import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/device.dart';

/// Server tiruan sesuai docs/KONTRAK-API.md, cukup untuk alur yang diuji.
class FakeServer {
  FakeServer() {
    client = MockClient(_handle);
  }

  late final MockClient client;
  static final base = Uri.parse('https://api.uji.test/v1');

  // Pengguna contoh (data fiktif).
  static const farmer = {'id': 'u-petani', 'name': 'Petani Contoh', 'email': 'petani@nandur.test', 'role': 'FARMER', 'demo': true};
  static const investor = {'id': 'u-penanam', 'name': 'Penanam Contoh', 'email': 'demo@nandor.com', 'role': 'INVESTOR', 'demo': true};
  static const buyer = {'id': 'u-pembeli', 'name': 'Pembeli Contoh', 'email': 'pembeli@nandur.test', 'role': 'BUYER', 'demo': true};
  /// Petani bukan demo: bisa ganti kata sandi dan mengajukan verifikasi.
  static const plainFarmer = {'id': 'u-tani', 'name': 'Tani Contoh', 'email': 'tani@contoh.test', 'role': 'FARMER', 'demo': false};
  final Map<String, Map<String, dynamic>> users = {
    for (final u in [farmer, investor, buyer, plainFarmer]) u['id'] as String: Map<String, dynamic>.of(u),
  };

  bool offline = false;
  int _seq = 0;
  final Map<String, String> access = {}; // token -> userId
  final Map<String, String> refresh = {}; // token -> userId
  final Set<String> usedRefresh = {};
  bool rejectRefresh = false;
  bool refreshUnreachable = false;
  int refreshCalls = 0;
  Duration refreshDelay = Duration.zero;

  int uploadCalls = 0;
  int uploadsStored = 0;
  int? failUploadNumber; // unggahan ke-n gagal jaringan (sekali)
  bool loseReportResponseOnce = false;
  int? reportError; // status yang dipaksa untuk POST /reports
  final List<Map<String, dynamic>> reports = [];
  final List<String> doneTasks = [];
  final List<String> log = [];

  String taskActivity = 'PEMUPUKAN';

  // Lupa kata sandi (docs/KONTRAK-API.md): jawaban sama untuk email terdaftar atau tidak.
  String resetCode = '482913';
  bool demoMode = true;
  int forgotCalls = 0;
  int? forgotLimitAfter;
  final Map<String, String> passwords = {'tani@contoh.test': 'lama12345'};
  final List<Map<String, dynamic>> lands = [];
  final List<Map<String, dynamic>> demands = [
    {'id': 'd-0', 'type': 'REGULAR', 'commodity': 'Alpukat mentega', 'productType': 'BUAH', 'volume': 200, 'unit': 'kg',
      'intensity': 'Setiap bulan', 'targetPrice': 18000, 'specification': 'Ukuran sedang', 'status': 'OPEN', 'buyerId': 'u-other', 'buyerName': 'Toko Buah Contoh'},
  ];
  Map<String, dynamic>? lastVerification;
  Map<String, dynamic>? lastChangePassword;
  final List<Map<String, dynamic>> registered = [];

  /// Kebun tambahan (untuk daftar "Pohon saya").
  final List<Map<String, dynamic>> moreInvestments = [];

  Map<String, dynamic> investmentLike(String id, String species, String land, int trees, String status, int pct) => {
        ...investmentJson,
        'id': id,
        'treeCount': trees,
        'status': status,
        'progressPct': pct,
        'package': {
          ...investmentJson['package'] as Map<String, dynamic>,
          'id': 'pkg-$id',
          'species': {'slug': species.toLowerCase(), 'name': species},
          'land': {'id': 'land-$id', 'name': land, 'regency': 'Wonosobo', 'province': 'Jawa Tengah'},
        },
      };

  Tokens issue(Map<String, dynamic> user) {
    final id = user['id'] as String;
    final a = 'akses-${_seq++}', r = 'segar-${_seq++}';
    access[a] = id;
    refresh[r] = id;
    return Tokens(access: a, refresh: r, userJson: Map<String, dynamic>.from(user));
  }

  void expireAccess() => access.clear();

  Map<String, dynamic> get investmentJson => {
        'id': 'inv-1',
        'code': 'NDR-AAAAAA',
        'treeCount': 8,
        'status': 'GROWING',
        'progressPct': 40,
        'total': 4200000,
        'escrowBalance': 2400000,
        'shareInvestorPct': 50,
        'package': {
          'id': 'pkg-1',
          'title': 'Durian Lereng Timur',
          'pricePerTree': 500000,
          'availableSlots': 100,
          'minTrees': 1,
          'shareInvestorPct': 50,
          'spacingOptions': ['3x3', '4x4'],
          'species': {'slug': 'durian', 'name': 'Durian', 'harvestYearsMin': 5, 'harvestYearsMax': 7},
          'land': {'id': 'land-1', 'name': 'Kebun Lereng Timur', 'regency': 'Wonosobo', 'province': 'Jawa Tengah'},
          'farmer': {'id': 'u-petani', 'name': 'Petani Contoh'},
        },
      };

  List<Map<String, dynamic>> get trees => [
        for (var i = 1; i <= 8; i++)
          {
            'id': 't-$i',
            'code': 'NDR-AAAAAA-00$i',
            'investmentId': 'inv-1',
            'speciesName': 'Durian',
            'status': 'ALIVE',
            'lat': -7.36 + i * 0.0001,
            'lng': 109.9 + (i % 3) * 0.0001,
            'latestHeightCm': 310,
            'latestDiameterCm': 7.8,
          }
      ];

  http.Response _json(int status, Object? body) =>
      http.Response.bytes(utf8.encode(jsonEncode(body)), status, headers: {'content-type': 'application/json'});
  http.Response _ok(Object? data) => _json(200, {'data': data});
  http.Response _err(int status, String code, String message) =>
      _json(status, {'error': {'code': code, 'message': message}});

  Future<http.Response> _handle(http.Request req) async {
    if (offline) throw http.ClientException('tidak ada jaringan');
    final path = req.url.path.replaceFirst('/v1', '');
    log.add('${req.method} $path');
    Map<String, dynamic> body() => req.body.isEmpty ? {} : Map<String, dynamic>.from(jsonDecode(req.body) as Map);

    if (path == '/auth/login') {
      final b = body();
      if (b['email'] == 'demo@nandor.com' && b['password'] == 'password123') {
        final t = issue(investor);
        return _ok({'user': t.userJson, 'accessToken': t.access, 'refreshToken': t.refresh});
      }
      return _err(401, 'UNAUTHENTICATED', 'Email atau kata sandi salah.');
    }
    if (path == '/auth/refresh') {
      refreshCalls++;
      if (refreshDelay > Duration.zero) await Future<void>.delayed(refreshDelay);
      if (refreshUnreachable) throw http.ClientException('putus');
      final token = body()['refreshToken'] as String?;
      if (rejectRefresh || token == null || usedRefresh.contains(token) || !refresh.containsKey(token)) {
        // Pemakaian ulang: semua sesi pengguna dicabut.
        return _err(401, 'UNAUTHENTICATED', 'Sesi tidak berlaku lagi.');
      }
      usedRefresh.add(token);
      final uid = refresh.remove(token)!;
      final t = issue(users[uid]!);
      return _ok({'accessToken': t.access, 'refreshToken': t.refresh});
    }
    if (path == '/auth/logout') return http.Response('', 204);
    if (path == '/auth/forgot-password') {
      forgotCalls++;
      if (forgotLimitAfter != null && forgotCalls > forgotLimitAfter!) {
        return _err(429, 'RATE_LIMITED', 'Terlalu banyak permintaan; coba lagi sebentar');
      }
      final email = body()['email'];
      if (email == 'demo@nandor.com') return _err(409, 'DEMO_ACCOUNT', 'Akun demo bersama tidak bisa diganti kata sandinya.');
      return _json(202, {
        'data': {'sent': true, if (demoMode && passwords.containsKey(email)) 'demoCode': resetCode}
      });
    }
    if (path == '/auth/reset-password') {
      final b = body();
      if (b['code'] is! String) return _err(400, 'VALIDATION_ERROR', 'Kode harus berupa teks.');
      if (b['code'] != resetCode || !passwords.containsKey(b['email'])) {
        return _err(400, 'INVALID_CODE', 'Kode salah atau sudah kedaluwarsa. Minta kode baru.');
      }
      passwords['${b['email']}'] = '${b['password']}';
      return http.Response('', 204);
    }
    if (path == '/auth/register') {
      final b = body();
      registered.add(b);
      final u = {'id': 'u-new', 'name': b['name'], 'email': b['email'], 'phone': b['phone'], 'role': b['role']};
      users['u-new'] = u;
      final t = issue(u);
      return _json(201, {'data': {'user': t.userJson, 'accessToken': t.access, 'refreshToken': t.refresh}});
    }
    if (path == '/care-items') {
      return _ok([
        {'id': 'c-1', 'category': 'PUPUK', 'name': 'Pupuk kandang', 'purpose': 'Menyuburkan tanah', 'benefit': 'Akar lebih kuat',
          'dosage': '5 kg per pohon', 'method': 'Tabur melingkar lalu tutup tanah', 'timing': 'Awal musim hujan', 'priceNote': 'Rp1.500 per kg', 'speciesSlugs': ['durian']},
        {'id': 'c-2', 'category': 'FUNGISIDA', 'name': 'Bubur bordo', 'purpose': 'Mencegah jamur batang', 'benefit': '', 'dosage': '',
          'method': 'Oles di pangkal batang', 'timing': '', 'priceNote': '', 'speciesSlugs': []},
      ]);
    }
    if (req.url.path == '/health') return req.url.host == '192.168.1.10' ? _json(200, {'status': 'ok'}) : _err(404, 'NOT_FOUND', 'x');
    if (path == '/listings') return _ok([]);

    final auth = req.headers['Authorization'] ?? req.headers['authorization'];
    final uid = auth == null ? null : access[auth.replaceFirst('Bearer ', '')];
    if (uid == null) return _err(401, 'UNAUTHENTICATED', 'Anda perlu masuk lagi.');

    if (path == '/demo/switch-role') {
      final role = body()['role'];
      final u = users.values.firstWhere((u) => u['role'] == role);
      access.removeWhere((_, v) => v == uid);
      refresh.removeWhere((_, v) => v == uid);
      final t = issue(u);
      return _ok({'user': t.userJson, 'accessToken': t.access, 'refreshToken': t.refresh});
    }
    if (path == '/me') return _ok(users[uid]);
    if (path == '/auth/change-password') {
      final b = body();
      lastChangePassword = b;
      if (users[uid]!['demo'] == true) return _err(409, 'DEMO_ACCOUNT', 'Akun demo bersama tidak bisa diganti kata sandinya.');
      if (b['currentPassword'] != 'lama12345') return _err(400, 'WRONG_PASSWORD', 'Kata sandi sekarang salah.');
      return http.Response('', 204);
    }
    if (path == '/me/verification') {
      lastVerification = body();
      users[uid]!['verificationStatus'] = 'PENDING';
      return _ok(users[uid]);
    }
    if (path == '/lands' && req.method == 'GET') return _ok(lands.where((l) => l['ownerId'] == uid).toList());
    if (path == '/lands' && req.method == 'POST') {
      final b = body();
      for (final k in const ['name', 'province', 'regency', 'district', 'address', 'soilType']) {
        if (b[k] is! String || (b[k] as String).isEmpty) return _err(400, 'VALIDATION_ERROR', 'Isian $k belum lengkap.');
      }
      if (b['areaHa'] is! num || b['elevationM'] is! int || b['lat'] is! num || b['lng'] is! num) {
        return _err(400, 'VALIDATION_ERROR', 'Angka lahan belum sesuai.');
      }
      lands.add({...b, 'id': 'land-${lands.length + 1}', 'ownerId': uid, 'status': 'DRAFT'});
      return _json(201, {'data': lands.last});
    }
    final landPatch = RegExp(r'^/lands/([^/]+)$').firstMatch(path);
    if (landPatch != null && req.method == 'PATCH') {
      final l = lands.firstWhere((l) => l['id'] == landPatch.group(1));
      if (l['status'] != 'DRAFT' && l['status'] != 'REJECTED') {
        return _err(409, 'INVALID_STATE', 'Lahan yang sedang ditinjau atau sudah lolos tidak bisa diubah.');
      }
      l.addAll(body());
      return _ok(l);
    }
    final submit = RegExp(r'^/lands/([^/]+)/submit$').firstMatch(path);
    if (submit != null) {
      final l = lands.firstWhere((l) => l['id'] == submit.group(1));
      l
        ..['status'] = 'SUBMITTED'
        ..['rejectionReason'] = null;
      return _ok(l);
    }
    if (path == '/demands' && req.method == 'GET') {
      final buyer = users[uid]!['role'] == 'BUYER';
      return _ok(demands.where((d) => buyer ? d['buyerId'] == uid : d['status'] == 'OPEN').toList());
    }
    if (path == '/demands' && req.method == 'POST') {
      final b = body();
      if (b['targetPrice'] is! int || b['volume'] is! num) return _err(400, 'VALIDATION_ERROR', 'Angka belum sesuai.');
      demands.add({...b, 'id': 'd-${demands.length}', 'status': 'OPEN', 'buyerId': uid});
      return _json(201, {'data': demands.last});
    }
    final close = RegExp(r'^/demands/([^/]+)/close$').firstMatch(path);
    if (close != null) {
      final d = demands.firstWhere((d) => d['id'] == close.group(1));
      d['status'] = 'CLOSED';
      return _ok(d);
    }
    if (path == '/me/portfolio') {
      return _ok({'totalInvested': 4200000, 'activeTrees': 8, 'activeInvestments': 1, 'totalPayout': 0, 'escrowBalance': 2400000});
    }
    if (path == '/tasks') {
      return _ok([
        if (!doneTasks.contains('task-1'))
          {
            'id': 'task-1',
            'investmentId': 'inv-1',
            'investmentCode': 'NDR-AAAAAA',
            'title': taskActivity == 'PENGUKURAN' ? 'Ukur pohon' : 'Beri pupuk',
            'activity': taskActivity,
            'instructions': '',
            'dueDate': DateTime.now().toUtc().toIso8601String(),
            'status': 'TODO',
          }
      ]);
    }
    if (path == '/investments') return _ok([investmentJson, ...moreInvestments]);
    if (path == '/investments/inv-1/trees') return _ok(trees);
    if (path == '/investments/inv-1/reports') {
      return _ok([
        {
          'id': 'r-0',
          'activity': 'PEMUPUKAN',
          'notes': 'Pemupukan 8 pohon selesai. Semua dalam kondisi baik.',
          'status': 'APPROVED',
          'occurredAt': DateTime.now().subtract(const Duration(days: 2)).toUtc().toIso8601String(),
          'photos': [],
        }
      ]);
    }
    if (path == '/packages' || path == '/harvests' || path == '/orders') return _ok([]);
    if (path == '/reports' && req.method == 'GET') return _ok(reports.where((r) => r['ownerId'] == uid).toList());
    if (path == '/reports' && req.method == 'POST') {
      final b = body();
      if (reportError != null) return _err(reportError!, 'VALIDATION_ERROR', 'Catatan terlalu pendek. Tambahkan catatan, lalu kirim lagi.');
      final old = reports.where((r) => r['clientId'] == b['clientId']).firstOrNull;
      if (old == null) {
        reports.add({...b, 'id': 'r-${reports.length + 1}', 'ownerId': uid, 'status': 'SUBMITTED', 'photos': []});
      }
      if (loseReportResponseOnce) {
        loseReportResponseOnce = false;
        throw http.ClientException('jawaban hilang');
      }
      return _ok(old ?? reports.last);
    }
    final patch = RegExp(r'^/reports/([^/]+)$').firstMatch(path);
    if (patch != null && req.method == 'PATCH') {
      final r = reports.firstWhere((r) => r['id'] == patch.group(1));
      if (r['status'] != 'NEEDS_REVISION') return _err(409, 'INVALID_STATE', 'Laporan ini tidak sedang menunggu perbaikan.');
      r
        ..addAll(body())
        ..['status'] = 'SUBMITTED';
      if (loseReportResponseOnce) {
        loseReportResponseOnce = false;
        throw http.ClientException('jawaban hilang');
      }
      return _ok(r);
    }
    final done = RegExp(r'^/tasks/([^/]+)/done$').firstMatch(path);
    if (done != null) {
      doneTasks.add(done.group(1)!);
      return _ok({'id': done.group(1), 'status': 'DONE'});
    }
    return _err(404, 'NOT_FOUND', 'Data tidak ditemukan.');
  }

  /// Unggahan memakai multipart, jadi lewat klien terpisah yang membungkus MockClient.
  http.Client get httpClient => _UploadAware(this);
}

class _UploadAware extends http.BaseClient {
  _UploadAware(this.s);
  final FakeServer s;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request is http.MultipartRequest) {
      if (s.offline) throw http.ClientException('tidak ada jaringan');
      s.log.add('POST /uploads');
      s.uploadCalls++;
      final auth = request.headers['Authorization'];
      final uid = auth == null ? null : s.access[auth.replaceFirst('Bearer ', '')];
      http.StreamedResponse res(int status, Object body) =>
          http.StreamedResponse(Stream.value(utf8.encode(jsonEncode(body))), status);
      if (uid == null) return res(401, {'error': {'code': 'UNAUTHENTICATED', 'message': 'Anda perlu masuk lagi.'}});
      if (s.failUploadNumber == s.uploadCalls) {
        s.failUploadNumber = null;
        throw http.ClientException('putus saat mengunggah');
      }
      s.uploadsStored++;
      return res(200, {'data': {'id': 'up-${s.uploadsStored}', 'url': '/uploads/up-${s.uploadsStored}'}});
    }
    return s.client.send(request);
  }
}

/// PNG 1 x 1 yang sah.
final Uint8List tinyPng = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==');

class FakeDevice implements Device {
  FakeDevice({this.hasCamera = true, this.locationDenied = false});
  @override
  final bool hasCamera;
  bool locationDenied;
  int photos = 0;

  @override
  Future<PickedPhoto?> takePhoto() async {
    photos++;
    return PickedPhoto(tinyPng, 'png');
  }

  @override
  Future<PickedPhoto?> pickPhoto() => takePhoto();

  @override
  Future<(double, double)> currentLocation() async {
    if (locationDenied) throw DeviceDenied('Lokasi belum diizinkan. Laporan tetap bisa dikirim tanpa lokasi.');
    return (-7.36, 109.9);
  }
}
