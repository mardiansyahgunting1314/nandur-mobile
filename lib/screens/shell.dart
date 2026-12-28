import 'package:material_ui/material_ui.dart';

import '../core/labels.dart';
import '../core/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'auth.dart' show ChangePasswordScreen;
import 'farmer.dart';
import 'more.dart';
import 'investor.dart';
import 'market.dart';

class _Tab {
  const _Tab(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Rumah tiap peran: paling banyak 3 tab. Layar lebar memakai navigasi samping.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.user});
  final User user;
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  /// Kunci global: tab yang terbuka (isian, gulir, data) ikut pindah saat layar diputar
  /// dan navigasi berganti dari bawah ke samping.
  final _tabKeys = List.generate(3, (_) => GlobalKey());

  void _go(int i) => setState(() => _index = i);

  @override
  Widget build(BuildContext context) {
    final role = widget.user.role;
    final (tabs, body) = switch (role) {
      'FARMER' => (
          const [_Tab('Tugas', Icons.list_alt_outlined), _Tab('Kebun', Icons.spa_outlined), _Tab('Akun', Icons.person_outline)],
          switch (_index) { 0 => const TasksTab(), 1 => const KebunTab(), _ => const AccountTab() },
        ),
      'BUYER' => (
          const [
            _Tab('Pasar', Icons.storefront_outlined),
            _Tab('Pesanan', Icons.receipt_long_outlined),
            _Tab('Akun', Icons.person_outline)
          ],
          switch (_index) { 0 => MarketTab(onOrdered: () => _go(1)), 1 => const OrdersTab(), _ => const AccountTab() },
        ),
      _ => (
          const [_Tab('Pohon saya', Icons.eco_outlined), _Tab('Tanam', Icons.add), _Tab('Akun', Icons.person_outline)],
          switch (_index) {
            0 => MyTreesTab(onPlant: () => _go(1)),
            1 => PlantTab(onPlanted: () => _go(0)),
            _ => const AccountTab()
          },
        ),
    };
    final width = MediaQuery.sizeOf(context).width;
    final content = KeyedSubtree(key: _tabKeys[_index], child: body);
    if (width >= railWidth) {
      // Tablet tegak: ikon di atas label, supaya isi dapat tempat. Mendatar: berdampingan.
      final compact = width < wideRailWidth;
      final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
      return KebunPagi(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: compact ? 96 * scale.clamp(1, 2) : 220,
                  child: Glass(
                    kind: GlassKind.dark,
                    blur: true,
                    padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10, vertical: compact ? 6 : 16),
                    child: Semantics(
                      label: 'Menu utama',
                      container: true,
                      // Bisa digulir: layar mendatar yang pendek dengan huruf besar tidak terpotong.
                      child: SingleChildScrollView(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                          for (var i = 0; i < tabs.length; i++)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _NavItem(tab: tabs[i], selected: i == _index, onTap: () => _go(i), rail: !compact),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(child: content),
            ]),
          ),
        ),
      );
    }
    return KebunPagi(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: MediaQuery.removePadding(context: context, removeBottom: true, child: content),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: Glass(
              kind: GlassKind.dark,
              blur: true,
              padding: const EdgeInsets.all(6),
              child: Semantics(
                label: 'Menu utama',
                container: true,
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (var i = 0; i < tabs.length; i++)
                      Expanded(child: _NavItem(tab: tabs[i], selected: i == _index, onTap: () => _go(i))),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Butir navigasi: selalu ikon + label. Yang terpilih menjadi pil putih di atas kaca gelap.
class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected, required this.onTap, this.rail = false});
  final _Tab tab;
  final bool selected;
  final bool rail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? C.daun900 : C.putih;
    final icon = Icon(tab.icon, color: color, size: 24);
    final label = Text(tab.label,
        textAlign: rail ? TextAlign.start : TextAlign.center,
        maxLines: 2,
        style: (rail ? T.body : T.small).copyWith(color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w600));
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? C.putih : const Color(0x0012372A),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: rail ? const EdgeInsets.symmetric(vertical: 10, horizontal: 12) : const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
            child: rail
                ? Row(children: [icon, const SizedBox(width: 12), Expanded(child: label)])
                : Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [icon, const SizedBox(height: 2), label]),
          ),
        ),
      ),
    );
  }
}

