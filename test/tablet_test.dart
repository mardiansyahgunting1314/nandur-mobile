// Tata letak tablet: kolom, dua panel, navigasi samping, putar layar, dan huruf 200%.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nandur/app.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/ui/brand.dart' show GrowthRings;
import 'package:nandur/ui/widgets.dart';

import 'support/contrast.dart';
import 'support/fake_server.dart';
import 'support/offline.dart';

const tegak = Size(800, 1280), mendatar = Size(1280, 800), kecil = Size(600, 960), hp = Size(390, 844);

void main() {
  Future<void> start(WidgetTester tester, Size size, {double scale = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final store = MemoryLocalStore();
    await tester.pumpWidget(NandurApp(
        api: offlineApi(store), openStore: () async => store, device: FakeDevice(), demoLogin: true, autoSchedule: false));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f.first);
    await tester.pumpAndSettle();
    await tester.tap(f.first);
    await tester.pumpAndSettle();
  }

  Future<void> role(WidgetTester tester, String label) async {
    await tap(tester, find.text('Akun'));
    await tap(tester, find.text(label));
  }

  Future<void> rotate(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    await tester.pumpAndSettle();
  }

  /// Jumlah kartu di baris pertama.
  int columns(WidgetTester tester, Finder cards) {
    final rects = [for (var i = 0; i < cards.evaluate().length; i++) tester.getRect(cards.at(i))];
    return rects.where((r) => (r.top - rects.first.top).abs() < 1).length;
  }

  for (final (size, n) in const [(hp, 1), (kecil, 1), (tegak, 2), (mendatar, 3)]) {
    testWidgets('kartu kebun ${size.width.toInt()} px: $n kolom', (tester) async {
      await start(tester, size);
      await tap(tester, find.text('Coba tanpa mendaftar'));
      expect(find.byType(GrowthRings).evaluate().length, greaterThanOrEqualTo(3));
      expect(columns(tester, find.byType(GrowthRings)), n);
      expectTextContrast(tester);
    });
  }

  testWidgets('detail kebun: dua panel di tablet, bertumpuk di HP', (tester) async {
    await start(tester, mendatar);
    await tap(tester, find.text('Coba tanpa mendaftar'));
    await tap(tester, find.text('Sedang tumbuh'));
    expect(tester.getRect(find.text('Dana titipan')).left, greaterThan(tester.getRect(find.byType(GrowthRings)).right));
    await rotate(tester, hp);
    expect(tester.getRect(find.text('Dana titipan')).top, greaterThan(tester.getRect(find.byType(GrowthRings)).bottom));
  });

  testWidgets('navigasi samping setinggi layar, ringkas saat tegak', (tester) async {
    await start(tester, tegak);
    await tap(tester, find.text('Coba tanpa mendaftar'));
    final nav = find.ancestor(of: find.text('Tanam'), matching: find.byType(Glass));
    expect(tester.getRect(nav).top, 12);
    expect(tester.getRect(nav).bottom, 1268);
    expect(tester.getRect(nav).width, lessThan(120));
    expectTextContrast(tester);
    await rotate(tester, mendatar);
    expect(tester.getRect(nav).width, 220);
    expect(tester.getRect(nav).bottom, 788);
  });

  testWidgets('putar layar: tab, kata pencarian, dan isian pesanan tidak hilang', (tester) async {
    await start(tester, kecil); // navigasi bawah
    await tap(tester, find.text('Coba tanpa mendaftar'));
    await role(tester, 'Jadi Pembeli');
    await tap(tester, find.text('Pasar'));
    await tester.enterText(find.byType(TextField), 'durian');
    await rotate(tester, const Size(960, 600)); // navigasi samping
    expect(find.text('Hasil panen langsung dari kebun mitra.'), findsOneWidget);
    expect(find.text('durian'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '');
    await tap(tester, find.byType(Photo));
    await tester.enterText(find.byType(TextField).first, '7');
    await rotate(tester, hp);
    expect(find.text('7'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Semua tab dan halaman detail, tegak, mendatar, dan HP mendatar, huruf biasa dan 200%.
  for (final size in const [kecil, tegak, mendatar, Size(740, 360)]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('tidak ada yang terpotong: ${size.width.toInt()}x${size.height.toInt()}, huruf ${scale.toInt()}00%', (tester) async {
        await start(tester, size, scale: scale);
        void ok(String at) => expect(tester.takeException(), isNull, reason: at);
        ok('masuk');
        await tap(tester, find.text('Coba tanpa mendaftar'));
        ok('pohon saya');
        await tap(tester, find.text('Sedang tumbuh'));
        ok('detail kebun');
        await tap(tester, find.text('Peta pohon'));
        ok('peta');
        await tap(tester, find.byTooltip('Kembali'));
        await tap(tester, find.text('Lihat semua kabar'));
        ok('kabar');
        await tap(tester, find.byTooltip('Kembali'));
        await tap(tester, find.byTooltip('Kembali'));
        await tap(tester, find.text('Tanam'));
        ok('tanam');
        await tap(tester, find.byType(Photo));
        ok('paket');
        await tap(tester, find.byTooltip('Kembali'));
        await role(tester, 'Jadi Cultivator Online');
        await tap(tester, find.text('Tugas'));
        ok('tugas');
        await tap(tester, find.text('Kebun'));
        ok('kebun');
        await role(tester, 'Jadi Pembeli');
        await tap(tester, find.text('Pasar'));
        ok('pasar');
        await tap(tester, find.byType(Photo));
        ok('hasil panen');
        await tap(tester, find.byTooltip('Kembali'));
        await tap(tester, find.text('Pesanan'));
        ok('pesanan');
      });
    }
  }
}
