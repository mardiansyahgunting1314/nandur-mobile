import 'local_store.dart';

/// Web hanya untuk pratinjau: draf tidak bertahan setelah halaman ditutup.
Future<LocalStore> openLocalStore() async => MemoryLocalStore();
