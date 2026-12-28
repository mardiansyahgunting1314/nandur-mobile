import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../offline/backend.dart' show OfflineBackend;

/// Satu baris catatan kejadian untuk menu Debug. Sengaja tanpa isi permintaan,
/// tanpa parameter, tanpa token: hanya cara, jalur, hasil, dan lama.
class ApiEvent {
  ApiEvent(this.at, this.method, this.path, this.status, this.ms);
  final DateTime at;
  final String method, path;

  /// 0 berarti tidak tersambung.
  final int status;
  final int ms;

  @override
  String toString() {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(at.hour)}:${two(at.minute)}:${two(at.second)} $method $path ${status == 0 ? 'tidak tersambung' : status} ${ms}ms';
  }
}

class ApiException implements Exception {
  ApiException(this.status, this.code, this.message);
  final int status;
  final String code;
  final String message;

  /// Tidak sampai ke server (tanpa sinyal, waktu habis).
  bool get isNetwork => status == 0 && code == 'NETWORK';
  bool get isSessionExpired => code == 'SESSION_EXPIRED';
  bool get isAccountChanged => code == 'ACCOUNT_CHANGED';

  /// Layak dicoba lagi nanti tanpa mengubah isi.
  bool get isRetryable => isNetwork || status >= 500 || status == 429 || status == 408;

  @override
  String toString() => message;
}

const networkMessage = 'Tidak ada sambungan ke server. Periksa sinyal, lalu coba lagi.';

class Tokens {
  Tokens({required this.access, required this.refresh, required this.userJson});
  final String access;
  final String refresh;

  /// Data pengguna terakhir, supaya aplikasi bisa dibuka tanpa sinyal.
  final Map<String, dynamic> userJson;
  String get userId => '${userJson['id'] ?? ''}';

  Map<String, dynamic> toJson() => {'access': access, 'refresh': refresh, 'user': userJson};
  static Tokens? fromJson(Object? j) {
    if (j is! Map || j['access'] is! String || j['refresh'] is! String || j['user'] is! Map) return null;
    return Tokens(access: j['access'], refresh: j['refresh'], userJson: Map<String, dynamic>.from(j['user']));
  }
}

abstract class TokenStore {
  Future<Tokens?> read();
  Future<void> write(Tokens tokens);
  Future<void> clear();
}

class MemoryTokenStore implements TokenStore {
  Tokens? value;
  @override
  Future<Tokens?> read() async => value;
  @override
  Future<void> write(Tokens tokens) async => value = tokens;
  @override
  Future<void> clear() async => value = null;
}

/// Keystore Android / Keychain macOS.
class SecureTokenStore implements TokenStore {
  static const _key = 'nandur.sesi';
  final _storage = const FlutterSecureStorage();

