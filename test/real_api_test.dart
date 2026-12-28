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
import 'support/offline.dart';

void main() {
  final url = Platform.environment['NANDUR_E2E_URL'] ?? '';
  group('server sungguhan', skip: url.isEmpty ? 'NANDUR_E2E_URL tidak diisi' : false, () {
    _flows(() {
      HttpOverrides.global = null; // flutter_test memalsukan HTTP; uji ini butuh jaringan sungguhan.
      return ApiClient(baseUri: Uri.parse(url), store: MemoryTokenStore());
    }, reviewer: true);
  });
  // Alur yang sama persis, dijawab data di HP. Tanpa pengelola: lahan dan verifikasi langsung lolos.
  group('tanpa server', () => _flows(() => offlineApi(MemoryLocalStore()), reviewer: false));
}

void _flows(ApiClient Function() connect, {required bool reviewer}) {
  test('alur lengkap: tanam, lapor, panen, jual, selesai', () async {
    final api = connect();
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

  // Isi permintaan sama dengan layar di lib/screens/auth.dart dan lib/screens/more.dart.
  test('tahap 2: daftar, lupa dan ganti sandi, lahan, verifikasi, permintaan', () async {
    final api = connect();
    final session = Session(api);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final email = 'tani$stamp@contoh.test';

    // Daftar sebagai petani.
    await session.register(name: 'Tani Uji', email: email, phone: '081200000000', password: 'rahasia123', role: 'FARMER');
    expect(session.user!.role, 'FARMER');
    expect(session.user!.verificationStatus, 'UNSUBMITTED');

    // Ganti kata sandi: sandi lama salah ditolak; dengan refreshToken sesi ini tetap masuk.
    await expectLater(
        api.post('/auth/change-password',
            body: {'currentPassword': 'salah12345', 'newPassword': 'baru12345', 'refreshToken': api.tokens!.refresh}),
        throwsA(isA<ApiException>().having((e) => e.code, 'kode', 'WRONG_PASSWORD')));
    await api.post('/auth/change-password',
        body: {'currentPassword': 'rahasia123', 'newPassword': 'baru12345', 'refreshToken': api.tokens!.refresh});
    expect((await api.get('/me'))['email'], email, reason: 'sesi ini tetap masuk');

    // Ajukan lahan: dokumen pribadi, foto umum, lalu ajukan.
    final cert = await api.upload(tinyPng, 'berkas.png', public: false);
    final photo = await api.upload(tinyPng, 'berkas.png', public: true);
    final fields = {
      'name': 'Kebun Uji',
      'province': 'Jawa Tengah',
      'regency': 'Wonosobo',
      'district': 'Kejajar',
      'address': 'Dekat balai desa',
      'areaHa': 0.5,
      'elevationM': 700,
      'soilType': 'Vulkanik',
      'lat': -7.36,
      'lng': 109.9,
    };
    final made = Land(await api.post('/lands', body: {
      ...fields,
      'photoIds': [photo],
      'documents': [
        {'type': 'SERTIFIKAT', 'uploadId': cert}
      ],
    }));
    expect(made.status, 'DRAFT');
    expect(made.editable, isTrue);
    expect(made.address, 'Dekat balai desa');
    expect(made.lat, closeTo(-7.36, 0.0001));
    // "Perbaiki": ubah isian tanpa mengirim ulang dokumen, lalu ajukan.
    final fixed = Land(await api.patch('/lands/${made.id}', body: {...fields, 'areaHa': 1.5}));
    expect(fixed.areaHa, 1.5);
    await api.post('/lands/${made.id}/submit');
    final lands = (await api.list('/lands')).items.map(Land.new).toList();
    expect(lands.single.status, reviewer ? 'SUBMITTED' : 'VERIFIED');
    await expectLater(api.patch('/lands/${made.id}', body: {...fields, 'areaHa': 2}),
        throwsA(isA<ApiException>().having((e) => e.status, 'status', 409)));

    // Verifikasi petani: foto KTP pribadi dan rekening.
    final ktp = await api.upload(tinyPng, 'berkas.png', public: false);
    await api.post('/me/verification', body: {
      'idNumber': '3300000000000001',
      'bankName': 'BRI',
      'bankAccount': '1234567890',
      'bankHolder': 'Tani Uji',
      'ktpUploadId': ktp,
    });
    await session.refreshProfile();
    expect(session.user!.verificationStatus, reviewer ? 'PENDING' : 'VERIFIED');

    // Panduan perawatan terbuka tanpa masuk.
    final care = (await api.list('/care-items', auth: false)).items.map(CareItem.new).toList();
    expect(care, isNotEmpty);
    expect(care.first.name, isNotEmpty);
    await session.logout();

    // Lupa kata sandi: jawaban sama untuk email tak terdaftar, kode demo untuk yang terdaftar.
    final unknown = await api.post('/auth/forgot-password', body: {'email': 'tidakada$stamp@contoh.test'}, auth: false);
    expect(unknown['sent'], isTrue);
    expect(unknown['demoCode'], isNull);
    await expectLater(api.post('/auth/forgot-password', body: {'email': demoEmail}, auth: false),
        throwsA(isA<ApiException>().having((e) => e.code, 'kode', 'DEMO_ACCOUNT')));
    final sent = await api.post('/auth/forgot-password', body: {'email': email}, auth: false);
    final code = sent['demoCode'];
    expect(code, isA<String>(), reason: 'server uji harus berjalan dengan DEMO_MODE=true');
    final wrong = code == '000000' ? '111111' : '000000';
    await expectLater(
        api.post('/auth/reset-password', body: {'email': email, 'code': wrong, 'password': 'ketiga12345'}, auth: false),
        throwsA(isA<ApiException>().having((e) => e.code, 'kode', 'INVALID_CODE')));
    await api.post('/auth/reset-password', body: {'email': email, 'code': code, 'password': 'ketiga12345'}, auth: false);
    await expectLater(session.login(email, 'baru12345'), throwsA(isA<ApiException>()));
    await session.login(email, 'ketiga12345');
    expect(session.user!.email, email);
    await session.logout();

    // Permintaan: pembeli memasang, petani melihat, pembeli menutup.
    await session.login(demoEmail, demoPassword);
    await session.switchDemoRole('BUYER');
    final d = Demand(await api.post('/demands', body: {
      'type': 'REGULAR',
      'commodity': 'Durian uji $stamp',
      'productType': 'BUAH',
      'volume': 50,
      'unit': 'kg',
      'intensity': 'Setiap bulan',
      'targetPrice': 60000,
      'specification': '',
    }));
    expect(d.status, 'OPEN');
    expect((await api.list('/demands')).items.map(Demand.new).any((e) => e.id == d.id), isTrue);
    await session.switchDemoRole('FARMER');
    expect((await api.list('/demands')).items.map(Demand.new).any((e) => e.id == d.id), isTrue, reason: 'petani melihat yang masih dicari');
    await session.switchDemoRole('BUYER');
    await api.post('/demands/${d.id}/close');
    await session.switchDemoRole('FARMER');
    expect((await api.list('/demands')).items.map(Demand.new).any((e) => e.id == d.id), isFalse);
  }, timeout: const Timeout(Duration(minutes: 2)));
}
