import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nandur/app.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/core/report_queue.dart';
import 'package:nandur/ui/brand.dart';
import 'package:nandur/screens/market.dart';
import 'package:nandur/core/models.dart';

import 'support/fake_server.dart';

/// Kode dari server yang tidak boleh tampil mentah.
final rawEnum = RegExp(
    r'PENANAMAN|PEMUPUKAN|PERAWATAN|PENGENDALIAN_HAMA|PENGUKURAN|\bPANEN\b|\bBAIK\b|\bCUKUP\b|\bBURUK\b|SUBMITTED|APPROVED|NEEDS_REVISION|'
    r'INVESTOR|FARMER|BUYER|GROWING|PLANTING|FUNDED|PENDING|TODO|\bALIVE\b|[A-Z]{3,}_[A-Z]{3,}|\bnull\b|Exception');

void main() {
  late FakeServer server;
  late MemoryTokenStore tokenStore;
  late MemoryLocalStore store;
  late FakeDevice device;
  var taps = 0;

  setUp(() {
    server = FakeServer();
    tokenStore = MemoryTokenStore();
    store = MemoryLocalStore();
    device = FakeDevice();
    taps = 0;
  });

  Future<void> start(WidgetTester tester,
      {Map<String, Object>? as, Size size = const Size(390, 844), double textScale = 1, bool reducedMotion = false, bool serverSetting = false}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    if (reducedMotion) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    }
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    if (as != null && tokenStore.value == null) tokenStore.value = server.issue(as);
    await tester.pumpWidget(NandurApp(
      key: UniqueKey(),
      api: ApiClient(baseUri: FakeServer.base, store: tokenStore, client: server.httpClient),
      openStore: () async => store,
      device: device,
      demoLogin: true,
      serverSetting: serverSetting,
      autoSchedule: false,
    ));
    if (!reducedMotion) await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
  }

  /// Mematikan aplikasi: pohon widget dibuang, hanya penyimpanan yang tersisa.
  Future<void> kill(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    taps++;
    if (f.evaluate().isEmpty) {
      // Daftar dibangun seperlunya: gulir sampai barisnya ada.
      await tester.scrollUntilVisible(f, 150, scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first, maxScrolls: 60);
    }
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  ReportQueue queueOf(WidgetTester tester) =>
      (tester.widget(find.byWidgetPredicate((w) => w.runtimeType.toString() == 'AppScope')) as dynamic).queue as ReportQueue;

  void expectNoRawText(WidgetTester tester) {
    for (final t in tester.widgetList<Text>(find.byType(Text))) {
      final s = t.data ?? t.textSpan?.toPlainText() ?? '';
      expect(rawEnum.hasMatch(s), isFalse, reason: 'Teks mentah tampil: "$s"');
    }
  }

  // Kontras dihitung dari warna teks dan latarnya, bukan dari piksel. textContrastGuideline
  // menghitung piksel tepi huruf, sehingga teks kecil memberi hasil berbeda di macOS dan Linux.
  void expectTextContrast(WidgetTester tester) {
    var checked = 0;
    for (final e in find.byType(RichText).evaluate()) {
      final span = (e.widget as RichText).text;
      final style = span.style;
      if (style?.color == null || span.toPlainText().trim().isEmpty) continue;
      if ((style!.fontFamily ?? '').contains('Icons')) continue;
      Color? background;
      var disabled = false;
      e.visitAncestorElements((a) {
        final w = a.widget;
        if (w is ButtonStyleButton && !w.enabled) disabled = true;
        final Color? c = switch (w) {
          Material(type: != MaterialType.transparency, :final color) => color,
          ColoredBox(:final color) => color,
          DecoratedBox(decoration: BoxDecoration(:final color)) => color,
          _ => null,
        };
        if (background == null && c != null && c.a == 1) background = c;
        return true;
      });
      if (disabled) continue;
      expect(background, isNotNull, reason: 'Latar "${span.toPlainText()}" tidak ditemukan');
      final fg = Color.alphaBlend(style.color!, background!).computeLuminance(), bg = background!.computeLuminance();
      final ratio = (fg > bg ? fg + 0.05 : bg + 0.05) / (fg > bg ? bg + 0.05 : fg + 0.05);
      final size = style.fontSize ?? 14;
      final large = size >= 24 || (size >= 18.66 && (style.fontWeight?.value ?? 400) >= 700);
      expect(ratio, greaterThanOrEqualTo(large ? 3.0 : 4.5), reason: 'Kontras "${span.toPlainText()}" hanya ${ratio.toStringAsFixed(2)}');
      checked++;
    }
    expect(checked, greaterThan(0));
  }

  Future<void> expectAccessible(WidgetTester tester) async {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expectTextContrast(tester);
  }

  group('layar pembuka', () {
    testWidgets('tanpa sinyal: tetap masuk ke aplikasi, tidak menunggu jaringan', (tester) async {
      server.offline = true;
      tokenStore.value = server.issue(FakeServer.farmer);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(NandurApp(
          api: ApiClient(baseUri: FakeServer.base, store: tokenStore, client: server.httpClient),
          openStore: () async => store,
          device: device,
          autoSchedule: false));
      await tester.pump();
      expect(find.byType(OpeningScreen), findsOneWidget);
      expect(find.byType(NandurMark), findsOneWidget);
      expect(find.text('Tanam pohon bersama petani'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 950)); // paling lama sekitar 1 detik
      await tester.pumpAndSettle();
      expect(find.byType(OpeningScreen), findsNothing);
      expect(find.text('Tugas'), findsOneWidget);
      expect(find.text('Buat laporan'), findsOneWidget);
      expect(find.textContaining('Tidak ada sambungan'), findsOneWidget, reason: 'sebab + langkah berikutnya');
      expect(find.text('Coba lagi'), findsOneWidget);
    });

    testWidgets('gerak dikurangi: logo jadi langsung tampil, tanpa menunggu animasi', (tester) async {
      await start(tester, as: FakeServer.farmer, reducedMotion: true);
      expect(find.byType(OpeningScreen), findsNothing);
      expect(find.text('1 tugas menunggu'), findsOneWidget);
    });

    testWidgets('belum masuk: layar masuk dengan satu tombol akun demo', (tester) async {
      await start(tester);
      expect(find.text('Masuk ke NANDUR'), findsOneWidget);
      await tap(tester, find.text('Masuk dengan akun demo'));
      expect(find.text('Durian di Kebun Lereng Timur'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('Kemajuan, Dana selesai, Tanam selesai, Tumbuh sedang berjalan')), findsOneWidget);
      expect(find.text('Sedang tumbuh'), findsOneWidget);
      expect(find.textContaining('Pemupukan 8 pohon selesai'), findsOneWidget);
      expectNoRawText(tester);
      await expectAccessible(tester);
    });
  });

  group('laporan petani', () {
    testWidgets('dari tugas sampai terkirim paling banyak 6 ketukan', (tester) async {
      await start(tester, as: FakeServer.farmer);
      expect(find.text('1 tugas menunggu'), findsOneWidget);
      expect(find.text('Durian, 8 pohon'), findsOneWidget);
      expectNoRawText(tester);
      taps = 0;
      await tap(tester, find.text('Beri pupuk'));
      expect(find.text('Langkah 3 dari 5'), findsOneWidget, reason: 'langkah 1 dan 2 sudah terisi dari tugas');
      await tap(tester, find.text('Ambil foto'));
      await tap(tester, find.text('Pakai foto ini'));
      expect(find.text('Langkah 4 dari 5'), findsOneWidget);
      await tap(tester, find.text('Baik'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Sudah benar?'), findsOneWidget);
      expect(find.text('Memupuk'), findsOneWidget);
      expectNoRawText(tester);
      await tap(tester, find.text('Kirim laporan'));
      expect(taps, lessThanOrEqualTo(6));
      expect(find.textContaining('Laporan tersimpan'), findsOneWidget, reason: 'umpan balik langsung');
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      final r = server.reports.single;
      expect(r['activity'], 'PEMUPUKAN');
      expect(r['condition'], 'BAIK');
      expect(r['photoIds'], hasLength(1));
      expect(r['lat'], isNotNull);
      expect(server.doneTasks, ['task-1']);
      expect(find.text('Tidak ada tugas'), findsOneWidget);
    });

    testWidgets('satu pertanyaan per langkah, dan draf selamat setelah aplikasi dimatikan', (tester) async {
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Buat laporan'));
      expect(find.text('Langkah 1 dari 5'), findsOneWidget);
      expect(find.text('Pohon mana?'), findsOneWidget);
      expect(find.text('Semua pohon'), findsOneWidget);
      expect(find.text('Durian nomor 1'), findsOneWidget, reason: 'nama, bukan kode pohon');
      expect(find.text('Pohon lain'), findsOneWidget, reason: 'paling banyak 6 pilihan sekaligus');
      await tap(tester, find.text('Durian nomor 2'));
      expect(find.text('Apa yang Anda kerjakan?'), findsOneWidget);
      expect(find.byIcon(Icons.straighten), findsOneWidget);
      await expectAccessible(tester);
      await tap(tester, find.text('Mengukur'));
      expect(find.text('Foto pohonnya'), findsOneWidget);
      await tap(tester, find.text('Ambil foto'));
      await tap(tester, find.text('Pakai foto ini'));
      expect(find.text('Ukuran dan kondisi'), findsOneWidget);
      expect(find.text('Ukuran lalu: 310 cm'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '325');
      await tester.pumpAndSettle();
      await kill(tester); // aplikasi dimatikan di tengah laporan

      await start(tester, as: FakeServer.farmer);
      expect(find.text('1 draf laporan belum selesai'), findsOneWidget);
      await tap(tester, find.text('1 draf laporan belum selesai'));
      expect(find.text('Draf, belum dikirim'), findsOneWidget);
      await tap(tester, find.text('Lanjutkan'));
      expect(find.text('Langkah 4 dari 5'), findsOneWidget);
      expect(find.text('325'), findsOneWidget, reason: 'isian masih ada');
      // Tombol kembali tidak menghapus isian.
      await tap(tester, find.byTooltip('Kembali'));
      expect(find.text('1 foto tersimpan di HP.'), findsOneWidget);
      await tap(tester, find.text('Pakai foto ini'));
      expect(find.text('325'), findsOneWidget);
      // Kondisi belum dipilih: pesan di dekat isian menyebut langkah berikutnya.
      await tap(tester, find.text('Lanjut'));
      expect(find.textContaining('Pilih kondisi pohon'), findsOneWidget);
      await tap(tester, find.text('Cukup'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('325 cm'), findsOneWidget);
      await tap(tester, find.text('Kirim laporan'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(server.reports.single['heightCm'], 325);
      expect(server.reports.single['treeId'], 't-2');
    });

    testWidgets('nilai janggal ditanyakan ulang', (tester) async {
      server.taskActivity = 'PENGUKURAN';
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Ukur pohon'));
      await tap(tester, find.text('Ambil foto'));
      await tap(tester, find.text('Pakai foto ini'));
      await tap(tester, find.text('Lanjut'));
      expect(find.textContaining('Tinggi pohon belum diisi'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '-5');
      expect(find.text('-5'), findsNothing, reason: 'tanda minus tidak bisa diketik');
      await tester.enterText(find.byType(TextField).first, '99999');
      await tap(tester, find.text('Baik'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Angkanya sudah benar?'), findsOneWidget);
      await tap(tester, find.text('Ubah angka'));
      expect(find.text('Langkah 4 dari 5'), findsOneWidget);
    });

    testWidgets('tanpa sinyal: tersimpan di HP dengan kata yang jelas, terkirim saat sinyal kembali', (tester) async {
      await start(tester, as: FakeServer.farmer);
      server.offline = true;
      await tap(tester, find.text('Beri pupuk'));
      await tap(tester, find.text('Ambil foto'));
      await tap(tester, find.text('Pakai foto ini'));
      await tap(tester, find.text('Baik'));
      await tap(tester, find.text('Lanjut'));
      expect(find.textContaining('Tidak ada sinyal? Laporan tetap aman di HP'), findsOneWidget);
      await tap(tester, find.text('Kirim laporan'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(find.text('1 laporan tersimpan di HP, menunggu sinyal'), findsOneWidget);
      expect(server.reports, isEmpty);
      await kill(tester);

      server.offline = false;
      await start(tester, as: FakeServer.farmer); // dibuka lagi saat ada sinyal: terkirim sendiri
      await tester.pumpAndSettle();
      expect(server.reports, hasLength(1));
      expect(find.text('1 laporan tersimpan di HP, menunggu sinyal'), findsNothing);
    });

    testWidgets('lokasi ditolak: laporan tetap bisa dikirim', (tester) async {
      device.locationDenied = true;
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Beri pupuk'));
      await tap(tester, find.text('Ambil foto'));
      expect(find.textContaining('Lokasi belum diizinkan'), findsOneWidget);
      await tap(tester, find.text('Pakai foto ini'));
      await tap(tester, find.text('Baik'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Tidak dicatat'), findsOneWidget);
      await tap(tester, find.text('Kirim laporan'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(server.reports.single.containsKey('lat'), isFalse);
    });
  });

  testWidgets('akun demo: ganti peran memberi tahu laporan yang menunggu, antrean tetap terpisah', (tester) async {
    await start(tester, as: FakeServer.farmer);
    server.offline = true;
    await tap(tester, find.text('Beri pupuk'));
    await tap(tester, find.text('Ambil foto'));
    await tap(tester, find.text('Pakai foto ini'));
    await tap(tester, find.text('Baik'));
    await tap(tester, find.text('Lanjut'));
    await tap(tester, find.text('Kirim laporan'));
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    server.offline = false;

    await tap(tester, find.text('Akun'));
    expect(find.text('Ganti peran'), findsOneWidget);
    expectNoRawText(tester);
    await tap(tester, find.text('Jadi Pembeli'));
    expect(find.text('1 laporan belum terkirim'), findsOneWidget);
    await tap(tester, find.widgetWithText(FilledButton, 'Ganti peran'));
    await tester.pumpAndSettle();
    expect(find.text('Pasar'), findsWidgets);
    final q = queueOf(tester);
    expect(q.account, 'u-pembeli');
    expect(q.items, isEmpty);
    await q.syncNow(force: true);
    expect(server.reports, isEmpty, reason: 'laporan petani tidak dikirim oleh akun pembeli');

    await tap(tester, find.text('Akun'));
    await tap(tester, find.text('Jadi Petani'));
    await tester.pumpAndSettle();
    await queueOf(tester).syncNow(force: true);
    await tester.pumpAndSettle();
    expect(server.reports.single['ownerId'], 'u-petani');
  });

  group('huruf 200% di layar 360 px', () {
    testWidgets('petani: tugas dan lima langkah laporan tidak terpotong', (tester) async {
      await start(tester, as: FakeServer.farmer, size: const Size(360, 740), textScale: 2);
      expect(tester.takeException(), isNull);
      await expectAccessible(tester);
      await tap(tester, find.text('Buat laporan'));
      await tap(tester, find.text('Semua pohon'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Mengukur'));
      await tap(tester, find.text('Ambil foto'));
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Pakai foto ini'));
      await tester.enterText(find.byType(TextField).first, '325');
      await tap(tester, find.text('Baik'));
      expect(tester.takeException(), isNull);
      await expectAccessible(tester);
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Sudah benar?'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Kirim laporan'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Akun'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('penanam dan layar masuk tidak terpotong', (tester) async {
      await start(tester, size: const Size(360, 740), textScale: 2);
      expect(tester.takeException(), isNull);
      await expectAccessible(tester);
      await tap(tester, find.text('Masuk dengan akun demo'));
      // Dengan huruf 200% statusnya ada di bawah lipatan: cukup digulir, tidak terpotong.
      await tester.scrollUntilVisible(find.text('Sedang tumbuh'), 150,
          scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
      expect(find.text('Sedang tumbuh'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('Peta pohon'));
      expect(find.bySemanticsLabel(RegExp('Peta letak 8 pohon')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('build demo: alamat server bisa diatur, dicoba, dan disimpan di perangkat', (tester) async {
    await start(tester, serverSetting: true);
    await tap(tester, find.text('Alamat server'));
    await tester.enterText(find.byType(TextField), 'http://8.8.8.8:4000/v1');
    await tap(tester, find.text('Coba sambungan'));
    expect(find.textContaining('Server di internet harus https'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '192.168.1.10:4000');
    await tap(tester, find.text('Coba sambungan'));
    expect(find.text('Tersambung ke server NANDUR.'), findsOneWidget);
    await expectAccessible(tester);
    await tap(tester, find.text('Simpan'));
    expect(store.texts['alamat_server.txt'], 'http://192.168.1.10:4000/v1');
    expect(find.text('Masuk ke NANDUR'), findsOneWidget);
    await kill(tester);
    await start(tester, serverSetting: true);
    await tap(tester, find.text('Alamat server'));
    expect(find.text('http://192.168.1.10:4000/v1'), findsOneWidget, reason: 'alamat tersimpan dipakai lagi');
  });

  testWidgets('rilis biasa: tidak ada pengaturan alamat server', (tester) async {
    await start(tester);
    expect(find.text('Alamat server'), findsNothing);
  });

  testWidgets('layar lebar memakai navigasi samping dan isi paling lebar 720', (tester) async {
    await start(tester, as: FakeServer.farmer, size: const Size(1100, 800));
    expect(tester.takeException(), isNull);
    final nav = tester.getRect(find.text('Kebun'));
    expect(nav.left, lessThan(220), reason: 'menu di samping kiri');
    expect(tester.getSize(find.widgetWithText(FilledButton, 'Buat laporan')).width, lessThanOrEqualTo(720));
    await expectAccessible(tester);
  });

  testWidgets('logo dan cincin punya label untuk pembaca layar', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(const MaterialApp(
        home: Column(children: [
      NandurMark(),
      GrowthRings(filled: 2, partial: 0.4),
      SizedBox(width: 80, height: 80, child: PlaceholderArt(kind: ArtKind.tree, label: 'Foto pohon (belum ada foto)')),
    ])));
    expect(find.bySemanticsLabel('Logo NANDUR'), findsOneWidget);
    expect(find.bySemanticsLabel('Kemajuan, Dana selesai, Tanam selesai, Tumbuh sedang berjalan, Panen belum, Hasil belum'),
        findsOneWidget);
    expect(find.bySemanticsLabel('Foto pohon (belum ada foto)'), findsOneWidget);
    expect(tester.getSemantics(find.byType(GrowthRings)).flagsCollection.isImage, isTrue);
    handle.dispose();
  });

  testWidgets('daftar pesanan rata kiri walau panjang teksnya berbeda', (tester) async {
    Order order(String id, String title, String status) => Order({
          'id': id, 'quantity': 5, 'total': 50000, 'status': status,
          'listing': {'id': 'l$id', 'title': title, 'unit': 'kg'},
        });
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      OrderRow(order: order('1', 'Jati', 'PENDING'), seller: false, onChanged: () async {}),
      OrderRow(order: order('2', 'Kelengkeng segar pilihan dari kebun', 'COMPLETED'), seller: false, onChanged: () async {}),
    ]))));
    expect(tester.getTopLeft(find.text('Jati')).dx, 0);
    expect(tester.getTopLeft(find.text('Kelengkeng segar pilihan dari kebun')).dx, 0);
  });
}
