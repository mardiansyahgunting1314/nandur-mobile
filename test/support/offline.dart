import 'dart:io';

import 'package:nandur/core/api.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/offline/backend.dart';
import 'package:nandur/offline/client.dart';

OfflineBackend offlineBackend(LocalStore store) => OfflineBackend(
      openStore: () async => store,
      loadSeed: () async => File('assets/data/awal.json').readAsStringSync(),
      loadPhoto: (name) async => File('assets/data/foto/$name').readAsBytesSync(),
    );

ApiClient offlineApi(LocalStore store, {TokenStore? tokens}) {
  final local = offlineBackend(store);
  return ApiClient(baseUri: offlineBaseUri, store: tokens ?? MemoryTokenStore(), client: OfflineClient(local), local: local);
}
