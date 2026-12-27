import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../core/api.dart';
import '../core/device.dart';
import '../core/report_queue.dart';
import '../core/session.dart';
import 'brand.dart';
import 'theme.dart';

/// Layanan aplikasi untuk semua layar.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.api,
    required this.session,
    required this.queue,
    required this.device,
    this.demoLogin = false,
    this.serverSetting = false,
    required super.child,
  });
  final ApiClient api;
  final Session session;
  final ReportQueue queue;
  final Device device;

  /// Tombol "Masuk dengan akun demo" (hanya debug atau --dart-define=DEMO=true).
  final bool demoLogin;

  /// Pengaturan "Alamat server" di layar masuk (hanya build demo).
  final bool serverSetting;

  static AppScope of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => false;
}

const double maxContentWidth = 720;

/// Kerangka layar: isi bisa digulir, satu tombol utama menempel di bawah
/// (jangkauan jempol), lebar isi paling banyak 720.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    this.topLabel,
    this.showBack = false,
    this.onBack,
    this.header,
    required this.children,
    this.bottom,
    this.onRefresh,
    this.padBottom = true,
    this.scrollKey,
  });

  final String? topLabel;
  final bool showBack;
  final VoidCallback? onBack;
  final Widget? header;
  final List<Widget> children;
  final Widget? bottom;
  final Future<void> Function()? onRefresh;
  final bool padBottom;

  /// Ganti kunci ini saat isi berganti langkah, supaya gulir kembali ke atas.
  final Key? scrollKey;

  @override
  Widget build(BuildContext context) {
    Widget list = ListView(
      key: scrollKey,
      padding: EdgeInsets.fromLTRB(20, showBack || topLabel != null ? 8 : 28, 20, 24),
      physics: const AlwaysScrollableScrollPhysics(),
      children: children,
    );
    if (onRefresh != null) list = RefreshIndicator(onRefresh: onRefresh!, color: C.daun700, child: list);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: maxContentWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (showBack || topLabel != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 12, 20, 0),
                    child: Row(
                      children: [
                        if (showBack)
                          IconButton(
                            onPressed: onBack ?? () => Navigator.of(context).maybePop(),
                            icon: const Icon(Icons.chevron_left, size: 28, color: C.daun900),
                            tooltip: 'Kembali',
                            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          )
                        else
                          const SizedBox(width: 12),
                        if (topLabel != null)
                          Expanded(child: Semantics(header: true, child: Text(topLabel!, style: T.strong))),
                      ],
                    ),
                  ),
                if (header != null) Padding(padding: const EdgeInsets.fromLTRB(20, 8, 20, 0), child: header),
                Expanded(child: list),
                if (bottom != null)
                  Padding(padding: EdgeInsets.fromLTRB(20, 8, 20, padBottom ? 16 : 8), child: bottom),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Tombol utama: 56 px, selebar layar. Satu per layar.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(this.label, {super.key, required this.onPressed, this.icon, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        onPressed: busy ? null : onPressed,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (busy)
              const Padding(
                padding: EdgeInsets.only(right: 12),
                child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5, color: C.lumut)),
              )
            else if (icon != null)
              Padding(padding: const EdgeInsets.only(right: 10), child: Icon(icon, size: 22)),
            Flexible(child: Text(busy ? 'Sebentar…' : label, textAlign: TextAlign.center)),
          ],
        ),
      ),
    );
  }
}

class SecondaryButton extends StatelessWidget {
  const SecondaryButton(this.label, {super.key, required this.onPressed, this.icon});
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onPressed,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) Padding(padding: const EdgeInsets.only(right: 10), child: Icon(icon, size: 22)),
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      );
}

enum Tone { good, attention, neutral, bad }

/// Status selalu kata + warna, tidak pernah warna saja.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.text, {super.key, this.tone = Tone.neutral});
  final String text;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      Tone.good => (C.daun100, C.daun900),
      Tone.attention => (C.kunyit, C.daun900),
      Tone.neutral => (C.daun100, C.daun900),
      Tone.bad => (C.bahaya, C.putih),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(text, style: T.small.copyWith(color: fg, fontWeight: FontWeight.w600)),
    );
  }
}

/// Kotak putih bergaris, sudut 12.
class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.onTap, this.borderColor = C.garis, this.color = C.putih, this.padding});
  final Widget child;
  final VoidCallback? onTap;
  final Color borderColor;
  final Color color;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: borderColor));
    final inner = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Padding(padding: padding ?? const EdgeInsets.symmetric(horizontal: 16, vertical: 14), child: child),
    );
    return Material(
      color: color,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? inner : InkWell(onTap: onTap, child: inner),
    );
  }
}

/// Catatan satu kalimat dengan ikon, misalnya keadaan antrean.
class Notice extends StatelessWidget {
  const Notice(this.text, {super.key, this.icon = Icons.cloud_outlined, this.iconColor = C.jati, this.onTap, this.boxed = true});
  final String text;
  final IconData icon;
  final Color iconColor;
  final VoidCallback? onTap;
  final bool boxed;

  @override
  Widget build(BuildContext context) {
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(top: 2, right: 12), child: Icon(icon, size: 22, color: iconColor)),
        Expanded(child: Text(text, style: T.body)),
        if (onTap != null) const Padding(padding: EdgeInsets.only(left: 8, top: 2), child: Icon(Icons.chevron_right, color: C.lumut)),
      ],
    );
    return boxed ? Panel(onTap: onTap, child: row) : row;
  }
}

/// Baris "label ... nilai" dengan garis bawah. Membungkus bila huruf diperbesar.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.garis))),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            runSpacing: 2,
            children: [
              Text(label, style: T.muted),
              Text(value, style: T.strong.copyWith(fontFeatures: tabular)),
            ],
          ),
        ),
      );
}

