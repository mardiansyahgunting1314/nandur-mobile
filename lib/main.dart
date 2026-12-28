import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/api.dart';
import 'core/config.dart';
import 'core/local_store_open.dart';
import 'offline/backend.dart';
import 'offline/client.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  if (offlineBuild) {
    final local = OfflineBackend(
      openStore: openLocalStore,
      // Bukan loadString: untuk berkas besar itu memakai isolate tambahan yang tidak perlu di sini.
      loadSeed: () async => utf8.decode((await rootBundle.load('assets/data/awal.json')).buffer.asUint8List()),
      loadPhoto: (name) async => (await rootBundle.load('assets/data/foto/$name')).buffer.asUint8List(),
    );
    final api = ApiClient(baseUri: offlineBaseUri, store: SecureTokenStore(), client: OfflineClient(local), local: local);
    runApp(NandurApp(api: api, openStore: openLocalStore));
    return;
  }
  final Uri base;
  try {
    base = resolveBaseUri();
  } on ConfigError catch (e) {
    runApp(_ConfigErrorApp(e.message));
    return;
  }
  runApp(NandurApp(api: ApiClient(baseUri: base, store: SecureTokenStore()), openStore: openLocalStore));
}

class _ConfigErrorApp extends StatelessWidget {
  const _ConfigErrorApp(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'NANDUR',
        theme: nandurTheme(),
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Aplikasi belum bisa dibuka', style: T.h1),
                const SizedBox(height: 12),
                Text(message, style: T.body),
              ]),
            ),
          ),
        ),
      );
}
