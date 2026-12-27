import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nandur/core/api.dart';
import 'package:nandur/core/config.dart';
import 'package:nandur/core/local_store.dart';
import 'package:nandur/core/models.dart';
import 'package:nandur/core/report_queue.dart';
import 'package:nandur/core/session.dart';

import 'support/fake_server.dart';

void main() {
  late FakeServer server;
  late MemoryTokenStore tokenStore;
  late MemoryLocalStore store;
  late ApiClient api;
  late DateTime now;

  ReportQueue newQueue() => ReportQueue(api: api, store: store, now: () => now, autoSchedule: false);

  Future<LocalReport> draft(ReportQueue q, {int photos = 1, String? taskId}) async {
    final r = LocalReport(clientId: newClientId(), createdAt: now)
      ..investmentId = 'inv-1'
      ..activity = 'PEMUPUKAN'
      ..condition = 'BAIK'
      ..taskId = taskId;
    await q.save(r);
    for (var i = 0; i < photos; i++) {
      await q.addPhoto(r, tinyPng, ext: 'png');
    }
    return r;
  }

  setUp(() async {
    server = FakeServer();
    tokenStore = MemoryTokenStore();
    store = MemoryLocalStore();
    api = ApiClient(baseUri: FakeServer.base, store: tokenStore, client: server.httpClient);
    await api.setTokens(server.issue(FakeServer.farmer));
    now = DateTime(2026, 12, 27, 8);
  });

  test('draf dan antrean bertahan setelah aplikasi dimatikan, lalu terkirim saat ada sinyal', () async {
    server.offline = true;
    final q1 = newQueue();
    await q1.bind('u-petani');
    final r = await draft(q1);
    await q1.submit(r);
    await q1.syncNow();
    expect(q1.waiting, hasLength(1));
    expect(server.reports, isEmpty);
    await q1.flush();
    q1.dispose(); // aplikasi dimatikan

    final q2 = newQueue();
    await q2.bind('u-petani');
    expect(q2.waiting.single.clientId, r.clientId);
    expect(await q2.photoBytes(q2.waiting.single.photos.single), isNotNull, reason: 'salinan foto masih ada');

    server.offline = false;
    await q2.syncNow(force: true);
    expect(q2.waiting, isEmpty);
    expect(server.reports.single['clientId'], r.clientId);
    expect(server.reports.single['photoIds'], ['up-1']);
    expect(store.blobs, isEmpty, reason: 'foto dihapus dari HP setelah terkirim');
  });

  test('idempoten: jawaban server hilang, dikirim ulang, tetap satu laporan', () async {
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q, taskId: 'task-1');
    server.loseReportResponseOnce = true;
    await q.submit(r);
    await q.syncNow();
    expect(server.reports, hasLength(1), reason: 'server sudah menerima');
    expect(q.waiting, hasLength(1), reason: 'aplikasi belum tahu');
    await q.syncNow(force: true);
    expect(q.waiting, isEmpty);
    expect(server.reports, hasLength(1));
    expect(server.uploadCalls, 1, reason: 'foto tidak diunggah lagi');
    expect(server.doneTasks, ['task-1']);
  });

  test('gagal sebagian: foto yang sudah terunggah tidak diunggah lagi', () async {
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q, photos: 2);
    server.failUploadNumber = 2;
    await q.submit(r);
    await q.syncNow();
    expect(server.uploadsStored, 1);
    expect(server.reports, isEmpty);
    // Kemajuan sebagian tersimpan di berkas.
    final saved = jsonDecode(store.texts[ReportQueue.fileFor('u-petani')]!) as Map;
    expect(((saved['items'] as List).single as Map)['photos'][0]['uploadId'], 'up-1');

    await q.syncNow(force: true);
    expect(server.uploadsStored, 2, reason: 'hanya foto kedua yang diunggah');
    expect(server.uploadCalls, 3);
    expect(server.reports.single['photoIds'], ['up-1', 'up-2']);
  });

  test('coba lagi dengan jeda yang berlipat', () async {
    expect(backoffFor(1), const Duration(seconds: 5));
    expect(backoffFor(2), const Duration(seconds: 10));
    expect(backoffFor(3), const Duration(seconds: 20));
    expect(backoffFor(30), const Duration(minutes: 15));
    expect(backoffFor(1, noSignal: true), const Duration(seconds: 5));
    expect(backoffFor(30, noSignal: true), const Duration(seconds: 30));

    server.offline = true;
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q);
    await q.submit(r);
    await q.syncNow();
    expect(r.attempts, 1);
    expect(r.nextAttemptAt, now.add(const Duration(seconds: 5)));

    server.offline = false;
    await q.syncNow(); // belum waktunya
    expect(server.reports, isEmpty);
    now = now.add(const Duration(seconds: 6));
    await q.syncNow();
    expect(server.reports, hasLength(1));
  });

  test('sesi habis: laporan tidak hilang dan terkirim setelah masuk lagi', () async {
    final session = Session(api);
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q);
    server.expireAccess();
    server.rejectRefresh = true;
    await q.submit(r);
    await q.syncNow();
    expect(session.state, SessionState.signedOut);
    expect(session.notice, contains('tetap aman'));
    expect(api.tokens, isNull);
    await q.bind(null);
    expect(q.items, isEmpty);
    await q.flush();
    expect(store.texts[ReportQueue.fileFor('u-petani')], contains(r.clientId), reason: 'masih di berkas akun petani');

    server.rejectRefresh = false;
    await api.setTokens(server.issue(FakeServer.farmer)); // masuk lagi
    await q.bind('u-petani');
    await q.syncNow(force: true);
    expect(q.waiting, isEmpty);
    expect(server.reports.single['ownerId'], 'u-petani');
  });

  test('per akun: akun lain tidak melihat dan tidak mengirim laporan petani', () async {
    server.offline = true;
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q);
    await q.submit(r);
    await q.syncNow();

    // Keluar, lalu pembeli masuk di HP yang sama. Sinyal kembali.
    await q.bind(null);
    server.offline = false;
    await api.setTokens(server.issue(FakeServer.buyer));
    await q.bind('u-pembeli');
    expect(q.items, isEmpty);
    await q.syncNow(force: true);
    expect(server.reports, isEmpty);
    expect(await q.waitingCountFor('u-petani'), 1);

    // Petani masuk lagi: baru terkirim, atas nama petani.
    await api.setTokens(server.issue(FakeServer.farmer));
    await q.bind('u-petani');
    await q.syncNow(force: true);
    expect(server.reports.single['ownerId'], 'u-petani');
  });

  test('token akun lain tidak pernah dipakai untuk antrean akun ini', () async {
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q);
    // Token berganti tanpa antrean diberi tahu (kasus balapan).
    await api.setTokens(server.issue(FakeServer.buyer));
    await q.submit(r);
    await q.syncNow(force: true);
    expect(server.reports, isEmpty);
    expect(server.uploadCalls, 0);
    expect(q.waiting, hasLength(1));
    expect(r.attempts, 0);
  });

  test('akun demo ganti peran: antrean petani tinggal di HP dan terkirim saat kembali jadi petani', () async {
    final session = Session(api);
    await session.restore();
    final q = newQueue();
    session.addListener(() => q.bind(session.user?.id));
    await q.bind(session.user!.id);

    server.offline = true;
    final r = await draft(q);
    await q.submit(r);
    await q.syncNow();
    server.offline = false;

    await session.switchDemoRole('BUYER');
    await pumpEventQueue();
    expect(session.user!.role, 'BUYER');
    expect(q.account, 'u-pembeli');
    expect(q.items, isEmpty);
    await q.syncNow(force: true);
    expect(server.reports, isEmpty);

    await session.switchDemoRole('FARMER');
    await pumpEventQueue();
    await q.syncNow(force: true);
    expect(server.reports.single['ownerId'], 'u-petani');
  });

  test('perbaikan laporan dikirim dengan PATCH dan tidak dobel', () async {
    server.reports.add({'id': 'r-9', 'clientId': 'c-9', 'ownerId': 'u-petani', 'status': 'NEEDS_REVISION', 'notes': ''});
    final q = newQueue();
    await q.bind('u-petani');
    final r = LocalReport.revisionOf(
        Report({'id': 'r-9', 'clientId': 'c-9', 'investmentId': 'inv-1', 'activity': 'PENGUKURAN', 'status': 'NEEDS_REVISION', 'reviewNote': 'Foto buram'}),
        investmentName: 'Kebun',
        treeName: 'Semua pohon')
      ..heightCm = 330;
    await q.save(r);
    await q.addPhoto(r, tinyPng, ext: 'png');
    server.loseReportResponseOnce = true;
    await q.submit(r);
    await q.syncNow();
    expect(server.reports.single['status'], 'SUBMITTED');
    expect(q.waiting, hasLength(1));
    await q.syncNow(force: true); // server menjawab INVALID_STATE: berarti sudah masuk
    expect(q.waiting, isEmpty);
    expect(q.failed, isEmpty);
    expect(server.reports.single['heightCm'], 330);
  });

  test('ditolak server: ditandai perlu diperbaiki dengan sebabnya, bisa dibuka lagi', () async {
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q);
    server.reportError = 400;
    await q.submit(r);
    await q.syncNow();
    expect(r.state, LocalState.failed);
    expect(r.lastError, contains('Catatan terlalu pendek'));
    await q.reopen(r);
    server.reportError = null;
    await q.submit(r);
    await q.syncNow(force: true);
    expect(server.reports, hasLength(1));
    expect(server.uploadCalls, 1);
  });

  test('hapus draf bisa diurungkan', () async {
    final q = newQueue();
    await q.bind('u-petani');
    final r = await draft(q);
    await q.remove(r);
    expect(q.items, isEmpty);
    await q.restore(r);
    expect(await q.photoBytes(r.photos.single), isNotNull);
    await q.remove(r);
    await q.purge(r);
    expect(store.blobs, isEmpty);
  });

  group('refresh token', () {
    test('satu refresh untuk banyak permintaan bersamaan', () async {
      server.expireAccess();
      server.refreshDelay = const Duration(milliseconds: 20);
      final results = await Future.wait([for (var i = 0; i < 6; i++) api.get('/me')]);
      expect(server.refreshCalls, 1);
      expect(results.every((r) => r['id'] == 'u-petani'), isTrue);
      expect(tokenStore.value!.access, api.tokens!.access, reason: 'token baru tersimpan');
    });

    test('refresh ditolak: sesi dihapus dan pengguna diberi tahu', () async {
      var expired = 0;
      api.onSessionExpired = () => expired++;
      server.expireAccess();
      server.rejectRefresh = true;
      await expectLater(api.get('/me'), throwsA(isA<ApiException>().having((e) => e.isSessionExpired, 'sesi habis', true)));
      expect(expired, 1);
      expect(tokenStore.value, isNull);
    });

    test('refresh gagal karena sinyal: token tidak dibuang', () async {
      server.expireAccess();
      server.refreshUnreachable = true;
      await expectLater(api.get('/me'), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'jaringan', true)));
      expect(tokenStore.value, isNotNull);
      server.refreshUnreachable = false;
      expect((await api.get('/me'))['id'], 'u-petani');
    });
  });

  group('alamat server', () {
    test('rilis hanya https', () {
      expect(() => validateBaseUrl('http://api.nandur.id/v1', release: true), throwsA(isA<ConfigError>()));
      expect(() => validateBaseUrl('http://localhost:4000/v1', release: true), throwsA(isA<ConfigError>()));
      expect(validateBaseUrl('https://api.nandur.id/v1', release: true).host, 'api.nandur.id');
      expect(() => resolveBaseUri(env: '', release: true), throwsA(isA<ConfigError>()));
    });
    test('build demo: http boleh ke Wi-Fi lokal, tidak pernah ke internet', () {
      for (final ok in ['http://192.168.1.10:4000/v1', 'http://10.0.0.7:4000/v1', 'http://172.20.1.1:4000/v1', 'http://10.0.2.2:4000/v1']) {
        expect(validateBaseUrl(ok, release: true, demo: true).scheme, 'http');
      }
      for (final bad in ['http://8.8.8.8:4000/v1', 'http://api.nandur.id/v1', 'http://172.32.0.1/v1', 'http://192.169.1.1/v1', 'ftp://192.168.1.1/v1']) {
        expect(() => validateBaseUrl(bad, release: true, demo: true), throwsA(isA<ConfigError>()), reason: bad);
      }
      expect(validateBaseUrl('https://demo.nandur.id/v1', release: true, demo: true).scheme, 'https');
      expect(() => validateBaseUrl('http://192.168.1.10:4000/v1', release: true), throwsA(isA<ConfigError>()),
          reason: 'rilis biasa tetap https saja');
      expect(normalizeServerInput(' 192.168.1.10:4000 '), 'http://192.168.1.10:4000/v1');
      expect(normalizeServerInput('https://demo.nandur.id/v1/'), 'https://demo.nandur.id/v1');
      expect(resolveBaseUri(env: '', release: true, demo: true, web: false, platform: TargetPlatform.android).host, '10.0.2.2');
    });
    test('debug: http hanya untuk mesin sendiri', () {
      expect(validateBaseUrl('http://10.0.2.2:4000/v1', release: false).port, 4000);
      expect(validateBaseUrl('http://localhost:4000/v1', release: false).host, 'localhost');
      expect(() => validateBaseUrl('http://192.168.1.5:4000/v1', release: false), throwsA(isA<ConfigError>()));
      expect(debugDefaultBaseUrl(web: false, platform: TargetPlatform.android), 'http://10.0.2.2:4000/v1');
      expect(debugDefaultBaseUrl(web: false, platform: TargetPlatform.iOS), 'http://localhost:4000/v1');
    });
  });
}
