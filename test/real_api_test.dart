// Uji alur demo ke server NANDUR sungguhan. Dilewati kecuali alamatnya diberikan:
//   NANDUR_E2E_URL=http://127.0.0.1:4000/v1 flutter test test/real_api_test.dart
// Memakai kelas yang sama dengan aplikasi (ApiClient, Session, ReportQueue) dan
// isi permintaan yang sama dengan layar-layarnya. Mengubah data demo di server itu.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/core/models.dart';
import 'package:nandur/core/report_queue.dart';
import 'package:nandur/core/session.dart';
import 'package:nandur/screens/auth.dart' show demoEmail, demoPassword;

import 'support/fake_server.dart' show tinyPng;

void main() {
  final url = Platform.environment['NANDUR_E2E_URL'] ?? '';

  test('alur demo lengkap di server sungguhan', skip: url.isEmpty ? 'NANDUR_E2E_URL tidak diisi' : false, () async {
    HttpOverrides.global = null; // flutter_test memalsukan HTTP; uji ini butuh jaringan sungguhan.
    final api = ApiClient(baseUri: Uri.parse(url), store: MemoryTokenStore());
    final session = Session(api);
    final queue = ReportQueue(api: api, store: MemoryLocalStore(), autoSchedule: false);
    await api.ping();

    // 1. Penanam: masuk, lihat pohon, minta harga, setuju, bayar simulasi.
    await session.login(demoEmail, demoPassword);
    expect(session.user!.demo, isTrue);
    expect(session.user!.role, 'INVESTOR');
    await queue.bind(session.user!.id);
    final before = (await api.list('/investments')).items.map(Investment.new).toList();
    expect(before, isNotEmpty);
    final growing = before.firstWhere((i) => i.status == 'GROWING');
    final trees = (await api.list('/investments/${growing.id}/trees')).items.map(Tree.new).toList();
    expect(trees, isNotEmpty);
    final p = (await api.list('/packages')).items.map(Package.new).firstWhere((p) => p.availableSlots > 0);
    final body = {
      'packageId': p.id,
      'treeCount': p.minTrees,
      'spacing': p.spacingOptions.isEmpty ? '3x3' : p.spacingOptions.first,
      'fertilizerPlan': 'STANDAR',
      'carePlan': 'DASAR',
      'harvestMethod': 'SEKALIGUS',
    };
    final quote = Quote(await api.post('/investments/quote', body: body));
    expect(quote.total, greaterThan(0));
    final made = Investment(await api.post('/investments', body: {...body, 'agree': true}));
    expect(made.status, 'PENDING_PAYMENT');
    await api.post('/investments/${made.id}/pay-simulated');
    final paid = (await api.list('/investments')).items.map(Investment.new).firstWhere((i) => i.id == made.id);
    expect(paid.status, isNot('PENDING_PAYMENT'));

    // 2. Petani: tugas, laporan berfoto lewat antrean (dikirim dua kali: tetap satu laporan).
    await session.switchDemoRole('FARMER');
    final farmerId = session.user!.id;
    await queue.bind(farmerId);
    final tasks = (await api.list('/tasks')).items.map(FarmTask.new).toList();
    expect(tasks, isNotEmpty);
    final farmerInv = (await api.list('/investments')).items.map(Investment.new).toList();
    final target = farmerInv.firstWhere((i) => i.status == 'GROWING');
    final r = LocalReport(clientId: newClientId(), createdAt: DateTime.now())
      ..investmentId = target.id
      ..activity = 'PEMUPUKAN'
      ..condition = 'BAIK'
      ..heightCm = 120;
    await queue.save(r);
    await queue.addPhoto(r, tinyPng, ext: 'png');
    await queue.submit(r);
    await queue.syncNow(force: true);
    expect(queue.waiting, isEmpty, reason: queue.items.map((e) => '${e.state} ${e.lastError}').join(', '));
    final mine = (await api.list('/reports')).items.map(Report.new).toList();
    expect(mine.where((e) => e.clientId == r.clientId), hasLength(1));
    // Kirim ulang dengan clientId yang sama: server tidak boleh membuat laporan kedua.
    final again = await api.post('/reports', body: r.toBody());
    expect(again['id'], mine.firstWhere((e) => e.clientId == r.clientId).id);
    expect((await api.list('/reports')).items.map(Report.new).where((e) => e.clientId == r.clientId), hasLength(1));

    // 3. Petani: catat panen dan jual.
    final harvestable = farmerInv.firstWhere((i) => i.status == 'GROWING' || i.status == 'HARVESTED');
    final h = Harvest(await api.post('/harvests', body: {
      'packageId': harvestable.package.id,
      'productType': 'BUAH',
      'quantity': 25,
      'unit': 'kg',
      'harvestedAt': DateTime.now().toUtc().toIso8601String(),
      'notes': '',
    }));
    final listing = Listing(await api.post('/listings',
        body: {'harvestId': h.id, 'title': 'Hasil panen uji', 'pricePerUnit': 20000, 'shippingNote': 'Diantar'}));

    // 4. Pembeli: lihat pasar, pesan.
    await session.switchDemoRole('BUYER');
    expect(session.user!.id, isNot(farmerId), reason: 'tiap peran adalah pengguna berbeda');
    await queue.bind(session.user!.id);
    expect(queue.items, isEmpty, reason: 'laporan petani tidak terlihat di akun pembeli');
    final market = (await api.list('/listings', auth: false)).items.map(Listing.new).toList();
    expect(market.any((l) => l.id == listing.id), isTrue);
    final order = Order(await api.post('/orders', body: {'listingId': listing.id, 'quantity': 2, 'shippingAddress': 'Alamat uji'}));
    expect(order.total, 40000);

    // 5. Petani menerima dan mengirim, pembeli menyelesaikan.
    await session.switchDemoRole('FARMER');
    await api.post('/orders/${order.id}/confirm');
    await api.post('/orders/${order.id}/ship');
    await session.switchDemoRole('BUYER');
    await api.post('/orders/${order.id}/complete');
    final done = (await api.list('/orders')).items.map(Order.new).firstWhere((o) => o.id == order.id);
    expect(done.status, 'COMPLETED');
    queue.dispose();
  }, timeout: const Timeout(Duration(minutes: 2)));
}
