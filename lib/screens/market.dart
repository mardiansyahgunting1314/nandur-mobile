import 'package:material_ui/material_ui.dart';

import '../core/labels.dart';
import '../core/models.dart';
import '../ui/brand.dart';
import '../ui/theme.dart';
import '../ui/widgets.dart';
import 'more.dart';
import 'farmer.dart' show decimalOnly;

/// Tab Pasar (pembeli): hasil panen yang dijual dengan harga tetap.
class MarketTab extends StatefulWidget {
  const MarketTab({super.key, required this.onOrdered});
  final VoidCallback onOrdered;
  @override
  State<MarketTab> createState() => _MarketTabState();
}

class _MarketTabState extends State<MarketTab> {
  final _loader = GlobalKey<LoaderState<List<Listing>>>();
  final _q = TextEditingController();

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    return AppPage(
      onRefresh: () async => _loader.currentState?.reload(),
      wide: true,
      padBottom: false,
      sheet: false,
      children: [
        Semantics(header: true, child: const Text('Pasar', style: T.h1)),
        const SizedBox(height: 4),
        const Text('Hasil panen langsung dari kebun mitra.', style: T.body),
        const SizedBox(height: 16),
        Semantics(
          label: 'Cari hasil panen',
          child: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search, color: C.lumut), hintText: 'Cari, misalnya durian', hintStyle: T.muted),
            onSubmitted: (_) => _loader.currentState?.reload(),
          ),
        ),
        const SizedBox(height: 8),
        Loader<List<Listing>>(
          key: _loader,
          load: () async => (await api.list('/listings', query: {'q': _q.text.trim()}, auth: false))
              .items
              .map(Listing.new)
              .where((l) => l.status == 'OPEN' || l.status.isEmpty)
              .toList(),
          builder: (context, list, reload) {
            if (list.isEmpty) {
              return EmptyState(
                  _q.text.trim().isEmpty
                      ? 'Belum ada hasil panen yang dijual. Coba lihat lagi nanti.'
                      : 'Tidak ada hasil untuk "${_q.text.trim()}". Coba kata lain.',
                  art: ArtKind.produce);
            }
            return AdaptiveGrid(children: [
              for (final l in list)
                Panel(
                  onTap: () async {
                    final ok = await Navigator.of(context)
                        .push<bool>(MaterialPageRoute(builder: (_) => ListingScreen(listing: l)));
                    if (ok == true) widget.onOrdered();
                  },
                  padding: const EdgeInsets.all(12),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(width: 76, height: 76, child: Photo(url: l.photoUrl, kind: ArtKind.produce, label: 'Foto ${l.title}', radius: 12)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(l.title, style: T.title),
                        Text('${rupiah(l.pricePerUnit)} per ${l.unit}', style: T.strong.copyWith(fontFeatures: tabular)),
                        Text('Tersedia ${num1(l.availableQuantity)} ${l.unit}${l.place.isEmpty ? '' : ', ${l.place}'}', style: T.muted),
                      ]),
                    ),
                  ]),
                ),
            ]);
          },
        ),
      ],
    );
  }
}

class ListingScreen extends StatefulWidget {
  const ListingScreen({super.key, required this.listing});
  final Listing listing;
  @override
  State<ListingScreen> createState() => _ListingScreenState();
}

