import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart' show serverAddressFile;
import '../core/config.dart';

import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'farmer.dart' show RadioTile;

// Akun demo dari docs/KONTRAK-API.md ("Mode demo"). Data fiktif, hanya untuk server demo.
const demoEmail = 'demo@nandor.com';
const demoPassword = 'password123';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _show = false;

  Future<void> _login(String email, String password) async {
    if (email.trim().isEmpty || password.isEmpty) {
      setState(() => _error = 'Isi email dan kata sandi Anda.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).session.login(email, password);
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
    final s = AppScope.of(context);
    return AppPage(
      bottom: Column(mainAxisSize: MainAxisSize.min, children: [
        PrimaryButton('Masuk', busy: _busy, onPressed: () => _login(_email.text, _password.text)),
        if (s.demoLogin) ...[
          const SizedBox(height: 10),
          SecondaryButton('Masuk dengan akun demo', onPressed: _busy ? null : () => _login(demoEmail, demoPassword)),
        ],
        TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegisterScreen())),
            child: const Text('Belum punya akun? Daftar')),
        if (s.serverSetting)
          TextButton(
              onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ServerScreen()));
                if (mounted) setState(() => _error = null);
              },
              child: const Text('Alamat server')),
      ]),
      children: [
        const Align(alignment: Alignment.centerLeft, child: NandurMark(size: 72)),
        const SizedBox(height: 16),
        Semantics(header: true, child: const Text('Masuk ke NANDUR', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Tanam pohon bersama petani.', style: T.muted),
        if (s.session.notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Notice(s.session.notice!, icon: Icons.info_outline),
          ),
        const FieldLabel('Email'),
        Semantics(
          label: 'Email',
          child: TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.username]),
        ),
        const FieldLabel('Kata sandi'),
        Semantics(
          label: 'Kata sandi',
          child: TextField(
            controller: _password,
            obscureText: !_show,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _login(_email.text, _password.text),
            decoration: InputDecoration(
              suffixIcon: IconButton(
                onPressed: () => setState(() => _show = !_show),
                icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: C.lumut),
                tooltip: _show ? 'Sembunyikan kata sandi' : 'Lihat kata sandi',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              ),
            ),
          ),
        ),
        ErrorText(_error),
      ],
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  String? _role;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _submit() async {
    String? err;
    if (_role == null) {
      err = 'Pilih dulu Anda mendaftar sebagai apa.';
    } else if (_name.text.trim().length < 2) {
      err = 'Isi nama lengkap Anda.';
    } else if (!_email.text.contains('@')) {
      err = 'Isi email yang benar, misalnya nama@contoh.com.';
    } else if (_phone.text.trim().length < 8) {
      err = 'Isi nomor HP yang aktif, misalnya 081234567890.';
    } else if (_password.text.length < 8) {
      err = 'Kata sandi paling sedikit 8 huruf atau angka.';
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
    final nav = Navigator.of(context);
    try {
      await s.session
          .register(name: _name.text, email: _email.text, phone: _phone.text, password: _password.text, role: _role!);
      if (nav.mounted) nav.popUntil((r) => r.isFirst);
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
    return AppPage(
      showBack: true,
      topLabel: 'Daftar',
      bottom: PrimaryButton('Daftar', busy: _busy, onPressed: _submit),
      children: [
        Semantics(header: true, child: const Text('Anda mendaftar sebagai apa?', style: T.h1)),
        const SizedBox(height: 12),
        RadioTile(
            label: 'Penanam',
            subtitle: 'Punya modal, ingin menanam pohon',
            selected: _role == 'INVESTOR',
            onTap: () => setState(() => _role = 'INVESTOR')),
        RadioTile(
            label: 'Petani',
            subtitle: 'Punya lahan dan merawat pohon',
            selected: _role == 'FARMER',
            onTap: () => setState(() => _role = 'FARMER')),
        RadioTile(
            label: 'Pembeli',
            subtitle: 'Membeli hasil panen',
            selected: _role == 'BUYER',
            onTap: () => setState(() => _role = 'BUYER')),
        const FieldLabel('Nama lengkap'),
        Semantics(label: 'Nama lengkap', child: TextField(controller: _name, textCapitalization: TextCapitalization.words)),
        const FieldLabel('Email'),
        Semantics(
            label: 'Email',
            child: TextField(controller: _email, keyboardType: TextInputType.emailAddress, autocorrect: false)),
        const FieldLabel('Nomor HP'),
        Semantics(label: 'Nomor HP', child: TextField(controller: _phone, keyboardType: TextInputType.phone)),
        const FieldLabel('Kata sandi'),
        Semantics(
          label: 'Kata sandi',
          child: TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(helperText: 'Paling sedikit 8 huruf atau angka.')),
        ),
        ErrorText(_error),
      ],
    );
  }
}

/// Hanya di build demo: alamat server API, disimpan di perangkat.
/// Supaya HP di Wi-Fi yang sama bisa memakai server di komputer.
class ServerScreen extends StatefulWidget {
  const ServerScreen({super.key});
  @override
  State<ServerScreen> createState() => _ServerScreenState();
}

class _ServerScreenState extends State<ServerScreen> {
  TextEditingController? _address;
  String? _error;
  String? _ok;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _address ??= TextEditingController(text: AppScope.of(context).api.baseUri.toString());
  }

  @override
  void dispose() {
    _address?.dispose();
    super.dispose();
  }

  Uri? _read() {
    try {
      return validateBaseUrl(normalizeServerInput(_address!.text), release: kReleaseMode, demo: true);
    } on ConfigError catch (e) {
      setState(() {
        _error = e.message;
        _ok = null;
      });
      return null;
    }
  }

  Future<bool> _check(Uri uri) async {
    setState(() {
      _busy = true;
      _error = null;
      _ok = null;
    });
    try {
      await AppScope.of(context).api.ping(uri);
      if (mounted) setState(() => _ok = 'Tersambung ke server NANDUR.');
      return true;
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    final uri = _read();
    if (uri == null) return;
    final s = AppScope.of(context);
    final nav = Navigator.of(context);
    await s.queue.store.write(serverAddressFile, uri.toString());
    s.api.baseUri = uri;
    if (!mounted) return;
    toast(context, 'Alamat server disimpan.');
    nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    return AppPage(
      showBack: true,
      topLabel: 'Alamat server',
      bottom: Column(mainAxisSize: MainAxisSize.min, children: [
        PrimaryButton('Simpan', busy: _busy, onPressed: _save),
        const SizedBox(height: 10),
        SecondaryButton('Coba sambungan', icon: Icons.wifi_tethering, onPressed: _busy
            ? null
            : () {
                final uri = _read();
                if (uri != null) _check(uri);
              }),
      ]),
      children: [
        Semantics(header: true, child: const Text('Server demo', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Isi alamat komputer yang menjalankan server NANDUR. HP dan komputer harus di Wi-Fi yang sama.', style: T.muted),
        const FieldLabel('Alamat server'),
        Semantics(
          label: 'Alamat server',
          child: TextField(
            controller: _address,
            keyboardType: TextInputType.url,
            autocorrect: false,
            decoration: const InputDecoration(helperText: 'Contoh: http://192.168.1.10:4000/v1'),
          ),
        ),
        ErrorText(_error),
        if (_ok != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Notice(_ok!, icon: Icons.check_circle_outline, iconColor: C.daun500, boxed: false),
          ),
      ],
    );
  }
}