/// Tab Akun: siapa yang masuk, ganti peran (akun demo), keluar.
class AccountTab extends StatefulWidget {
  const AccountTab({super.key});
  @override
  State<AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<AccountTab> {
  bool _busy = false;
  String? _error;

  /// Sebelum meninggalkan akun: beri tahu bila ada laporan yang belum terkirim.
  Future<bool> _okToLeave(String yes) async {
    final q = AppScope.of(context).queue;
    final n = q.waiting.length + q.drafts.length + q.failed.length;
    if (n == 0) return true;
    return confirm(context,
        title: '$n laporan belum terkirim',
        body: 'Laporan tetap tersimpan di HP ini untuk akun ini saja, dan terkirim saat akun ini masuk lagi${AppScope.of(context).api.offline ? '' : ' dan ada sinyal'}.',
        yes: yes);
  }

  Future<void> _switch(String role) async {
    if (!await _okToLeave('Ganti peran') || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).session.switchDemoRole(role);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorMessage(e);
        });
      }
    }
  }

  void _push(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  Future<void> _logout() async {
    if (!await _okToLeave('Keluar') || !mounted) return;
    await AppScope.of(context).session.logout();
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    final u = s.session.user;
    if (u == null) return const SizedBox.shrink();
    return AppPage(
      wide: u.demo,
      padBottom: false,
      bottom: SecondaryButton('Keluar', icon: Icons.logout, onPressed: _busy ? null : _logout),
      children: [
        Semantics(header: true, child: const Text('Akun', style: T.h1)),
        const SizedBox(height: 8),
        // Tanpa "Ganti peran" tidak ada panel kedua: satu kolom selebar lembar.
        TwoPane(gap: u.demo ? 24 : 0, minWidth: u.demo ? 600 : double.infinity, first: [
          InfoRow('Nama', u.name),
          InfoRow('Masuk sebagai', roleLabel(u.role)),
          if (u.email.isNotEmpty) InfoRow('Email', u.email),
          const SizedBox(height: 12),
          if (u.role == 'FARMER')
            ListRow(
                icon: Icons.verified_user_outlined,
                title: 'Verifikasi Cultivator Online',
                subtitle: verificationLabel(u.verificationStatus),
                trailing: const Icon(Icons.chevron_right, color: C.lumut),
                onTap: () => _push(const VerificationScreen())),
          if (u.role == 'INVESTOR')
            ListRow(
                icon: Icons.landscape_outlined,
                title: 'Lahan saya',
                subtitle: 'Ajukan lahan Anda untuk ditanami',
                trailing: const Icon(Icons.chevron_right, color: C.lumut),
                onTap: () => _push(const LandsScreen())),
          if (u.role != 'BUYER')
            ListRow(
                icon: Icons.menu_book_outlined,
                title: 'Panduan perawatan',
                subtitle: 'Bisa dibaca tanpa sinyal',
                trailing: const Icon(Icons.chevron_right, color: C.lumut),
                onTap: () => _push(const CareGuideScreen())),
          ListRow(
              icon: Icons.lock_outline,
              title: 'Ganti kata sandi',
              trailing: const Icon(Icons.chevron_right, color: C.lumut),
              onTap: () => _push(const ChangePasswordScreen())),
          if (s.serverSetting || s.api.offline)
            ListRow(
                icon: Icons.bug_report_outlined,
                title: 'Diagnostik',
                subtitle: s.api.offline ? 'Versi dan data di HP ini' : 'Versi, sambungan, dan antrean laporan',
                trailing: const Icon(Icons.chevron_right, color: C.lumut),
                onTap: () => _push(const DebugScreen())),
        ], second: [
          if (u.demo) ...[
            const Text('Ganti peran', style: T.h2),
            const SizedBox(height: 4),
            const Text('Lihat NANDUR dari sisi peran lain. Versi pratinjau ini berisi data contoh.', style: T.muted),
            const SizedBox(height: 4),
            if (_busy)
              const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator(semanticsLabel: 'Mengganti peran')))
            else
              for (final (role, hint, icon) in const [
                ('INVESTOR', 'Menanam dan memantau pohon', Icons.eco_outlined),
                ('FARMER', 'Mengerjakan tugas dan melapor', Icons.list_alt_outlined),
                ('BUYER', 'Membeli hasil panen', Icons.storefront_outlined),
              ])
                if (role != u.role)
                  ListRow(
                      icon: icon,
                      title: 'Jadi ${roleLabel(role)}',
                      subtitle: hint,
                      trailing: const Icon(Icons.chevron_right, color: C.lumut),
                      onTap: () => _switch(role)),
            ErrorText(_error),
          ],
        ]),
      ],
    );
  }
}

/// Pengelola memakai web.
class AdminNotice extends StatelessWidget {
  const AdminNotice({super.key});
  @override
  Widget build(BuildContext context) => AppPage(
        bottom: SecondaryButton('Keluar', icon: Icons.logout, onPressed: () => AppScope.of(context).session.logout()),
        children: [
          const SizedBox(height: 24),
          Semantics(header: true, child: const Text('Pengelola memakai web', style: T.h1)),
          const SizedBox(height: 8),
          const Text('Verifikasi, pencairan dana, dan tinjauan laporan dikerjakan di NANDUR versi web. Buka dari komputer Anda.',
              style: T.body),
        ],
      );
}
