import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app.dart' show serverAddressFile;
import '../core/api.dart';
import '../core/config.dart';
import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';

// Akun demo dari docs/KONTRAK-API.md ("Mode demo"). Data fiktif, hanya untuk server demo.
const demoEmail = 'demo@nandur.com';
const demoPassword = 'user123';

/// Kerangka layar masuk, daftar, dan lupa kata sandi: latar kebun penuh,
/// semua teks di dalam satu panel kaca tebal yang buram.
class AuthPage extends StatelessWidget {
  const AuthPage({super.key, required this.children, this.onBack, this.step, this.rise = 0});
  final List<Widget> children;
  final VoidCallback? onBack;

  /// Misalnya "Langkah 1 dari 2".
  final String? step;

  /// 0..1: panel naik pelan saat layar masuk dibuka (satu-satunya gerak).
  final double rise;

  @override
  Widget build(BuildContext context) {
    return KebunPagi(
      kind: Garden.full,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Transform.translate(
                          offset: Offset(0, 28 * rise),
                          child: Opacity(
                            opacity: 1 - 0.6 * rise,
                            child: Glass(
                              kind: GlassKind.thick,
                              blur: true,
                              padding: EdgeInsets.fromLTRB(20, onBack != null || step != null ? 8 : 22, 20, 20),
                              child: InSheet(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (onBack != null || step != null)
                                      Row(
                                        children: [
                                          if (onBack != null)
                                            Transform.translate(
                                              offset: const Offset(-12, 0),
                                              child: IconButton(
                                                onPressed: onBack,
                                                icon: const Icon(Icons.chevron_left, size: 28, color: C.daun900),
                                                tooltip: 'Kembali',
                                                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                                              ),
                                            ),
                                          if (step != null) Expanded(child: Text(step!, style: T.small)),
                                        ],
                                      ),
                                    ...children,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

Widget _field(
  String label,
  TextEditingController c, {
  TextInputType? keyboard,
  bool obscure = false,
  Widget? suffix,
  String? helper,
  List<String>? autofill,
  ValueChanged<String>? onChanged,
  ValueChanged<String>? onSubmitted,
  TextCapitalization caps = TextCapitalization.none,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  mainAxisSize: MainAxisSize.min,
  children: [
    FieldLabel(label),
    Semantics(
      label: label,
      child: TextField(
        controller: c,
        keyboardType: keyboard,
        obscureText: obscure,
        autocorrect: false,
        textCapitalization: caps,
        autofillHints: autofill,
        onChanged: onChanged,
        textInputAction: onSubmitted == null ? TextInputAction.next : TextInputAction.done,
        onSubmitted: onSubmitted,
        decoration: InputDecoration(suffixIcon: suffix, helperText: helper),
      ),
    ),
  ],
);

/// Kolom kata sandi dengan tombol lihat.
class PasswordField extends StatefulWidget {
  const PasswordField({super.key, required this.label, required this.controller, this.onChanged, this.onSubmitted, this.isNew = false});
  final String label;
  final TextEditingController controller;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool isNew;
  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _show = false;
  @override
  Widget build(BuildContext context) => _field(
    widget.label,
    widget.controller,
    obscure: !_show,
    autofill: [widget.isNew ? AutofillHints.newPassword : AutofillHints.password],
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    suffix: IconButton(
      onPressed: () => setState(() => _show = !_show),
      icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined, color: C.lumut),
      tooltip: _show ? 'Sembunyikan kata sandi' : 'Lihat kata sandi',
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    ),
  );
}

bool passwordOk(String p) => p.length >= 8 && p.contains(RegExp(r'[A-Za-z]')) && p.contains(RegExp(r'[0-9]'));

/// Syarat kata sandi, tercentang saat terpenuhi.
class PasswordRules extends StatelessWidget {
  const PasswordRules(this.password, {super.key});
  final String password;

  @override
  Widget build(BuildContext context) {
    Widget rule(bool ok, String text) => Semantics(
      label: '$text: ${ok ? 'terpenuhi' : 'belum terpenuhi'}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, size: 20, color: ok ? C.daun700 : C.lumut),
            const SizedBox(width: 8),
            Expanded(
              child: Text(text, style: T.small.copyWith(color: C.tinta)),
            ),
          ],
        ),
      ),
    );
    return Column(
      children: [
        rule(password.length >= 8, 'Paling sedikit 8 karakter'),
        rule(password.contains(RegExp(r'[A-Za-z]')) && password.contains(RegExp(r'[0-9]')), 'Ada huruf dan angka'),
      ],
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});
  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> with SingleTickerProviderStateMixin {
  final _email = TextEditingController();
  final _password = TextEditingController();
  late final _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  bool _started = false;
  String? _error;
  String? _info;
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    // Kurangi gerak: panel dan logo langsung jadi.
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else {
      _intro.forward();
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login(String email, String password) async {
    if (email.trim().isEmpty || password.isEmpty) {
      setState(() => _error = 'Isi email dan kata sandi Anda.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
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

  Future<void> _forgot() async {
    final email = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: _email.text.trim())));
    if (email == null || !mounted) return;
    setState(() {
      _email.text = email;
      _password.clear();
      _error = null;
      _info = 'Kata sandi sudah diganti. Masuk dengan kata sandi baru Anda.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return AnimatedBuilder(
      animation: _intro,
      builder: (context, _) {
        final t = Curves.easeOutCubic.transform(_intro.value);
        return AuthPage(
          rise: 1 - t,
          children: [
            Row(
              children: [
                NandurMark(size: 44, progress: _intro.value),
                const SizedBox(width: 8),
                const NandurWordmark(height: 22, color: C.daun900),
              ],
            ),
            const SizedBox(height: 14),
            Semantics(header: true, child: Text('Tanam pohon, pantau dari mana saja.',
                  // Huruf diperbesar: judul mengalah supaya kolom dan tombol Masuk cepat terlihat.
                  style: MediaQuery.textScalerOf(context).scale(10) > 14 ? T.h2 : T.h1)),
            if (s.session.notice != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Notice(s.session.notice!, icon: Icons.info_outline),
              ),
            if (_info != null)
              Padding(
                padding: const EdgeInsets.only(top: 14),
                child: Notice(_info!, icon: Icons.check_circle_outline, iconColor: C.daun700),
              ),
            _field(
              'Email',
              _email,
              keyboard: TextInputType.emailAddress,
              autofill: const [AutofillHints.username],
              onChanged: (_) => _error == null ? null : setState(() => _error = null),
            ),
            PasswordField(
              label: 'Kata sandi',
              controller: _password,
              onChanged: (_) => _error == null ? null : setState(() => _error = null),
              onSubmitted: (_) => _login(_email.text, _password.text),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: _busy ? null : _forgot, child: const Text('Lupa kata sandi?')),
            ),
            ErrorText(_error),
            const SizedBox(height: 8),
            PrimaryButton('Masuk', busy: _busy, onPressed: () => _login(_email.text, _password.text)),
            if (s.demoLogin) ...[
              const SizedBox(height: 10),
              SecondaryButton('Coba tanpa mendaftar', onPressed: _busy ? null : () => _login(demoEmail, demoPassword)),
            ],
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const RegisterScreen())),
              child: const Text('Belum punya akun? Daftar'),
            ),
            if (s.api.offline)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Bisa dipakai tanpa internet. Data tersimpan di HP ini.', style: T.small, textAlign: TextAlign.center),
              ),
            if (s.serverSetting)
              TextButton(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ServerScreen()));
                  if (mounted) setState(() => _error = null);
                },
                child: const Text('Alamat server'),
              ),
          ],
        );
      },
    );
  }
}