  @override
  Future<Tokens?> read() async {
    try {
      final raw = await _storage.read(key: _key);
      return raw == null ? null : Tokens.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> write(Tokens tokens) => _storage.write(key: _key, value: jsonEncode(tokens.toJson()));
  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class Page<T> {
  Page(this.items, this.total);
  final List<T> items;
  final int total;
}

typedef Json = Map<String, dynamic>;

class ApiClient {
  ApiClient({required this.baseUri, required this.store, http.Client? client, this.local, this.timeout = const Duration(seconds: 20)})
      : _http = client ?? http.Client();

  /// Bisa diganti hanya di build demo (layar "Alamat server").
  Uri baseUri;
  final TokenStore store;

  /// Terisi bila aplikasi berjalan tanpa server: data ada di HP ini.
  final OfflineBackend? local;
  bool get offline => local != null;
  final http.Client _http;
  final Duration timeout;

  Tokens? _tokens;
  Future<bool>? _refreshing;

  /// Dipanggil saat server menolak refresh token: pengguna harus masuk lagi.
  void Function()? onSessionExpired;

  Tokens? get tokens => _tokens;

  /// 50 kejadian terakhir, terbaru di akhir. Hanya di memori.
  final List<ApiEvent> events = [];

  void _log(String method, String path, int status, Stopwatch w) {
    events.add(ApiEvent(DateTime.now(), method, path, status, w.elapsedMilliseconds));
    if (events.length > 50) events.removeAt(0);
  }

  Future<Tokens?> loadTokens() async => _tokens = await store.read();

  Future<void> setTokens(Tokens t) async {
    _tokens = t;
    await store.write(t);
  }

  Future<void> clearTokens() async {
    _tokens = null;
    await store.clear();
  }

  Uri uri(String path, [Map<String, String?>? query]) {
    final q = <String, String>{
      for (final e in (query ?? const <String, String?>{}).entries)
        if (e.value != null && e.value!.isNotEmpty) e.key: e.value!,
    };
    final base = baseUri.path.endsWith('/') ? baseUri.path.substring(0, baseUri.path.length - 1) : baseUri.path;
    return baseUri.replace(path: '$base$path', queryParameters: q.isEmpty ? null : q);
  }

  /// Alamat berkas dari server. Alamat relatif disambung ke server yang sama.
  String? fileUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    final u = Uri.tryParse(url);
    if (u == null) return null;
    if (u.hasScheme) return (u.scheme == 'https' || u.host == baseUri.host) ? url : null;
    return baseUri.resolve(url.startsWith('/') ? url : '/$url').toString();
  }

  /// Cek sambungan ke server (alamat /health), tanpa token.
  Future<void> ping([Uri? base]) async {
    final b = base ?? baseUri;
    final http.Response res;
    try {
      res = await _http.get(b.replace(path: '/health', queryParameters: null)).timeout(const Duration(seconds: 8));
    } catch (_) {
      throw ApiException(0, 'NETWORK', 'Server tidak terjangkau. Periksa alamatnya, dan pastikan HP dan komputer di Wi-Fi yang sama.');
    }
    if (res.statusCode != 200) {
      throw ApiException(res.statusCode, 'BAD_RESPONSE', 'Alamat itu menjawab, tetapi bukan server NANDUR. Periksa lagi alamatnya.');
    }
  }

  /// Kepala Authorization hanya untuk server kita sendiri.
  Map<String, String> authHeadersFor(String url) {
    final u = Uri.tryParse(url);
    final t = _tokens;
    if (t == null || u == null || u.host != baseUri.host || u.port != baseUri.port) return const {};
    return {'Authorization': 'Bearer ${t.access}'};
  }

  Future<dynamic> get(String path, {Map<String, String?>? query, bool auth = true, String? asUser}) =>
      _send('GET', path, query: query, auth: auth, asUser: asUser).then((r) => r.$1);

  Future<Page<Json>> list(String path, {Map<String, String?>? query, bool auth = true, int pageSize = 100}) async {
    final r = await _send('GET', path, query: {...?query, 'pageSize': '$pageSize'}, auth: auth);
    final items = [
      for (final e in (r.$1 is List ? r.$1 as List : const []))
        if (e is Map) Map<String, dynamic>.from(e),
    ];
    final total = r.$2?['total'];
    return Page(items, total is int ? total : items.length);
  }

  Future<dynamic> post(String path, {Object? body, bool auth = true, String? asUser}) =>
      _send('POST', path, body: body ?? const {}, auth: auth, asUser: asUser).then((r) => r.$1);

  Future<dynamic> patch(String path, {Object? body, String? asUser}) =>
      _send('PATCH', path, body: body ?? const {}, asUser: asUser).then((r) => r.$1);

  /// Mengunggah berkas. Mengembalikan id unggahan.
  Future<String> upload(Uint8List bytes, String filename, {required bool public, String? asUser}) async {
    final r = await _send('POST', '/uploads',
        asUser: asUser,
        longer: true,
        multipart: () => http.MultipartRequest('POST', uri('/uploads'))
          ..fields['visibility'] = public ? 'PUBLIC' : 'PRIVATE'
          ..files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename)));
    final id = r.$1 is Map ? r.$1['id'] : null;
    if (id is! String) throw ApiException(502, 'BAD_RESPONSE', 'Server tidak mengembalikan tanda terima berkas. Coba lagi.');
    return id;
  }

