// Mode tanpa server: uang tetap pas, data bertahan, dan layar berjalan tanpa jaringan.
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nandur/app.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/core/models.dart';
import 'package:nandur/core/report_queue.dart';
import 'package:nandur/core/session.dart';
import 'package:nandur/offline/backend.dart';
import 'package:nandur/screens/auth.dart' show demoEmail, demoPassword;

import 'support/contrast.dart';
import 'support/fake_server.dart';
import 'support/offline.dart';

class _FullDisk extends MemoryLocalStore {
  bool full = false;
  @override
  Future<void> write(String name, String text) => full ? Future.error(StateError('penuh')) : super.write(name, text);
}

void main() {
  List<Map<String, dynamic>> table(MemoryLocalStore s, String t) =>
      List<Map<String, dynamic>>.from((jsonDecode(s.texts[OfflineBackend.dataFile]!)['db'] as Map)[t] as List);
  int sum(Iterable<Map<String, dynamic>> rows) => rows.fold(0, (a, e) => a + (e['amount'] as int));

  test('uang: dana titipan cair 40/30/30 sampai nol, bagi hasil sama persis dengan penjualan', () async {
    final store = MemoryLocalStore();
    final api = offlineApi(store);
    final session = Session(api);
    await session.login(demoEmail, demoPassword);
    final p = (await api.list('/packages')).items.map(Package.new).firstWhere((p) => p.availableSlots > p.minTrees + 7);
    final n = p.minTrees + 7;
    final body = {
      'packageId': p.id, 'treeCount': n, 'spacing': p.spacingOptions.first, //
      'fertilizerPlan': 'INTENSIF', 'carePlan': 'LENGKAP', 'harvestMethod': 'SEKALIGUS',
    };
    final q = Quote(await api.post('/investments/quote', body: body));
    final unit = (p.pricePerTree * 1.2 * 1.15).round();
    expect([q.unitPrice, q.subtotal, q.managementFee, q.total],
        [unit, unit * n, (unit * n * 0.05).round(), unit * n + (unit * n * 0.05).round()]);
    final id = Investment(await api.post('/investments', body: {...body, 'agree': true})).id;
    await api.post('/investments/$id/pay-simulated');
    await api.post('/investments/$id/pay-simulated'); // ketuk dua kali: tidak dobel
    expect((await api.list('/investments/$id/trees')).total, n);
    expect(table(store, 'ledger').where((e) => e['investmentId'] == id && e['type'] == 'DEPOSIT'), hasLength(1));

    await session.switchDemoRole('FARMER');
    Future<int> escrow() async => Investment(await api.get('/investments/$id')).escrowBalance;
    Future<void> report(String activity) => api.post('/reports', body: {
          'clientId': newClientId(), 'investmentId': id, 'activity': activity, 'condition': 'BAIK', //
          'occurredAt': DateTime.now().toUtc().toIso8601String(), 'photoIds': [], if (activity == 'PENGUKURAN') 'heightCm': 90,
        });
    expect(await escrow(), q.subtotal);
    await report('PENANAMAN');
    expect(Investment(await api.get('/investments/$id')).status, 'GROWING');
    expect(await escrow(), q.subtotal - q.subtotal * 40 ~/ 100);
    await report('PEMUPUKAN');
    await report('PEMUPUKAN'); // tahap yang sama hanya cair sekali
    expect(await escrow(), q.subtotal - q.subtotal * 40 ~/ 100 - q.subtotal * 30 ~/ 100);
    await report('PENGUKURAN');
    final h = Harvest(await api.post('/harvests', body: {
      'packageId': p.id, 'productType': 'BUAH', 'quantity': 7, 'unit': 'kg', 'harvestedAt': DateTime.now().toUtc().toIso8601String(), //
    }));
    expect(await escrow(), 0);
    final l = Listing(await api.post('/listings', body: {'harvestId': h.id, 'title': 'Uji bagi hasil', 'pricePerUnit': 33337}));

    await session.switchDemoRole('BUYER');
    await expectLater(api.post('/orders', body: {'listingId': l.id, 'quantity': 8, 'shippingAddress': 'Alamat uji'}),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)));
    final o = Order(await api.post('/orders', body: {'listingId': l.id, 'quantity': 7, 'shippingAddress': 'Alamat uji'}));
    await session.switchDemoRole('FARMER');
    await api.post('/orders/${o.id}/confirm');
    await api.post('/orders/${o.id}/ship');
    await session.switchDemoRole('BUYER');
    await api.post('/orders/${o.id}/complete');
    await api.post('/orders/${o.id}/complete');
    final entries = table(store, 'ledger').where((e) => e['orderId'] == o.id).toList();
    expect(sum(entries), 7 * 33337);
    expect(entries.every((e) => (e['amount'] as int) >= 0), isTrue);
    expect(entries.where((e) => e['type'] == 'SALE_COMMISSION'), hasLength(1));
    expect(entries.where((e) => e['type'] == 'PAYOUT_INVESTOR' && e['investmentId'] == id), hasLength(1));
  });

  test('data dan sesi bertahan setelah aplikasi ditutup, kata sandi tidak tersimpan apa adanya', () async {
    final store = MemoryLocalStore(), tokens = MemoryTokenStore();
    var api = offlineApi(store, tokens: tokens);
    await Session(api).register(name: 'Penanam Uji', email: 'uji@contoh.test', phone: '081200000000', password: 'rahasia-sekali-1', role: 'INVESTOR');
    final photo = await api.upload(tinyPng, 'a.png', public: false);
    expect(store.texts[OfflineBackend.dataFile], isNot(contains('rahasia-sekali-1')));

    api = offlineApi(store, tokens: tokens);
    await api.loadTokens();
    expect((await api.get('/me'))['email'], 'uji@contoh.test');
    expect(await api.local!.photo(photo, userId: api.tokens!.userId), tinyPng);
    expect(await api.local!.photo(photo, userId: 'orang-lain'), isNull);
    expect((await api.list('/investments')).items, isEmpty, reason: 'akun baru tidak melihat kebun orang lain');
  });

  test('data dari versi 0.3.0: login contoh yang baru berlaku, data lama tetap ada', () async {
    final store = MemoryLocalStore();
    final before = offlineApi(store);
    await Session(before).login(demoEmail, demoPassword);
    final id = (await before.list('/investments')).items.map(Investment.new).firstWhere((i) => i.status == 'PENDING_PAYMENT').id;
    await before.post('/investments/$id/pay-simulated');
    store.texts[OfflineBackend.dataFile] = store.texts[OfflineBackend.dataFile]!.replaceAll(demoEmail, 'demo@lama.test');

    final after = offlineApi(store);
    await Session(after).login('demo@nandur.com', 'user123');
    expect(Investment(await after.get('/investments/$id')).status, 'FUNDED');
    await expectLater(Session(after).login('demo@lama.test', 'user123'), throwsA(isA<ApiException>()));
  });

  test('penyimpanan penuh: ditolak dengan jelas dan tidak ada perubahan setengah jadi', () async {
    final store = _FullDisk();
    final api = offlineApi(store);
    await Session(api).login(demoEmail, demoPassword);
    final waiting = (await api.list('/investments')).items.map(Investment.new).firstWhere((i) => i.status == 'PENDING_PAYMENT');
    store.full = true;
    await expectLater(api.post('/investments/${waiting.id}/pay-simulated'),
        throwsA(isA<ApiException>().having((e) => e.message, 'pesan', contains('ruang penyimpanan'))));
    store.full = false;
    expect(Investment(await api.get('/investments/${waiting.id}')).status, 'PENDING_PAYMENT');
    expect((await api.list('/investments/${waiting.id}/trees')).items, isEmpty);
  });

  test('berkas rusak disisihkan lalu mulai dari data contoh; mulai ulang menghapus akun', () async {
    final store = MemoryLocalStore()..texts[OfflineBackend.dataFile] = '{"versi":1,"db"';
    final api = offlineApi(store);
    final session = Session(api);
    await session.login(demoEmail, demoPassword);
    expect(store.texts['${OfflineBackend.dataFile}.rusak'], isNotNull);
    await session.register(name: 'Akun Baru', email: 'baru@contoh.test', phone: '081200000000', password: 'rahasia123', role: 'BUYER');
    await api.upload(tinyPng, 'a.png', public: true);
    expect(store.blobs, hasLength(1));
    await api.local!.reset();
    expect(store.blobs, isEmpty);
    await expectLater(session.login('baru@contoh.test', 'rahasia123'), throwsA(isA<ApiException>()));
    await session.login(demoEmail, demoPassword);
  });

  test('data contoh selalu terasa baru, dan semua foto contoh ada', () async {
    final store = MemoryLocalStore();
    final api = offlineApi(store);
    await Session(api).login(demoEmail, demoPassword);
    final latest = table(store, 'reports').map((r) => DateTime.parse('${r['createdAt']}')).reduce((a, b) => a.isAfter(b) ? a : b);
    expect(DateTime.now().difference(latest).inDays, lessThan(7));
    expect(latest.isAfter(DateTime.now()), isFalse);
    expect(table(store, 'reports').where((r) => r['status'] == 'SUBMITTED'), isEmpty, reason: 'tidak ada pengelola di HP');
    for (final t in table(store, 'tasks').where((t) => t['status'] == 'TODO' && t['activity'] == 'PENANAMAN')) {
      expect(table(store, 'investments').firstWhere((i) => i['id'] == t['investmentId'])['status'], 'FUNDED');
    }
    for (final u in table(store, 'uploads')) {
      expect(await api.local!.photo('${u['id']}'), isNotEmpty);
    }
  });

  testWidgets('layar: masuk tanpa server, tidak ada kata server, foto tampil, ganti peran', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final store = MemoryLocalStore();
    await tester.pumpWidget(NandurApp(
        api: offlineApi(store), openStore: () async => store, device: FakeDevice(), demoLogin: true, serverSetting: false, autoSchedule: false));
    await tester.pump(const Duration(milliseconds: 950));
    await tester.pumpAndSettle();
    expect(find.text('Alamat server'), findsNothing);
    final note = tester.getRect(find.textContaining('tanpa internet'));
    expect(note.bottom, lessThan(844));
    expectTextContrast(tester);
    await tester.tap(find.text('Coba tanpa mendaftar'));
    await tester.pumpAndSettle();
    expect(find.text('Total ditanamkan'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Akun'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Diagnostik'), 100, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Diagnostik'));
    await tester.pumpAndSettle();
    expect(find.text('Di HP ini, tanpa server'), findsOneWidget);
    expect(find.text('Alamat server'), findsNothing);
    await tester.tap(find.text('Mulai ulang data contoh'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus dan mulai ulang'));
    await tester.pumpAndSettle();
    expect(find.text('Coba tanpa mendaftar'), findsOneWidget);
  });
}