/// Daftar, dua langkah: 1) Anda ingin apa? 2) Data diri dan kata sandi.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  int _step = 0;
  String? _role;
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {
        _step = 0;
        _error = null;
      });
    }
  }

  Future<void> _submit() async {
    String? err;
    if (_name.text.trim().length < 2) {
      err = 'Isi nama lengkap Anda.';
    } else if (!_email.text.contains('@')) {
      err = 'Isi email yang benar, misalnya nama@contoh.com.';
    } else if (_phone.text.trim().length < 8) {
      err = 'Isi nomor HP yang aktif, misalnya 081234567890.';
    } else if (!passwordOk(_password.text)) {
      err = 'Kata sandi belum memenuhi dua syarat di atas.';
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
      await s.session.register(name: _name.text, email: _email.text, phone: _phone.text, password: _password.text, role: _role!);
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

  Widget _roleCard(String role, String title, String hint, IconData icon) {
    final on = _role == role;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        inMutuallyExclusiveGroup: true,
        checked: on,
        button: true,
        child: Panel(
          color: on ? C.daun100 : C.putih,
          borderColor: on ? C.daun700 : C.garis,
          onTap: () => setState(() {
            _role = role;
            _error = null;
          }),
          child: Row(
            children: [
              Icon(icon, color: C.daun700, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: T.title),
                    Text(hint, style: T.muted),
                  ],
                ),
              ),
              Icon(on ? Icons.radio_button_checked : Icons.radio_button_unchecked, color: on ? C.daun700 : C.lumut, size: 22),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthPage(
        onBack: _back,
        step: 'Langkah ${_step + 1} dari 2',
        children: _step == 0
            ? [
                Semantics(header: true, child: const Text('Anda ingin apa?', style: T.h1)),
                const SizedBox(height: 14),
                _roleCard('INVESTOR', 'Menanam', 'Danai pohon dan pantau tumbuhnya.', Icons.eco_outlined),
                _roleCard('FARMER', 'Mengelola kebun', 'Kerjakan budidaya sebagai Cultivator Online. Petani pemilik lahan juga bisa.', Icons.spa_outlined),
                _roleCard('BUYER', 'Membeli hasil panen', 'Beli langsung dari Cultivator Online.', Icons.storefront_outlined),
                ErrorText(_error),
                const SizedBox(height: 8),
                PrimaryButton(
                  'Lanjut',
                  onPressed: () {
                    if (_role == null) {
                      setState(() => _error = 'Pilih dulu salah satu.');
                    } else {
                      setState(() {
                        _step = 1;
                        _error = null;
                      });
                    }
                  },
                ),
              ]
            : [
                Semantics(header: true, child: const Text('Data diri Anda', style: T.h1)),
                _field('Nama lengkap', _name, caps: TextCapitalization.words, autofill: const [AutofillHints.name]),
                _field('Email', _email, keyboard: TextInputType.emailAddress, autofill: const [AutofillHints.email]),
                _field('Nomor HP', _phone, keyboard: TextInputType.phone, autofill: const [AutofillHints.telephoneNumber]),
                PasswordField(label: 'Kata sandi', controller: _password, isNew: true, onChanged: (_) => setState(() {})),
                PasswordRules(_password.text),
                ErrorText(_error),
                const SizedBox(height: 16),
                PrimaryButton('Daftar', busy: _busy, onPressed: _submit),
              ],
      ),
    );
  }
}