class _ListingScreenState extends State<ListingScreen> {
  final _qty = TextEditingController();
  final _address = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _buy() async {
    final l = widget.listing;
    final q = parseNum(_qty.text);
    String? err;
    if (q == null || q <= 0) {
      err = 'Isi jumlah yang ingin dibeli, dalam ${l.unit}.';
    } else if (q > l.availableQuantity) {
      err = 'Yang tersedia hanya ${num1(l.availableQuantity)} ${l.unit}. Kurangi jumlahnya.';
    } else if (_address.text.trim().length < 10) {
      err = 'Isi alamat kirim dengan lengkap: jalan, desa, kecamatan, kabupaten.';
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    final total = (q! * l.pricePerUnit).round();
    final ok = await confirm(context,
        title: 'Pesan sekarang?',
        body: '${num1(q)} ${l.unit} ${l.title}\nPerkiraan total ${rupiah(total)}.\nPenjual akan memeriksa pesanan Anda.',
        yes: 'Ya, pesan');
    if (!ok || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context)
          .api
          .post('/orders', body: {'listingId': l.id, 'quantity': q, 'shippingAddress': _address.text.trim()});
      if (!mounted) return;
      toast(context, 'Pesanan dibuat. Lihat kemajuannya di Pesanan.');
      Navigator.pop(context, true);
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
    final l = widget.listing;
    final q = parseNum(_qty.text) ?? 0;
    final canBuy = AppScope.of(context).session.user?.role == 'BUYER';
    return AppPage(
      showBack: true,
      topLabel: 'Pasar',
      wide: true,
      bottom: canBuy ? PrimaryButton('Beli', busy: _busy, onPressed: _buy) : null,
      children: [
        TwoPane(first: [
          AspectRatio(aspectRatio: 16 / 9, child: Photo(url: l.photoUrl, kind: ArtKind.produce, label: 'Foto ${l.title}')),
          const SizedBox(height: 16),
          Semantics(header: true, child: Text(l.title, style: T.h1)),
          const SizedBox(height: 4),
          Text('${rupiah(l.pricePerUnit)} per ${l.unit}', style: T.h2.copyWith(fontFeatures: tabular)),
          InfoRow('Tersedia', '${num1(l.availableQuantity)} ${l.unit}'),
          if (l.place.isNotEmpty) InfoRow('Asal', l.place),
          if (l.shippingNote.isNotEmpty) InfoRow('Cara kirim', l.shippingNote),
        ], gap: 0, second: [
          if (canBuy) ...[
            const FieldLabel('Jumlah'),
            Semantics(
              label: 'Jumlah, dalam ${l.unit}',
              child: TextField(
                  controller: _qty,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: decimalOnly,
                  style: T.h2.copyWith(fontFeatures: tabular),
                  decoration: InputDecoration(suffixText: l.unit),
                  onChanged: (_) => setState(() => _error = null)),
            ),
            const FieldLabel('Alamat kirim'),
            Semantics(
              label: 'Alamat kirim',
              child: TextField(
                  controller: _address,
                  maxLines: 3,
                  onChanged: (_) {
                    if (_error != null) setState(() => _error = null);
                  },
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(helperText: 'Jalan, desa, kecamatan, kabupaten.')),
            ),
            if (q > 0)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text('Perkiraan total ${rupiah((q * l.pricePerUnit).round())}', style: T.strong.copyWith(fontFeatures: tabular)),
              ),
            ErrorText(_error),
          ],
        ]),
      ],
    );
  }
}

/// Satu pesanan dengan satu tindakan berikutnya, sesuai peran.
class OrderRow extends StatefulWidget {
  const OrderRow({super.key, required this.order, required this.seller, required this.onChanged});
  final Order order;
  final bool seller;
  final Future<void> Function() onChanged;
  @override
  State<OrderRow> createState() => _OrderRowState();
}

class _OrderRowState extends State<OrderRow> {
  bool _busy = false;
  String? _error;