/// Baris daftar bergaris bawah dengan ikon, judul, keterangan, dan ekor (lencana).
class ListRow extends StatelessWidget {
  const ListRow({super.key, this.icon, required this.title, this.subtitle, this.trailing, this.onTap, this.leading});
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.garis))),
      child: Row(
        children: [
          if (leading != null) Padding(padding: const EdgeInsets.only(right: 14), child: leading),
          if (icon != null) Padding(padding: const EdgeInsets.only(right: 14), child: Icon(icon, color: C.daun700, size: 26)),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: T.title),
                if (subtitle != null && subtitle!.isNotEmpty) Text(subtitle!, style: T.muted),
              ],
            ),
          ),
          if (trailing != null) Padding(padding: const EdgeInsets.only(left: 10), child: trailing),
        ],
      ),
    );
    if (onTap == null) return MergeSemantics(child: content);
    return MergeSemantics(child: InkWell(onTap: onTap, child: content));
  }
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) =>
      Padding(padding: const EdgeInsets.only(top: 18, bottom: 6), child: Text(text, style: T.label));
}

/// Pesan gagal: sebab + langkah berikutnya, di dekat isian.
class ErrorText extends StatelessWidget {
  const ErrorText(this.text, {super.key});
  final String? text;
  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Semantics(
          liveRegion: true,
          child: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                    padding: EdgeInsets.only(right: 8, top: 2), child: Icon(Icons.error_outline, color: C.bahaya, size: 20)),
                Expanded(child: Text(text!, style: T.body.copyWith(color: C.bahaya))),
              ],
            ),
          ),
        );
}

void toast(BuildContext context, String text, {String? actionLabel, VoidCallback? onAction}) {
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    content: Text(text),
    duration: Duration(seconds: actionLabel == null ? 3 : 6),
    action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}),
  ));
}

/// Konfirmasi untuk uang dan pembatalan.
Future<bool> confirm(BuildContext context,
    {required String title, required String body, required String yes, String no = 'Kembali'}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(body)),
      actionsOverflowButtonSpacing: 8,
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
        FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 48)),
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes)),
      ],
    ),
  );
  return r == true;
}

String errorMessage(Object e) => e is ApiException
    ? e.message
    : (e is DeviceDenied ? e.message : 'Terjadi kesalahan di aplikasi. Tutup layar ini, lalu coba lagi.');

/// Memuat data dengan tiga keadaan: memuat, gagal (sebab + coba lagi), dan berisi.
class Loader<D> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.padding = const EdgeInsets.only(top: 48)});
  final Future<D> Function() load;
  final Widget Function(BuildContext context, D data, Future<void> Function() reload) builder;
  final EdgeInsets padding;

  @override
  State<Loader<D>> createState() => LoaderState<D>();
}

class LoaderState<D> extends State<Loader<D>> {
  D? _data;
  Object? _error;
  bool _loading = true;
  int _seq = 0;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    final seq = ++_seq;
    if (_data == null) setState(() => _loading = true);
    try {
      final d = await widget.load();
      if (!mounted || seq != _seq) return;
      setState(() {
        _data = d;
        _error = null;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d != null) {
      // Data lama tetap tampil bila pembaruan gagal (misalnya sinyal hilang).
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Notice('Belum bisa memperbarui. Yang tampil adalah data terakhir.',
                  icon: Icons.cloud_off_outlined, onTap: reload),
            ),
          widget.builder(context, d, reload),
        ],
      );
    }
    if (_loading) {
      return Padding(
        padding: widget.padding,
        child: Semantics(
          label: 'Sedang memuat',
          child: const Column(children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            ExcludeSemantics(child: Text('Memuat…', style: T.muted)),
          ]),
        ),
      );
    }
    return Padding(
      padding: widget.padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.cloud_off_outlined, color: C.jati, size: 36),
          const SizedBox(height: 12),
          Text(errorMessage(_error!), style: T.body, textAlign: TextAlign.center),
          const SizedBox(height: 16),
          SecondaryButton('Coba lagi', onPressed: reload, icon: Icons.refresh),
        ],
      ),
    );
  }
}

/// Keadaan kosong: satu kalimat yang menjelaskan apa yang akan muncul di sini.
class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.art = ArtKind.tree});
  final String text;
  final ArtKind art;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Column(children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(width: 120, height: 120, child: ExcludeSemantics(child: PlaceholderArt(kind: art, label: ''))),
          ),
          const SizedBox(height: 16),
          Text(text, style: T.muted, textAlign: TextAlign.center),
        ]),
      );
}

/// Foto dari server. Bila belum ada atau gagal dimuat: ilustrasi NANDUR, bukan ikon rusak.
class Photo extends StatelessWidget {
  const Photo({super.key, this.url, this.bytes, required this.kind, required this.label, this.radius = 12});
  final String? url;
  final Uint8List? bytes;
  final ArtKind kind;
  final String label;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    final art = PlaceholderArt(kind: kind, label: '$label (belum ada foto)');
    final full = api.fileUrl(url);
    Widget child;
    if (bytes != null) {
      child = Image.memory(bytes!, fit: BoxFit.cover, semanticLabel: label, errorBuilder: (_, _, _) => art);
    } else if (full != null) {
      child = Image.network(
        full,
        fit: BoxFit.cover,
        semanticLabel: label,
        headers: api.authHeadersFor(full),
        errorBuilder: (_, _, _) => art,
        loadingBuilder: (c, w, p) => p == null ? w : const ColoredBox(color: C.daun100),
      );
    } else {
      child = art;
    }
    return ClipRRect(borderRadius: BorderRadius.circular(radius), child: child);
  }
}