/// Lupa kata sandi, tiga langkah: 1) Email 2) Kode 6 angka 3) Kata sandi baru.
/// Jawaban server sama untuk email terdaftar maupun tidak.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});
  final String email;
  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  static const _wait = 60;
  int _step = 0;
  late final _email = TextEditingController(text: widget.email);
  final _code = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  String? _demoCode;
  bool _busy = false;
  int _left = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_email, _code, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() {
        _step -= 1;
        _error = null;
      });
    }
  }

  /// Batas server: 5 permintaan kode dan 15 percobaan per 15 menit.
  String? _limited(Object e) =>
      e is ApiException && e.status == 429 ? 'Terlalu sering mencoba. Tunggu 15 menit, lalu coba lagi.' : null;

  void _countdown() {
    _timer?.cancel();
    _left = _wait;
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() => _left -= 1);
      if (_left <= 0) t.cancel();
    });
  }

  Future<void> _sendCode() async {
    final email = _email.text.trim();
    if (!email.contains('@')) {
      setState(() => _error = 'Isi email yang benar, misalnya nama@contoh.com.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final r = await AppScope.of(context).api.post('/auth/forgot-password', body: {'email': email}, auth: false);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _demoCode = r is Map && r['demoCode'] is String ? r['demoCode'] as String : null;
        _code.clear();
        _step = 1;
      });
      _countdown();
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = _limited(e) ?? errorMessage(e);
        });
      }
    }
  }

  void _checkCode() {
    if (_code.text.length != 6) {
      setState(() => _error = 'Kode terdiri dari 6 angka. Periksa lagi email Anda.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _step = 2;
      _error = null;
    });
  }

  Future<void> _reset() async {
    if (!passwordOk(_password.text)) {
      setState(() => _error = 'Kata sandi belum memenuhi dua syarat di atas.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final email = _email.text.trim();
    try {
      await AppScope.of(context).api
          .post('/auth/reset-password', body: {'email': email, 'code': _code.text, 'password': _password.text}, auth: false);
      if (nav.mounted) nav.pop(email);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _limited(e) ?? errorMessage(e);
        // Kode salah atau kedaluwarsa: kembali ke langkah kode, isian kata sandi tidak hilang.
        if (e is ApiException && e.code == 'INVALID_CODE') _step = 1;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = switch (_step) {
      0 => [
        Semantics(header: true, child: const Text('Lupa kata sandi?', style: T.h1)),
        const SizedBox(height: 8),
        const Text('Isi email akun Anda. Kami kirim kode 6 angka untuk membuat kata sandi baru.', style: T.body),
        _field(
          'Email',
          _email,
          keyboard: TextInputType.emailAddress,
          autofill: const [AutofillHints.email],
          onSubmitted: (_) => _sendCode(),
        ),
        ErrorText(_error),
        const SizedBox(height: 16),
        PrimaryButton('Kirim kode', busy: _busy, onPressed: _sendCode),
      ],
      1 => [
        Semantics(header: true, child: const Text('Masukkan kode', style: T.h1)),
        const SizedBox(height: 8),
        const Text('Kode 6 angka dikirim bila email Anda terdaftar. Berlaku 15 menit.', style: T.body),
        if (_demoCode != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Notice('Versi pratinjau: email belum dikirim. Kode Anda $_demoCode', icon: Icons.info_outline),
          ),
        const FieldLabel('Kode 6 angka'),
        Semantics(
          label: 'Kode 6 angka',
          child: TextField(
            controller: _code,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            // Menempel "482 913" atau "482-913" tetap menghasilkan 6 angka.
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
            textAlign: TextAlign.center,
            style: T.h1.copyWith(letterSpacing: 10, fontFeatures: tabular),
            onChanged: (_) => _error == null ? null : setState(() => _error = null),
            onSubmitted: (_) => _checkCode(),
          ),
        ),
        ErrorText(_error),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerLeft,
          child: _left > 0
              ? Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Kirim ulang dalam $_left detik', style: T.small),
                )
              : TextButton(onPressed: _busy ? null : _sendCode, child: const Text('Kirim ulang kode')),
        ),
        const SizedBox(height: 4),
        PrimaryButton('Lanjut', busy: _busy, onPressed: _checkCode),
      ],
      _ => [
        Semantics(header: true, child: const Text('Kata sandi baru', style: T.h1)),
        PasswordField(label: 'Kata sandi baru', controller: _password, isNew: true, onChanged: (_) => setState(() {})),
        PasswordRules(_password.text),
        ErrorText(_error),
        const SizedBox(height: 16),
        PrimaryButton('Simpan kata sandi', busy: _busy, onPressed: _reset),
      ],
    };
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: AuthPage(onBack: _back, step: 'Langkah ${_step + 1} dari 3', children: children),
    );
  }
}

