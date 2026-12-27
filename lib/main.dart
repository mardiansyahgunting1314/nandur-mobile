import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'core/api.dart';
import 'core/config.dart';
import 'core/local_store_open.dart';
import 'ui/theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
