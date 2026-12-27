import 'dart:convert';

import 'api.dart';
import 'local_store.dart';

class Fetched {
  Fetched(this.items, {this.stale = false});
  final List<Json> items;

  /// Benar bila ini salinan terakhir di perangkat karena server tidak terjangkau.
  final bool stale;
}

/// Daftar dari server, dengan salinan di perangkat per akun supaya petani
/// tetap bisa melihat tugas dan pohon saat tidak ada sinyal.
Future<Fetched> fetchListCached(ApiClient api, LocalStore store, String path, {Map<String, String?>? query}) async {
  final uid = api.tokens?.userId ?? 'tamu';
  final key = 'salinan_${safeName(uid)}_${safeName('$path${query ?? ''}')}.json';
  try {
    final page = await api.list(path, query: query);
    await store.write(key, jsonEncode(page.items));
    return Fetched(page.items);
  } on ApiException catch (e) {
    if (!e.isRetryable) rethrow;
    final raw = await store.read(key);
    if (raw == null) rethrow;
    final j = jsonDecode(raw);
    return Fetched([for (final e in j as List) Map<String, dynamic>.from(e as Map)], stale: true);
  }
}
