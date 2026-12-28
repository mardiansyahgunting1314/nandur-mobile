// Tahap 2: desain kaca, masuk/daftar/lupa kata sandi, fitur lanjutan, dan menu Debug.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nandur/app.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/config.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/ui/glass.dart';

import 'support/contrast.dart';
import 'support/fake_server.dart';

void main() {
  late FakeServer server;
  late MemoryTokenStore tokens;
  late MemoryLocalStore store;

  setUp(() {
    server = FakeServer();
    tokens = MemoryTokenStore();
    store = MemoryLocalStore();
  });

  Future<void> start(WidgetTester tester,
      {Map<String, Object>? as, Size size = const Size(390, 844), double scale = 1, bool demo = false, FakeAccessibilityFeatures? features}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    if (features != null) tester.platformDispatcher.accessibilityFeaturesTestValue = features;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    if (as != null) tokens.value = server.issue(as);
    await tester.pumpWidget(NandurApp(
      key: UniqueKey(),
      api: ApiClient(baseUri: FakeServer.base, store: tokens, client: server.httpClient),
      openStore: () async => store,
      device: FakeDevice(),
      demoLogin: true,
      serverSetting: demo,
      autoSchedule: false,
    ));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(f, 150,
          scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first, maxScrolls: 60);
    }
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String label, String text) async {
    final f = find.descendant(of: find.bySemanticsLabel(label), matching: find.byType(TextField));
    await tester.ensureVisible(f.first);
    await tester.enterText(f.first, text);
    await tester.pumpAndSettle();
  }

  Future<void> accessible(WidgetTester tester) async {
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    expectTextContrast(tester);
  }

  group('kaca', () {
    test('kontras terburuk: teks redup di kaca tipis dan teks putih di kaca gelap tetap 4,5:1', () {
      const lumut = Color(0xFF55655C), small = Color(0xFF46544C), bahaya = Color(0xFFB3372B), daun700 = Color(0xFF1D5B43);
      for (final base in KebunPagi.palette(Garden.calm)) {
        final thin = Color.alphaBlend(const Color(0xB8FFFFFF), base);
        for (final fg in [lumut, small, bahaya, daun700]) {
          expect(contrastRatio(fg, thin), greaterThanOrEqualTo(4.5), reason: '$fg di kaca tipis di atas $base');
        }
        final dark = Color.alphaBlend(const Color(0xC712372A), base);
        expect(contrastRatio(const Color(0xFFFFFFFF), dark), greaterThanOrEqualTo(4.5), reason: 'putih di kaca gelap di atas $base');
        // Judul gelap boleh langsung di atas latar tenang.
        expect(contrastRatio(const Color(0xFF12372A), base), greaterThanOrEqualTo(4.5), reason: 'judul di atas $base');
      }
      for (final base in KebunPagi.palette(Garden.full)) {
        final thick = Color.alphaBlend(const Color(0xE6FFFFFF), base);
        for (final fg in [lumut, small, bahaya, daun700]) {
          expect(contrastRatio(fg, thick), greaterThanOrEqualTo(4.5), reason: '$fg di kaca tebal di atas $base');
        }
      }
    });

    testWidgets('buram hanya di panel masuk, navigasi, dan dialog; latar digambar di RepaintBoundary', (tester) async {
      await start(tester);
      expect(find.byType(BackdropFilter), findsOneWidget, reason: 'panel masuk');
      expect(find.descendant(of: find.byType(KebunPagi), matching: find.byType(RepaintBoundary)), findsWidgets);
      await tap(tester, find.text('Coba tanpa mendaftar'));
      expect(find.byType(BackdropFilter), findsOneWidget, reason: 'hanya bilah navigasi; kartu tanpa buram');
      await tap(tester, find.text('Akun'));
      await tap(tester, find.text('Keluar'));
      expect(find.text('Tanam pohon, pantau dari mana saja.'), findsOneWidget);
    });

    testWidgets('kontras tinggi: kaca menjadi padat dan tanpa buram', (tester) async {
      await start(tester, as: FakeServer.investor, features: const FakeAccessibilityFeatures(highContrast: true));
      expect(find.byType(BackdropFilter), findsNothing);
      final fills = tester
          .widgetList<DecoratedBox>(find.descendant(of: find.byType(Glass), matching: find.byType(DecoratedBox)))
          .map((d) => (d.decoration as BoxDecoration).color)
          .whereType<Color>();
      expect(fills, isNotEmpty);
      expect(fills.every((c) => c.a == 1), isTrue, reason: 'semua kaca padat');
      await accessible(tester);
    });

    testWidgets('kurangi gerak: layar masuk langsung jadi, tanpa animasi', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(NandurApp(
        api: ApiClient(baseUri: FakeServer.base, store: tokens, client: server.httpClient),
        openStore: () async => store,
        device: FakeDevice(),
        demoLogin: true,
        autoSchedule: false,
      ));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(find.text('Masuk'), findsOneWidget);
      expect(tester.binding.hasScheduledFrame, isFalse, reason: 'tidak ada animasi yang berjalan');
    });
  });

  group('masuk, daftar, lupa kata sandi', () {
    testWidgets('build demo: "Alamat server" terlihat tanpa menggulir di 390 x 844', (tester) async {
      await start(tester, demo: true);
      final r = tester.getRect(find.text('Alamat server'));
      expect(r.bottom, lessThanOrEqualTo(844));
      expect(r.top, greaterThan(0));
      await accessible(tester);
    });

    testWidgets('tombol Kembali Android mundur satu langkah, tidak menutup aplikasi', (tester) async {
      await start(tester, demo: true);
      await tap(tester, find.text('Belum punya akun? Daftar'));
      await tap(tester, find.text('Mengelola kebun'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Langkah 2 dari 2'), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Langkah 1 dari 2'), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await tester.pumpAndSettle();
      expect(find.text('Lupa kata sandi?'), findsOneWidget);
    });

    testWidgets('daftar dua langkah: pilih tujuan, lalu data diri dengan syarat kata sandi tercentang', (tester) async {
      await start(tester);
      await tap(tester, find.text('Belum punya akun? Daftar'));
      expect(find.text('Langkah 1 dari 2'), findsOneWidget);
      expect(find.text('Anda ingin apa?'), findsOneWidget);
      await accessible(tester);
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Pilih dulu salah satu.'), findsOneWidget);
      await tap(tester, find.text('Mengelola kebun'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Langkah 2 dari 2'), findsOneWidget);
      await type(tester, 'Nama lengkap', 'Tani Baru');
      await type(tester, 'Email', 'baru@contoh.test');
      await type(tester, 'Nomor HP', '081200000000');
      await type(tester, 'Kata sandi', 'pendek');
      expect(find.bySemanticsLabel('Paling sedikit 8 karakter: belum terpenuhi'), findsOneWidget);
      await tap(tester, find.text('Daftar'));
      expect(server.registered, isEmpty, reason: 'kata sandi lemah tidak dikirim');
      await type(tester, 'Kata sandi', 'rahasia123');
      expect(find.bySemanticsLabel('Paling sedikit 8 karakter: terpenuhi'), findsOneWidget);
      expect(find.bySemanticsLabel('Ada huruf dan angka: terpenuhi'), findsOneWidget);
      await accessible(tester);
      await tap(tester, find.text('Daftar'));
      expect(server.registered.single['role'], 'FARMER');
      expect(find.text('Tugas'), findsWidgets, reason: 'langsung masuk sebagai petani');
    });

    testWidgets('lupa kata sandi tiga langkah, kode demo tampil, kembali ke masuk dengan email terisi', (tester) async {
      await start(tester);
      await tap(tester, find.text('Lupa kata sandi?'));
      expect(find.text('Langkah 1 dari 3'), findsOneWidget);
      await type(tester, 'Email', 'tani@contoh.test');
      await tap(tester, find.text('Kirim kode'));
      expect(find.text('Langkah 2 dari 3'), findsOneWidget);
      expect(find.textContaining('Versi pratinjau: email belum dikirim'), findsOneWidget);
      expect(find.textContaining('Kirim ulang dalam'), findsOneWidget);
      await accessible(tester);
      // Menempel kode dengan spasi tetap menjadi 6 angka.
      await tester.enterText(find.descendant(of: find.bySemanticsLabel('Kode 6 angka'), matching: find.byType(TextField)), '000 000');
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Langkah 3 dari 3'), findsOneWidget);
      await type(tester, 'Kata sandi baru', 'baru12345');
      await tap(tester, find.text('Simpan kata sandi'));
      expect(find.text('Langkah 2 dari 3'), findsOneWidget, reason: 'kode salah: kembali ke langkah kode');
      expect(find.textContaining('Kode salah'), findsOneWidget);
      // Kirim ulang baru bisa setelah 60 detik.
      expect(find.text('Kirim ulang kode'), findsNothing);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Kirim ulang kode'));
      expect(server.forgotCalls, 2);
      await tester.enterText(find.descendant(of: find.bySemanticsLabel('Kode 6 angka'), matching: find.byType(TextField)), '482913');
      await tap(tester, find.text('Lanjut'));
      await tap(tester, find.text('Simpan kata sandi'));
      expect(server.passwords['tani@contoh.test'], 'baru12345');
      expect(find.text('Tanam pohon, pantau dari mana saja.'), findsOneWidget);
      expect(find.text('tani@contoh.test'), findsOneWidget, reason: 'email sudah terisi');
      expect(find.textContaining('Kata sandi sudah diganti'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
    });

    testWidgets('email tidak terdaftar mendapat jawaban yang sama; akun demo dan batas percobaan dijelaskan', (tester) async {
      await start(tester);
      await tap(tester, find.text('Lupa kata sandi?'));
      await type(tester, 'Email', 'tidakada@contoh.test');
      await tap(tester, find.text('Kirim kode'));
      expect(find.text('Langkah 2 dari 3'), findsOneWidget);
      expect(find.textContaining('Kode Anda'), findsNothing, reason: 'tidak membocorkan terdaftar atau tidak');
      await tap(tester, find.byTooltip('Kembali'));
      await type(tester, 'Email', 'demo@nandur.com');
      await tap(tester, find.text('Kirim kode'));
      expect(find.textContaining('Akun demo'), findsOneWidget);
      server.forgotLimitAfter = 0;
      await type(tester, 'Email', 'tani@contoh.test');
      await tap(tester, find.text('Kirim kode'));
      expect(find.text('Terlalu sering mencoba. Tunggu 15 menit, lalu coba lagi.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 61));
    });

    testWidgets('ganti kata sandi di Akun mengirim refreshToken supaya tetap masuk', (tester) async {
      await start(tester, as: FakeServer.plainFarmer);
      await tap(tester, find.text('Akun'));
      await tap(tester, find.text('Ganti kata sandi'));
      await type(tester, 'Kata sandi sekarang', 'salah12345');
      await type(tester, 'Kata sandi baru', 'baru12345');
      await accessible(tester);
      await tap(tester, find.text('Simpan kata sandi'));
      expect(find.text('Kata sandi sekarang salah.'), findsOneWidget);
      await type(tester, 'Kata sandi sekarang', 'lama12345');
      await tap(tester, find.text('Simpan kata sandi'));
      expect(server.lastChangePassword!['refreshToken'], tokens.value!.refresh);
      expect(find.text('Verifikasi Cultivator Online'), findsOneWidget, reason: 'kembali ke Akun, tetap masuk');
    });
  });

  group('fitur lanjutan', () {
    testWidgets('petani mengajukan lahan dalam tiga langkah; kirim ulang tidak membuat lahan kedua', (tester) async {
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Kebun'));
      await tap(tester, find.text('Lahan saya'));
      expect(find.textContaining('Belum ada lahan'), findsOneWidget);
      await tap(tester, find.text('Ajukan lahan'));
      expect(find.text('Langkah 1 dari 3'), findsOneWidget);
      await tap(tester, find.text('Lanjut'));
      expect(find.textContaining('Isi nama lahan'), findsOneWidget);
      await type(tester, 'Nama lahan', 'Kebun Uji');
      await type(tester, 'Provinsi', 'Jawa Tengah');
      await type(tester, 'Kabupaten atau kota', 'Wonosobo');
      await type(tester, 'Kecamatan', 'Kejajar');
      await type(tester, 'Alamat atau patokan', 'Dekat balai desa');
      await tap(tester, find.text('Pakai lokasi saya'));
      expect(find.text('Lokasi lahan sudah dicatat.'), findsOneWidget);
      await accessible(tester);
      await tap(tester, find.text('Lanjut'));
      await type(tester, 'Luas lahan', '0,5');
      await type(tester, 'Ketinggian', '700');
      await tap(tester, find.text('Vulkanik'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Langkah 3 dari 3'), findsOneWidget);
      await tap(tester, find.widgetWithText(FilledButton, 'Ajukan lahan'));
      expect(find.textContaining('Foto dulu sertifikat'), findsOneWidget);
      await tap(tester, find.text('Sertifikat atau surat bukti lahan'));
      expect(find.text('Sudah diunggah. Ketuk untuk mengganti.'), findsOneWidget);
      await accessible(tester);
      await tap(tester, find.widgetWithText(FilledButton, 'Ajukan lahan'));
      expect(server.lands.single['status'], 'SUBMITTED');
      expect(server.lands.single['areaHa'], 0.5);
      expect((server.lands.single['documents'] as List).single['type'], 'SERTIFIKAT');
      expect(find.text('Kebun Uji'), findsOneWidget);
      expect(find.text('Sedang diperiksa'), findsOneWidget);
    });

    testWidgets('lahan ditolak: alasan tampil, "Perbaiki" membuka isian lama, lalu diubah dan diajukan ulang', (tester) async {
      server.lands.add({
        'id': 'land-9', 'ownerId': 'u-petani', 'status': 'REJECTED', 'rejectionReason': 'Luas tidak sesuai sertifikat',
        'name': 'Kebun Lama', 'province': 'Jawa Tengah', 'regency': 'Wonosobo', 'district': 'Kejajar', 'address': 'Dekat balai desa',
        'areaHa': 2, 'elevationM': 700, 'soilType': 'Vulkanik', 'lat': -7.36, 'lng': 109.9,
        'documents': [{'type': 'SERTIFIKAT', 'uploadId': 'up-lama'}],
      });
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Kebun'));
      await tap(tester, find.text('Lahan saya'));
      expect(find.textContaining('Alasan: Luas tidak sesuai sertifikat'), findsOneWidget);
      await accessible(tester);
      await tap(tester, find.text('Perbaiki'));
      expect(find.text('Kebun Lama'), findsOneWidget, reason: 'isian lama sudah terisi');
      expect(find.textContaining('Alasan ditolak: Luas tidak sesuai sertifikat'), findsOneWidget);
      await tap(tester, find.text('Lanjut'));
      await type(tester, 'Luas lahan', '1,5');
      await tap(tester, find.text('Lanjut'));
      await accessible(tester);
      await tap(tester, find.text('Ajukan ulang'));
      expect(server.lands, hasLength(1), reason: 'tidak membuat lahan kedua');
      expect(server.lands.single['areaHa'], 1.5);
      expect(server.lands.single['status'], 'SUBMITTED');
      expect((server.lands.single['documents'] as List).single['uploadId'], 'up-lama', reason: 'dokumen lama tidak terhapus');
      expect(find.text('Perbaiki'), findsNothing);
      expect(find.text('Sedang diperiksa'), findsOneWidget);
    });

    testWidgets('penanam membuka Lahan saya dari Akun', (tester) async {
      await start(tester, as: FakeServer.investor);
      await tap(tester, find.text('Akun'));
      await tap(tester, find.text('Lahan saya'));
      expect(find.widgetWithText(FilledButton, 'Ajukan lahan'), findsOneWidget);
    });

    testWidgets('verifikasi petani: foto KTP dan rekening, lalu status menjadi sedang diperiksa', (tester) async {
      await start(tester, as: FakeServer.plainFarmer);
      await tap(tester, find.text('Akun'));
      expect(find.text('Belum diajukan'), findsOneWidget);
      await tap(tester, find.text('Verifikasi Cultivator Online'));
      await type(tester, 'Nomor KTP (NIK)', '3300000000000001');
      await tap(tester, find.text('Kirim untuk diperiksa'));
      expect(find.text('Foto dulu KTP Anda.'), findsOneWidget);
      await tap(tester, find.text('Foto KTP'));
      await type(tester, 'Nama bank', 'BRI');
      await type(tester, 'Nomor rekening', '1234567890');
      await type(tester, 'Nama pemilik rekening', 'Tani Contoh');
      await accessible(tester);
      await tap(tester, find.text('Kirim untuk diperiksa'));
      expect(server.lastVerification!['ktpUploadId'], isNotNull);
      expect(find.text('Sedang diperiksa'), findsOneWidget);
      expect(find.text('Kirim untuk diperiksa'), findsNothing);
    });

    testWidgets('pembeli memasang dan menutup permintaan; petani melihat yang masih dicari', (tester) async {
      await start(tester, as: FakeServer.buyer);
      await tap(tester, find.text('Pesanan'));
      await tap(tester, find.text('Permintaan saya'));
      await tap(tester, find.text('Buat permintaan'));
      await type(tester, 'Hasil panen', 'Durian montong');
      await type(tester, 'Jumlah', '50');
      await type(tester, 'Harga harapan per kg', '60000');
      await accessible(tester);
      await tap(tester, find.text('Pasang permintaan'));
      expect(server.demands.last['targetPrice'], 60000);
      expect(find.text('Durian montong, 50 kg'), findsOneWidget);
      await accessible(tester);
      await tester.pumpWidget(const SizedBox());
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Kebun'));
      await tap(tester, find.text('Permintaan pembeli'));
      expect(find.text('Durian montong, 50 kg'), findsOneWidget);
      expect(find.text('Alpukat mentega, 200 kg'), findsOneWidget);
      expect(find.text('Buat permintaan'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await start(tester, as: FakeServer.buyer);
      await tap(tester, find.text('Pesanan'));
      await tap(tester, find.text('Permintaan saya'));
      await tap(tester, find.text('Tutup'));
      await tap(tester, find.text('Tutup permintaan'));
      expect(server.demands.last['status'], 'CLOSED');
      expect(find.text('Tutup'), findsNothing);
    });

    testWidgets('panduan perawatan tetap terbaca tanpa sinyal setelah pernah dibuka', (tester) async {
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Akun'));
      await tap(tester, find.text('Panduan perawatan'));
      await tap(tester, find.text('Pupuk kandang'));
      expect(find.text('5 kg per pohon'), findsOneWidget);
      await accessible(tester);
      await tester.pumpWidget(const SizedBox());
      server.offline = true;
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Akun'));
      await tap(tester, find.text('Panduan perawatan'));
      expect(find.textContaining('Tidak ada sinyal'), findsOneWidget);
      expect(find.text('Bubur bordo'), findsOneWidget);
      expect(find.text('Obat jamur'), findsOneWidget);
    });

    testWidgets('tugas mengukur dicatat untuk satu pohon contoh, bukan semua pohon', (tester) async {
      server.taskActivity = 'PENGUKURAN';
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Ukur pohon'));
      expect(find.text('Pohon mana yang diukur?'), findsOneWidget);
      expect(find.text('Semua pohon'), findsNothing);
      await accessible(tester);
      await tap(tester, find.text('Durian nomor 3'));
      expect(find.text('Langkah 3 dari 5'), findsOneWidget, reason: 'kegiatan sudah terisi dari tugas');
      await tap(tester, find.text('Ambil foto'));
      await tap(tester, find.text('Pakai foto ini'));
      await tester.enterText(find.byType(TextField).first, '320');
      await tap(tester, find.text('Baik'));
      await tap(tester, find.text('Lanjut'));
      expect(find.text('Durian nomor 3'), findsOneWidget);
      await tap(tester, find.text('Kirim laporan'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(server.reports.single['treeId'], 't-3');
      expect(server.reports.single['activity'], 'PENGUKURAN');
      // Ditawari pohon contoh berikutnya, tanpa memilih kebun dan kegiatan lagi.
      await tap(tester, find.text('Ukur pohon lain'));
      expect(find.text('Pohon mana yang diukur?'), findsOneWidget);
      await tap(tester, find.text('Durian nomor 4'));
      expect(find.text('Langkah 3 dari 5'), findsOneWidget);
    });
  });

  group('debug', () {
    test('versi di aplikasi sama dengan pubspec.yaml', () {
      expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion\n'));
    });

    testWidgets('hanya di build demo', (tester) async {
      await start(tester, as: FakeServer.farmer);
      await tap(tester, find.text('Akun'));
      expect(find.text('Diagnostik'), findsNothing);
    });

    testWidgets('versi, server, tes sambungan, antrean, catatan kejadian, dan salin tanpa rahasia', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await start(tester, as: FakeServer.farmer, demo: true);
      await tap(tester, find.text('Akun'));
      await tap(tester, find.text('Diagnostik'));
      expect(find.text(appVersion), findsOneWidget);
      expect(find.text('${FakeServer.base}'), findsOneWidget);
      expect(find.text('Cultivator Online'), findsOneWidget);
      expect(find.textContaining('GET /tasks 200'), findsOneWidget);
      await accessible(tester);
      await tap(tester, find.text('Tes sambungan'));
      expect(find.textContaining(RegExp('Tersambung, [0-9]+ milidetik|Gagal: ')), findsOneWidget);
      await tap(tester, find.text('Salin info'));
      expect(copied, contains('NANDUR $appVersion'));
      expect(copied, contains('Antrean laporan: 0 menunggu, 0 draf, 0 gagal'));
      final t = tokens.value!;
      for (final secret in [t.access, t.refresh, 'password', 'Bearer', 'petani@nandur.test']) {
        expect(copied, isNot(contains(secret)), reason: 'info debug tidak boleh memuat "$secret"');
      }
    });
  });

  group('huruf 200% di layar 360 px', () {
    testWidgets('masuk, daftar, lupa kata sandi, dan akun tidak terpotong', (tester) async {
      await start(tester, size: const Size(360, 740), scale: 2, demo: true);
      await accessible(tester);
      await tap(tester, find.text('Belum punya akun? Daftar'));
      await accessible(tester);
      await tap(tester, find.text('Menanam'));
      await tap(tester, find.text('Lanjut'));
      await accessible(tester);
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.text('Lupa kata sandi?'));
      await type(tester, 'Email', 'tani@contoh.test');
      await tap(tester, find.text('Kirim kode'));
      await accessible(tester);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.text('Coba tanpa mendaftar'));
      await accessible(tester);
      await tap(tester, find.text('Akun'));
      await accessible(tester);
      await tap(tester, find.text('Diagnostik'));
      await accessible(tester);
    });
  });

  test('kata "demo" tidak tertulis di layar mana pun', () {
    // Teks biasa saja: sisipan $nama, alamat endpoint, dan email akun bersama bukan teks layar.
    final text = RegExp(r"'((?:[^'\\\n]|\\.)*)'");
    final found = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
      for (final line in f.readAsLinesSync().where((l) => !l.trimLeft().startsWith('//') && !l.startsWith('import'))) {
        for (final m in text.allMatches(line)) {
          final t = m[1]!.replaceAll(RegExp(r'\$\{[^}]*\}|\$\w+|\S*/demo/\S*|demo@\S+'), '');
          if (RegExp(r'\bdemo\b', caseSensitive: false).hasMatch(t) && t != 'demo' && t != 'DEMO') found.add('${f.path}: $t');
        }
      }
    }
    expect(found, isEmpty);
  });
}