/// Akun > Ganti kata sandi.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _old = TextEditingController();
  final _new = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _old.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    String? err;
    if (_old.text.isEmpty) {
      err = 'Isi kata sandi Anda yang sekarang.';
    } else if (!passwordOk(_new.text)) {
      err = 'Kata sandi baru belum memenuhi dua syarat di atas.';
    } else if (_new.text == _old.text) {
      err = 'Kata sandi baru harus berbeda dari yang sekarang.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.of(context).api
      // refreshToken dikirim supaya sesi di HP ini tetap masuk; sesi lain dicabut server.
      .post(
        '/auth/change-password',
        body: {'currentPassword': _old.text, 'newPassword': _new.text, 'refreshToken': ?AppScope.of(context).api.tokens?.refresh},
      );
      messenger.showSnackBar(const SnackBar(content: Text('Kata sandi sudah diganti.')));
      if (nav.mounted) nav.pop();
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
  Widget build(BuildContext context) => AppPage(
    showBack: true,
    topLabel: 'Akun',
    thick: true,
    bottom: PrimaryButton('Simpan kata sandi', busy: _busy, onPressed: _save),
    children: [
      Semantics(header: true, child: const Text('Ganti kata sandi', style: T.h1)),
      PasswordField(label: 'Kata sandi sekarang', controller: _old),
      PasswordField(label: 'Kata sandi baru', controller: _new, isNew: true, onChanged: (_) => setState(() {})),
      PasswordRules(_new.text),
      ErrorText(_error),
    ],
  );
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
      thick: true,
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PrimaryButton('Simpan', busy: _busy, onPressed: _save),
          const SizedBox(height: 10),
          SecondaryButton(
            'Coba sambungan',
            icon: Icons.wifi_tethering,
            onPressed: _busy
                ? null
                : () {
                    final uri = _read();
                    if (uri != null) _check(uri);
                  },
          ),
        ],
      ),
      children: [
        Semantics(header: true, child: const Text('Sambungkan ke server', style: T.h1)),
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