  Future<void> _act(String action, {String? title, String? body, String? yes, required String done}) async {
    if (title != null) {
      final ok = await confirm(context, title: title, body: body ?? '', yes: yes ?? 'Ya');
      if (!ok || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.of(context).api.post('/orders/${widget.order.id}/$action');
      if (!mounted) return;
      toast(context, done);
      await widget.onChanged();
    } catch (e) {
      if (mounted) setState(() => _error = errorMessage(e));
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final tone = switch (o.status) {
      'COMPLETED' => Tone.good,
      'CANCELLED' => Tone.bad,
      'PENDING' => Tone.attention,
      _ => Tone.neutral,
    };
    Widget? action;
    if (_busy) {
      action = const Padding(padding: EdgeInsets.all(12), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5)));
    } else if (widget.seller && o.status == 'PENDING') {
      action = OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => _act('confirm', done: 'Pesanan diterima. Siapkan barangnya.'),
          child: const Text('Terima pesanan'));
    } else if (widget.seller && o.status == 'CONFIRMED') {
      action = OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => _act('ship', done: 'Ditandai sudah dikirim.'),
          child: const Text('Tandai sudah dikirim'));
    } else if (!widget.seller && o.status == 'SHIPPED') {
      action = OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(64, 48)),
          onPressed: () => _act('complete',
              title: 'Barang sudah diterima?',
              body: 'Setelah ini pesanan selesai dan hasil penjualan dibagikan ke Cultivator Online dan penanam. Tidak bisa dibatalkan.',
              yes: 'Ya, sudah diterima',
              done: 'Pesanan selesai. Terima kasih.'),
          child: const Text('Barang sudah diterima'));
    } else if (!widget.seller && (o.status == 'PENDING' || o.status == 'CONFIRMED')) {
      action = TextButton(
          onPressed: () => _act('cancel',
              title: 'Batalkan pesanan?',
              body: 'Pesanan ${o.listing.title} akan dibatalkan dan barang kembali dijual.',
              yes: 'Ya, batalkan',
              done: 'Pesanan dibatalkan.'),
          child: const Text('Batalkan pesanan'));
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: C.garis))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(o.listing.title.isEmpty ? 'Pesanan' : o.listing.title, style: T.title),
        Text('${num1(o.quantity)} ${o.listing.unit}, ${rupiah(o.total)}${widget.seller && o.buyerName.isNotEmpty ? ', pembeli ${o.buyerName}' : ''}',
            style: T.muted.copyWith(fontFeatures: tabular)),
        if (widget.seller && o.shippingAddress.isNotEmpty) Text('Kirim ke: ${o.shippingAddress}', style: T.muted),
        const SizedBox(height: 6),
        StatusBadge(orderStatusLabel(o.status), tone: tone),
        if (action != null) Padding(padding: const EdgeInsets.only(top: 8), child: action),
        ErrorText(_error),
      ]),
    );
  }
}

/// Tab Pesanan (pembeli).
class OrdersTab extends StatefulWidget {
  const OrdersTab({super.key});
  @override
  State<OrdersTab> createState() => _OrdersTabState();
}

class _OrdersTabState extends State<OrdersTab> {
  final _loader = GlobalKey<LoaderState<List<Order>>>();

  @override
  Widget build(BuildContext context) {
    final api = AppScope.of(context).api;
    return AppPage(
      onRefresh: () async => _loader.currentState?.reload(),
      wide: true,
      padBottom: false,
      children: [
        Semantics(header: true, child: const Text('Pesanan', style: T.h1)),
        const SizedBox(height: 8),
        ListRow(
            icon: Icons.campaign_outlined,
            title: 'Permintaan saya',
            subtitle: 'Tidak menemukan yang dicari? Pasang permintaan.',
            trailing: const Icon(Icons.chevron_right, color: C.lumut),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DemandsScreen()))),
        const SizedBox(height: 8),
        Loader<List<Order>>(
          key: _loader,
          load: () async => (await api.list('/orders')).items.map(Order.new).toList(),
          builder: (context, list, reload) {
            if (list.isEmpty) {
              return const EmptyState('Belum ada pesanan. Pilih hasil panen di Pasar untuk mulai membeli.', art: ArtKind.produce);
            }
            return AdaptiveGrid.rows(children: [for (final o in list) OrderRow(order: o, seller: false, onChanged: reload)]);
          },
        ),
      ],
    );
  }
}
