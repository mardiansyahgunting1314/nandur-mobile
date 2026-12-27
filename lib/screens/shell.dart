import 'package:material_ui/material_ui.dart';

import '../core/labels.dart';
import '../core/models.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'farmer.dart';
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
    final wide = MediaQuery.sizeOf(context).width >= 720;
    final content = KeyedSubtree(key: ValueKey(_index), child: body);
    if (wide) {
      return Scaffold(
        body: SafeArea(
          child: Row(children: [
            Container(
              width: 220,
              decoration: const BoxDecoration(color: C.putih, border: Border(right: BorderSide(color: C.garis))),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
              child: Semantics(
                label: 'Menu utama',
                container: true,
                child: Column(children: [
                  for (var i = 0; i < tabs.length; i++)
                    _NavItem(tab: tabs[i], selected: i == _index, onTap: () => _go(i), rail: true),
                ]),
              ),
            ),
            Expanded(child: content),
          ]),
        ),
      );
    }
    return Scaffold(
      body: MediaQuery.removePadding(context: context, removeBottom: true, child: content),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(color: C.putih, border: Border(top: BorderSide(color: C.garis))),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
            child: Semantics(
              label: 'Menu utama',
              container: true,
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (var i = 0; i < tabs.length; i++)
                  Expanded(child: _NavItem(tab: tabs[i], selected: i == _index, onTap: () => _go(i))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.tab, required this.selected, required this.onTap, this.rail = false});
  final _Tab tab;
  final bool selected;
  final bool rail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? C.daun900 : C.lumut;
    final icon = Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 3),
      decoration: BoxDecoration(color: selected && !rail ? C.daun100 : Colors.transparent, borderRadius: BorderRadius.circular(6)),
      child: Icon(tab.icon, color: color, size: 24),
    );
    final label = Text(tab.label,
        textAlign: rail ? TextAlign.start : TextAlign.center,
        maxLines: 2,
        style: (rail ? T.body : T.small).copyWith(color: color, fontWeight: selected ? FontWeight.w700 : FontWeight.w500));
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(color: selected && rail ? C.daun100 : null, borderRadius: BorderRadius.circular(6)),
          padding: rail ? const EdgeInsets.symmetric(vertical: 10) : EdgeInsets.zero,
          child: rail
              ? Row(children: [icon, Expanded(child: label)])
              : Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [icon, const SizedBox(height: 4), label]),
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
        body: 'Laporan tetap tersimpan di HP ini untuk akun ini saja, dan terkirim saat akun ini masuk lagi dan ada sinyal.',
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
      padBottom: false,
      bottom: SecondaryButton('Keluar', icon: Icons.logout, onPressed: _busy ? null : _logout),
      children: [
        Semantics(header: true, child: const Text('Akun', style: T.h1)),
        const SizedBox(height: 8),
        InfoRow('Nama', u.name),
        InfoRow('Masuk sebagai', roleLabel(u.role)),
        if (u.email.isNotEmpty) InfoRow('Email', u.email),
        if (u.demo) ...[
          const SizedBox(height: 24),
          const Text('Ganti peran', style: T.h2),
          const SizedBox(height: 4),
          const Text('Akun demo bisa mencoba tiga peran. Semua datanya contoh.', style: T.muted),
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
