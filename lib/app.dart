import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'core/api.dart';
import 'core/config.dart';
import 'core/device.dart';
import 'core/local_store.dart';
import 'core/report_queue.dart';
import 'core/session.dart';
import 'screens/auth.dart';
import 'screens/shell.dart';
import 'ui/brand.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

const _demoDefine = demoBuild;
const _serverDefine = demoBuild && !offlineBuild;
const serverAddressFile = 'alamat_server.txt';

class NandurApp extends StatefulWidget {
  const NandurApp({
    super.key,
    required this.api,
    required this.openStore,
    this.device,
    this.demoLogin = kDebugMode || _demoDefine,
    this.serverSetting = _serverDefine,
    this.autoSchedule = true,
  });

  final ApiClient api;
  final Future<LocalStore> Function() openStore;
  final Device? device;
  final bool demoLogin;
  final bool serverSetting;
  final bool autoSchedule;

  @override
  State<NandurApp> createState() => _NandurAppState();
}

class _NandurAppState extends State<NandurApp> with WidgetsBindingObserver {
  final _nav = GlobalKey<NavigatorState>();
  late final Session _session = Session(widget.api);
  late final Device _device = widget.device ?? RealDevice();
  ReportQueue? _queue;
  bool _ready = false;
  bool _opened = false;
  String? _boundUser;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _boot();
  }

  /// Hanya pekerjaan lokal: buka penyimpanan dan pulihkan sesi. Tidak menunggu jaringan.
  Future<void> _boot() async {
    final store = await widget.openStore();
    if (widget.serverSetting) {
      // Build demo: pakai alamat server yang disimpan di perangkat, bila masih sah.
      final saved = await store.read(serverAddressFile);
      if (saved != null) {
        try {
          widget.api.baseUri = validateBaseUrl(saved, release: kReleaseMode, demo: true);
        } on ConfigError {
          await store.delete(serverAddressFile);
        }
      }
    }
    final queue = ReportQueue(api: widget.api, store: store, autoSchedule: widget.autoSchedule);
    await _session.restore();
    _boundUser = _session.user?.id;
    await queue.bind(_boundUser);
    _session.addListener(_onSession);
    if (!mounted) return;
    setState(() {
      _queue = queue;
      _ready = true;
    });
  }

  void _onSession() {
    final id = _session.user?.id;
    if (id != _boundUser) {
      // Akun berganti: antrean pindah ke berkas akun baru, layar lama ditutup.
      _boundUser = id;
      _queue?.bind(id);
      _nav.currentState?.popUntil((r) => r.isFirst);
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _queue?.syncNow(force: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _session.removeListener(_onSession);
    _queue?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    Widget home;
    final queue = _queue;
    if (!_opened || queue == null) {
      home = OpeningScreen(ready: _ready, onDone: () => setState(() => _opened = true));
    } else {
      final u = _session.user;
      home = AppScope(
        api: widget.api,
        session: _session,
        queue: queue,
        device: _device,
        demoLogin: widget.demoLogin,
        serverSetting: widget.serverSetting,
        // Tombol Kembali Android hanya sampai ke navigator terluar. Teruskan ke navigator di dalam,
        // kalau tidak, Kembali menutup aplikasi dan isian yang sedang dibuka hilang.
        child: NavigatorPopHandler(
          onPopWithResult: (_) => _nav.currentState?.maybePop(),
          child: Navigator(
            key: _nav,
            onGenerateRoute: (_) => MaterialPageRoute(
              builder: (_) => ListenableBuilder(
                listenable: _session,
                builder: (context, _) {
                  final u = _session.user;
                  if (_session.state != SessionState.signedIn || u == null) return const LoginScreen();
                  if (u.role == 'ADMIN') return const AdminNotice();
                  return HomeShell(key: ValueKey(u.id), user: u);
                },
              ),
            ),
          ),
        ),
      );
      assert(u == null || u.id.isNotEmpty);
    }
    return MaterialApp(
      title: 'NANDUR',
      debugShowCheckedModeBanner: false,
      theme: nandurTheme(),
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        // Huruf sistem diikuti sampai 200%. Di atas itu tata letak tidak dijamin.
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(textScaler: mq.textScaler.clamp(minScaleFactor: 1, maxScaleFactor: 2)),
          child: child!,
        );
      },
      home: home,
    );
  }
}

/// Layar pembuka, menyambung dari layar pembuka sistem (latar dan logo sama).
/// Setengah cincin melebar, tunas naik, daun membuka. Hanya menutupi pekerjaan
/// awal yang sungguhan dan paling lama sekitar satu detik.
class OpeningScreen extends StatefulWidget {
  const OpeningScreen({super.key, required this.ready, required this.onDone});
  final bool ready;
  final VoidCallback onDone;

  @override
  State<OpeningScreen> createState() => _OpeningScreenState();
}

class _OpeningScreenState extends State<OpeningScreen> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  bool _started = false;
  bool _done = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.value = 1; // gerak dikurangi: langsung logo jadi
    } else {
      _c.forward();
    }
    _c.addStatusListener((_) => _maybeDone());
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeDone());
  }

  @override
  void didUpdateWidget(OpeningScreen old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeDone());
  }

  void _maybeDone() {
    if (!mounted || _done || !widget.ready || _c.value < 1) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: C.daun900,
      body: Center(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final words = ((_c.value - 0.7) / 0.3).clamp(0.0, 1.0);
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                NandurMark(size: 160, progress: _c.value, onDark: true),
                const SizedBox(height: 20),
                Opacity(opacity: words, child: const NandurWordmark(height: 36)),
                const SizedBox(height: 12),
                Opacity(
                  opacity: words,
                  child: Text('Tanam pohon bersama Cultivator Online', style: T.body.copyWith(color: C.putih)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