  Future<(dynamic, Json?)> _send(
    String method,
    String path, {
    Map<String, String?>? query,
    Object? body,
    bool auth = true,
    String? asUser,
    bool longer = false,
    http.MultipartRequest Function()? multipart,
  }) async {
    Future<(http.Response, String?)> once() async {
      // Diperiksa tepat sebelum kepala permintaan dibuat, tanpa jeda:
      // laporan milik akun lain tidak boleh terkirim dengan token akun ini.
      final t = _tokens;
      if (asUser != null && t?.userId != asUser) {
        throw ApiException(0, 'ACCOUNT_CHANGED', 'Akun sudah berganti.');
      }
      final http.BaseRequest req;
      if (multipart != null) {
        req = multipart();
      } else {
        final r = http.Request(method, uri(path, query));
        if (body != null) {
          r.headers['Content-Type'] = 'application/json';
          r.body = jsonEncode(body);
        }
        req = r;
      }
      req.headers['Accept'] = 'application/json';
      if (auth && t != null) req.headers['Authorization'] = 'Bearer ${t.access}';
      final w = Stopwatch()..start();
      try {
        final streamed = await _http.send(req).timeout(longer ? timeout * 3 : timeout);
        final res = await http.Response.fromStream(streamed).timeout(longer ? timeout * 3 : timeout);
        _log(method, path, res.statusCode, w);
        return (res, t?.access);
      } on ApiException {
        rethrow;
      } catch (_) {
        _log(method, path, 0, w);
        throw ApiException(0, 'NETWORK', networkMessage);
      }
    }

    var (res, used) = await once();
    if (res.statusCode == 401 && auth && used != null) {
      if (!await _refresh(used)) {
        throw ApiException(401, 'SESSION_EXPIRED', 'Sesi Anda habis. Silakan masuk lagi.');
      }
      (res, used) = await once();
    }
    return _parse(res);
  }

  /// Satu refresh untuk semua permintaan yang gagal bersamaan. Server mencabut
  /// sesi bila refresh token lama dipakai dua kali, jadi tidak boleh ada dua.
  Future<bool> _refresh(String usedAccess) {
    final t = _tokens;
    if (t == null) return Future.value(false);
    if (t.access != usedAccess) return Future.value(true); // sudah diperbarui permintaan lain
    return _refreshing ??= _doRefresh(t).whenComplete(() => _refreshing = null);
  }

  Future<bool> _doRefresh(Tokens old) async {
    final http.Response res;
    try {
      res = await _http
          .post(uri('/auth/refresh'),
              headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
              body: jsonEncode({'refreshToken': old.refresh}))
          .timeout(timeout);
    } catch (_) {
      throw ApiException(0, 'NETWORK', networkMessage);
    }
    if (res.statusCode >= 500 || res.statusCode == 429) {
      throw ApiException(res.statusCode, 'SERVER', 'Server sedang bermasalah. Coba lagi sebentar lagi.');
    }
    if (res.statusCode != 200) {
      // Token ditolak. Hanya hapus bila sesi belum diganti (misalnya oleh login baru).
      if (identical(_tokens, old)) {
        await clearTokens();
        onSessionExpired?.call();
      }
      return false;
    }
    final data = _parse(res).$1;
    if (data is! Map || data['accessToken'] is! String || data['refreshToken'] is! String) {
      throw ApiException(502, 'BAD_RESPONSE', 'Jawaban server tidak dikenali. Coba lagi.');
    }
    if (!identical(_tokens, old)) return _tokens != null;
    // Disimpan dulu sebelum dipakai: token lama sudah tidak berlaku.
    await setTokens(Tokens(access: data['accessToken'], refresh: data['refreshToken'], userJson: old.userJson));
    return true;
  }

  (dynamic, Json?) _parse(http.Response res) {
    dynamic json;
    if (res.bodyBytes.isNotEmpty) {
      try {
        json = jsonDecode(utf8.decode(res.bodyBytes));
      } catch (_) {
        json = null;
      }
    }
    if (res.statusCode >= 200 && res.statusCode < 300) {
      if (json is Map) {
        final meta = json['meta'];
        return (json['data'], meta is Map ? Map<String, dynamic>.from(meta) : null);
      }
      return (null, null);
    }
    final err = json is Map ? json['error'] : null;
    final code = err is Map && err['code'] is String ? err['code'] as String : 'HTTP_${res.statusCode}';
    final msg = err is Map && err['message'] is String && (err['message'] as String).trim().isNotEmpty
        ? err['message'] as String
        : _fallbackMessage(res.statusCode);
    throw ApiException(res.statusCode, code, msg);
  }

  static String _fallbackMessage(int status) => switch (status) {
        400 => 'Isian belum sesuai. Periksa lagi, lalu coba kirim.',
        401 => 'Anda perlu masuk lagi.',
        403 => 'Anda tidak punya izin untuk ini.',
        404 => 'Data tidak ditemukan. Mungkin sudah dihapus.',
        409 => 'Tidak bisa dilakukan sekarang karena keadaannya sudah berubah. Muat ulang, lalu coba lagi.',
        429 => 'Terlalu sering mencoba. Tunggu sebentar, lalu coba lagi.',
        _ => 'Server sedang bermasalah. Coba lagi sebentar lagi.',
      };
}
