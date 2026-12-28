// Tangkapan layar ukuran HP dari widget sungguhan (huruf asli, server tiruan).
// Dilewati kecuali folder tujuan diberikan:
//   SHOTS_DIR=/tmp/gambar flutter test test/screenshots_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nandur/app.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/ui/widgets.dart' show Photo;

import 'support/fake_server.dart';
import 'support/offline.dart';

void main() {
  final dir = Platform.environment['SHOTS_DIR'] ?? '';
  final skip = dir.isEmpty; // tanpa SHOTS_DIR: dilewati
  late FakeServer server;
  late MemoryTokenStore tokens;
  late MemoryLocalStore store;

  setUpAll(() async {
    final root = Platform.environment['FLUTTER_ROOT'];
    if (root == null) return;
    final f = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) {
      await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();
    }
  });

  setUp(() {
    server = FakeServer()
      ..moreInvestments.addAll([
        FakeServer().investmentLike('inv-2', 'Alpukat', 'Kebun Alpukat Kejajar', 10, 'FUNDED', 20),
        FakeServer().investmentLike('inv-3', 'Jati', 'Ladang Jati Playen', 20, 'PENDING_PAYMENT', 0),
      ]);
    tokens = MemoryTokenStore();
    store = MemoryLocalStore();
  });

  Future<void> start(WidgetTester tester, {Map<String, Object>? as, double scale = 1, Size size = const Size(390, 844), bool demo = false, ApiClient? api}) async {
    debugDisableShadows = false;
    addTearDown(() => debugDisableShadows = true);
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    if (as != null) tokens.value = server.issue(as);
    await tester.pumpWidget(NandurApp(
      key: UniqueKey(),
      api: api ?? ApiClient(baseUri: FakeServer.base, store: tokens, client: server.httpClient),
      openStore: () async => store,
      device: FakeDevice(),
      demoLogin: true,
      serverSetting: demo,
      autoSchedule: false,
    ));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
  }

  Future<void> shot(WidgetTester tester, String name) async {
    await tester.pumpAndSettle();
    final view = tester.binding.renderViews.first;
    final layer = view.debugLayer! as OffsetLayer;
    final size = tester.view.physicalSize;
    final bytes = await tester.runAsync(() async {
      final ui.Image img = await layer.toImage(Offset.zero & size);
      final data = await img.toByteData(format: ui.ImageByteFormat.png);
      return data!.buffer.asUint8List();
    });
    File('$dir/$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!);
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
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

  testWidgets('masuk, daftar, lupa kata sandi', skip: skip, (tester) async {
    await start(tester, demo: true);
    await shot(tester, '01-masuk');
    await tap(tester, find.text('Belum punya akun? Daftar'));
    await tap(tester, find.text('Menanam'));
    await shot(tester, '03-daftar-1');
    await tap(tester, find.text('Lanjut'));
    await type(tester, 'Nama lengkap', 'Penanam Contoh');
    await type(tester, 'Kata sandi', 'rahasia123');
    await shot(tester, '04-daftar-2');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.text('Lupa kata sandi?'));
    await type(tester, 'Email', 'tani@contoh.test');
    await shot(tester, '05-lupa-1');
    await tap(tester, find.text('Kirim kode'));
    await tester.enterText(find.descendant(of: find.bySemanticsLabel('Kode 6 angka'), matching: find.byType(TextField)), '482913');
    await shot(tester, '06-lupa-2-kode');
    await tap(tester, find.text('Lanjut'));
    await type(tester, 'Kata sandi baru', 'baru12345');
    await shot(tester, '07-lupa-3');
    await tester.pump(const Duration(seconds: 61));
  });

  testWidgets('penanam', skip: skip, (tester) async {
    await start(tester, as: FakeServer.investor, demo: true);
    await shot(tester, '02-pohon-saya');
    await tap(tester, find.text('Durian di Kebun Lereng Timur'));
    await shot(tester, '08-kebun-penanam');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.text('Akun'));
    await shot(tester, '09-akun-penanam');
    await tap(tester, find.text('Diagnostik'));
    await shot(tester, '10-debug');
  });

  testWidgets('petani', skip: skip, (tester) async {
    server.taskActivity = 'PENGUKURAN';
    await start(tester, as: FakeServer.plainFarmer);
    await shot(tester, '11-tugas-petani');
    await tap(tester, find.text('Ukur pohon'));
    await shot(tester, '12-ukur-pohon-contoh');
    await tap(tester, find.text('Durian nomor 1'));
    await shot(tester, '13-laporan-foto');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.byTooltip('Kembali'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Kebun'));
    await shot(tester, '14-kebun-petani');
    await tap(tester, find.text('Lahan saya'));
    await tap(tester, find.text('Ajukan lahan'));
    await shot(tester, '15-ajukan-lahan-1');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.text('Permintaan pembeli'));
    await shot(tester, '16-permintaan-pembeli');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.text('Akun'));
    await shot(tester, '17-akun-petani');
    await tap(tester, find.text('Verifikasi Cultivator Online'));
    await shot(tester, '18-verifikasi');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.text('Panduan perawatan'));
    await tap(tester, find.text('Pupuk kandang'));
    await shot(tester, '19-panduan');
    await tap(tester, find.byTooltip('Kembali'));
    await tap(tester, find.text('Ganti kata sandi'));
    await shot(tester, '20-ganti-kata-sandi');
  });

  testWidgets('pembeli', skip: skip, (tester) async {
    await start(tester, as: FakeServer.buyer);
    await shot(tester, '21-pasar');
    await tap(tester, find.text('Pesanan'));
    await shot(tester, '22-pesanan');
    await tap(tester, find.text('Permintaan saya'));
    await tap(tester, find.text('Buat permintaan'));
    await shot(tester, '23-buat-permintaan');
  });

  testWidgets('huruf 200% di 360 px', skip: skip, (tester) async {
    await start(tester, scale: 2, size: const Size(360, 740), demo: true);
    await shot(tester, '30-masuk-200');
    await tap(tester, find.text('Coba tanpa mendaftar'));
    await shot(tester, '31-pohon-saya-200');
    await tap(tester, find.text('Akun'));
    await shot(tester, '32-akun-200');
  });

  testWidgets('kontras tinggi', skip: skip, (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(highContrast: true);
    await start(tester, as: FakeServer.investor);
    await shot(tester, '33-pohon-saya-kontras-tinggi');
  });

  // Tablet: 7 inci tegak, 10 inci tegak, 10 inci mendatar. Data contoh dan foto asli dari assets/data.
  for (final (nama, size) in const [
    ('600x960', Size(600, 960)),
    ('800x1280', Size(800, 1280)),
    ('1280x800', Size(1280, 800)),
  ]) {
    testWidgets('tablet $nama', skip: skip, (tester) async {
      Future<void> potret(String judul) async {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 150))); // foto selesai dibaca
        await shot(tester, 'tablet-$nama-$judul');
      }

      Future<void> peran(String nama) async {
        await tap(tester, find.text('Akun'));
        await tap(tester, find.text(nama));
      }

      await start(tester, size: size, api: offlineApi(store));
      await potret('01-masuk');
      await tap(tester, find.text('Coba tanpa mendaftar'));
      await potret('02-pohon-saya');
      await tap(tester, find.text('Sedang tumbuh'));
      await potret('03-kebun-penanam');
      await tap(tester, find.text('Peta pohon'));
      await potret('04-peta');
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.text('Lihat semua kabar'));
      await potret('05-kabar');
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.text('Tanam'));
      await potret('06-tanam');
      await tap(tester, find.byType(Photo));
      await potret('07-paket');
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.text('Akun'));
      await potret('08-akun');

      await peran('Jadi Cultivator Online');
      await tap(tester, find.text('Tugas'));
      await potret('09-tugas');
      await tap(tester, find.text('Kebun'));
      await potret('10-kebun');

      await peran('Jadi Pembeli');
      await tap(tester, find.text('Pasar'));
      await potret('11-pasar');
      await tap(tester, find.byType(Photo));
      await potret('12-hasil-panen');
      await tap(tester, find.byTooltip('Kembali'));
      await tap(tester, find.text('Pesanan'));
      await potret('13-pesanan');
    });
  }
}
