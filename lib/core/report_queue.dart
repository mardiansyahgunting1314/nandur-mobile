import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'api.dart' hide Json;
import 'local_store.dart';
import 'models.dart';

/// UUID v4 untuk clientId laporan.
String newClientId([Random? random]) {
  final r = random ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((e) => e.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

enum LocalState { draft, queued, failed, sent }

class LocalPhoto {
  LocalPhoto({this.blob, this.uploadId, this.url});

  /// Nama salinan foto di perangkat. Kosong untuk foto yang sudah ada di server.
  String? blob;

  /// Terisi setelah berhasil diunggah, supaya tidak diunggah dua kali.
  String? uploadId;
  String? url;

  Json toJson() => {'blob': blob, 'uploadId': uploadId, 'url': url};
  static LocalPhoto fromJson(Json j) =>
      LocalPhoto(blob: j['blob'] as String?, uploadId: j['uploadId'] as String?, url: j['url'] as String?);
}

/// Laporan yang hidup di perangkat: draf, antrean, gagal, atau baru terkirim.
class LocalReport {
  LocalReport({required this.clientId, required this.createdAt});

  final String clientId;
  final DateTime createdAt;
  LocalState state = LocalState.draft;
  int step = 0;

  /// Terisi bila ini perbaikan laporan yang diminta pemeriksa.
  String? serverId;
  String? reviewNote;
  String? taskId;
  String? taskTitle;
  bool taskDone = false;
  bool reportSent = false;

  String investmentId = '';
  String investmentName = '';
  String? treeId;
  String treeName = '';
  String activity = '';
  DateTime? occurredAt;
  String notes = '';
  double? heightCm;
  double? diameterCm;
  double? lastHeightCm;
  double? lastDiameterCm;
  String? condition;
  bool hasFlower = false;
  bool hasFruit = false;
  String inputName = '';
  String inputDose = '';
  double? lat;
  double? lng;
  List<LocalPhoto> photos = [];

  int attempts = 0;
  DateTime? nextAttemptAt;
  String? lastError;
  DateTime? sentAt;

  bool get isRevision => serverId != null;

  Json toJson() => {
        'clientId': clientId,
        'createdAt': createdAt.toIso8601String(),
        'state': state.name,
        'step': step,
        'serverId': serverId,
        'reviewNote': reviewNote,
        'taskId': taskId,
        'taskTitle': taskTitle,
        'taskDone': taskDone,
        'reportSent': reportSent,
        'investmentId': investmentId,
        'investmentName': investmentName,
        'treeId': treeId,
        'treeName': treeName,
        'activity': activity,
        'occurredAt': occurredAt?.toIso8601String(),
        'notes': notes,
        'heightCm': heightCm,
        'diameterCm': diameterCm,
        'lastHeightCm': lastHeightCm,
        'lastDiameterCm': lastDiameterCm,
        'condition': condition,
        'hasFlower': hasFlower,
        'hasFruit': hasFruit,
        'inputName': inputName,
        'inputDose': inputDose,
        'lat': lat,
        'lng': lng,
        'photos': [for (final p in photos) p.toJson()],
        'attempts': attempts,
        'nextAttemptAt': nextAttemptAt?.toIso8601String(),
        'lastError': lastError,
        'sentAt': sentAt?.toIso8601String(),
      };

  static LocalReport fromJson(Json j) {
    double? d(Object? v) => v is num ? v.toDouble() : null;
    DateTime? t(Object? v) => v is String ? DateTime.tryParse(v) : null;
    final r = LocalReport(clientId: '${j['clientId']}', createdAt: t(j['createdAt']) ?? DateTime.now())
      ..state = LocalState.values.firstWhere((s) => s.name == j['state'], orElse: () => LocalState.draft)
      ..step = j['step'] is int ? j['step'] : 0
      ..serverId = j['serverId'] as String?
      ..reviewNote = j['reviewNote'] as String?
      ..taskId = j['taskId'] as String?
      ..taskTitle = j['taskTitle'] as String?
      ..taskDone = j['taskDone'] == true
      ..reportSent = j['reportSent'] == true
      ..investmentId = '${j['investmentId'] ?? ''}'
      ..investmentName = '${j['investmentName'] ?? ''}'
      ..treeId = j['treeId'] as String?
      ..treeName = '${j['treeName'] ?? ''}'
      ..activity = '${j['activity'] ?? ''}'
      ..occurredAt = t(j['occurredAt'])
      ..notes = '${j['notes'] ?? ''}'
      ..heightCm = d(j['heightCm'])
      ..diameterCm = d(j['diameterCm'])
      ..lastHeightCm = d(j['lastHeightCm'])
      ..lastDiameterCm = d(j['lastDiameterCm'])
      ..condition = j['condition'] as String?
      ..hasFlower = j['hasFlower'] == true
      ..hasFruit = j['hasFruit'] == true
      ..inputName = '${j['inputName'] ?? ''}'
      ..inputDose = '${j['inputDose'] ?? ''}'
      ..lat = d(j['lat'])
      ..lng = d(j['lng'])
      ..photos = listOf(j['photos'], LocalPhoto.fromJson)
      ..attempts = j['attempts'] is int ? j['attempts'] : 0
      ..nextAttemptAt = t(j['nextAttemptAt'])
      ..lastError = j['lastError'] as String?
      ..sentAt = t(j['sentAt']);
    return r;
  }

  /// Draf perbaikan dari laporan yang dikembalikan pemeriksa.
  static LocalReport revisionOf(Report s, {required String investmentName, required String treeName}) =>
      LocalReport(clientId: s.clientId.isEmpty ? newClientId() : s.clientId, createdAt: DateTime.now())
        ..serverId = s.id
        ..reviewNote = s.reviewNote
        ..step = 2
        ..investmentId = s.investmentId
        ..investmentName = investmentName
        ..treeId = s.treeId
        ..treeName = treeName
        ..activity = s.activity
        ..occurredAt = s.occurredAt
        ..notes = s.notes
        ..heightCm = s.heightCm
        ..diameterCm = s.diameterCm
        ..condition = s.condition
        ..hasFlower = s.hasFlower
        ..hasFruit = s.hasFruit
        ..inputName = s.inputName ?? ''
        ..inputDose = s.inputDose ?? ''
        ..lat = s.lat
        ..lng = s.lng
        ..photos = [for (final p in s.photos) LocalPhoto(uploadId: p.id, url: p.url)];

  Json toBody() => {
        'clientId': clientId,
        'investmentId': investmentId,
        if (treeId != null) 'treeId': treeId,
        'activity': activity,
        'occurredAt': (occurredAt ?? createdAt).toUtc().toIso8601String(),
        'notes': notes.trim(),
        if (heightCm != null) 'heightCm': heightCm,
        if (diameterCm != null) 'diameterCm': diameterCm,
        if (condition != null) 'condition': condition,
        'hasFlower': hasFlower,
        'hasFruit': hasFruit,
        if (inputName.trim().isNotEmpty) 'inputName': inputName.trim(),
        if (inputDose.trim().isNotEmpty) 'inputDose': inputDose.trim(),
        if (lat != null && lng != null) ...{'lat': lat, 'lng': lng},
        'photoIds': [for (final p in photos) if (p.uploadId != null) p.uploadId],
      };
}

/// Jeda sebelum mencoba lagi: 5 dtk, 10, 20, ... paling lama 15 menit bila server bermasalah.
/// Tanpa sinyal paling lama 30 detik: percobaannya tidak membebani server, dan petani yang baru
/// mendapat sinyal tidak perlu menunggu lama.
Duration backoffFor(int attempts, {bool noSignal = false}) {
  final secs = 5 * pow(2, (attempts - 1).clamp(0, 10)).toInt();
  return Duration(seconds: min(secs, noSignal ? 30 : 900));
}

/// Antrean laporan di perangkat, terpisah per akun.
///
/// - Setiap perubahan langsung ditulis ke berkas `laporan_<idPengguna>.json`.
/// - Foto disalin ke penyimpanan aplikasi dan baru dihapus setelah laporan terkirim.
/// - Pengiriman idempoten: clientId sama, dan foto yang sudah terunggah tidak diunggah lagi.
/// - Keluar atau ganti akun menghentikan pengiriman; berkas akun lama tidak disentuh.
class ReportQueue extends ChangeNotifier {
  ReportQueue({
    required this.api,
    required this.store,
    DateTime Function()? now,
    this.autoSchedule = true,
  }) : _now = now ?? DateTime.now;

  final ApiClient api;
  final LocalStore store;
  final DateTime Function() _now;
  final bool autoSchedule;

  String? _account;
  int _gen = 0;
  int? _syncingGen;
  List<LocalReport> _items = [];
  Future<void> _writes = Future.value();
  Timer? _timer;
  Future<void>? _running;
  bool _disposed = false;

  /// Benar bila pengiriman berhenti karena pengguna harus masuk lagi.
  bool needsLogin = false;

  String? get account => _account;
  bool get syncing => _syncingGen == _gen;
  List<LocalReport> get items => List.unmodifiable(_items);
  List<LocalReport> get drafts => _items.where((r) => r.state == LocalState.draft).toList();
  List<LocalReport> get waiting => _items.where((r) => r.state == LocalState.queued).toList();
  List<LocalReport> get failed => _items.where((r) => r.state == LocalState.failed).toList();
  LocalReport? byId(String clientId) => _items.where((r) => r.clientId == clientId).firstOrNull;
  LocalReport? forTask(String taskId) =>
      _items.where((r) => r.taskId == taskId && r.state != LocalState.failed).firstOrNull;

  static String fileFor(String userId) => 'laporan_${safeName(userId)}.json';

  /// Jumlah laporan yang belum terkirim milik suatu akun, dibaca dari berkasnya.
  Future<int> waitingCountFor(String userId) async {
    if (userId == _account) return waiting.length;
    return (await _load(userId)).where((r) => r.state == LocalState.queued).length;
  }

  /// Ganti akun. `null` saat keluar. Draf akun sebelumnya tetap di berkasnya sendiri.
  Future<void> bind(String? userId) async {
    if (userId == _account) return;
    _gen++;
    final gen = _gen;
    _timer?.cancel();
    final pending = _writes;
    _account = userId;
    _items = [];
    needsLogin = false;
    await pending;
    if (userId != null) {
      final loaded = await _load(userId);
      if (gen != _gen) return;
      _items = loaded;
      await _cleanUp(userId);
    }
    if (gen != _gen) return;
    _notify();
    // Aplikasi baru dibuka atau akun baru masuk: langsung coba kirim, tanpa menunggu jeda.
    if (userId != null) unawaited(syncNow(force: true));
  }

  Future<List<LocalReport>> _load(String userId) async {
    final raw = await store.read(fileFor(userId));
    if (raw == null) return [];
    try {
      final j = jsonDecode(raw);
      return listOf(j is Map ? j['items'] : null, LocalReport.fromJson);
    } catch (_) {
      // Berkas rusak: simpan salinannya, jangan sampai aplikasi tidak bisa dibuka.
      await store.write('${fileFor(userId)}.rusak', raw);
      return [];
    }
  }

  /// Buang catatan "terkirim" yang sudah lama dan foto yang tidak dipakai lagi.
  Future<void> _cleanUp(String userId) async {
    final limit = _now().subtract(const Duration(days: 3));
    final before = _items.length;
    _items.removeWhere((r) => r.state == LocalState.sent && (r.sentAt ?? r.createdAt).isBefore(limit));
    final used = {for (final r in _items) for (final p in r.photos) if (p.blob != null) p.blob};
    for (final b in await store.listBlobs(userId)) {
      if (!used.contains(b)) await store.deleteBlob(b);
    }
    if (_items.length != before) await _persist();
  }

  Future<void> _persist() {
    final acct = _account;
    if (acct == null) return _writes;
    final text = jsonEncode({'items': [for (final r in _items) r.toJson()]});
    return _writes = _writes.then((_) => store.write(fileFor(acct), text)).catchError((_) {});
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Simpan draf (baru atau perubahan). Aman dipanggil berkali-kali.
  Future<void> save(LocalReport r) async {
    if (_account == null) return;
    if (!_items.contains(r)) _items.insert(0, r);
    await _persist();
    _notify();
  }

  Future<LocalPhoto> addPhoto(LocalReport r, Uint8List bytes, {String ext = 'jpg'}) async {
    final acct = _account;
    if (acct == null) throw StateError('Belum masuk');
    final name = await store.putBlob(acct, bytes, ext);
    final p = LocalPhoto(blob: name);
    r.photos.add(p);
    await save(r);
    return p;
  }

  Future<void> removePhoto(LocalReport r, LocalPhoto p) async {
    r.photos.remove(p);
    if (p.blob != null) await store.deleteBlob(p.blob!);
    await save(r);
  }

  Future<Uint8List?> photoBytes(LocalPhoto p) async => p.blob == null ? null : store.getBlob(p.blob!);

  /// Draf masuk antrean dan langsung dicoba kirim.
  Future<void> submit(LocalReport r) async {
    r
      ..state = LocalState.queued
      ..occurredAt ??= _now()
      ..attempts = 0
      ..nextAttemptAt = null
      ..lastError = null;
    await save(r);
    unawaited(syncNow());
  }

  /// Kembalikan laporan gagal menjadi draf supaya bisa diperbaiki.
  Future<void> reopen(LocalReport r) async {
    r
      ..state = LocalState.draft
      ..step = 2;
    await save(r);
  }

  /// Hapus dari daftar. Foto belum dihapus supaya bisa diurungkan; lihat [restore] dan [purge].
  Future<void> remove(LocalReport r) async {
    _items.remove(r);
    await _persist();
    _notify();
  }

  Future<void> restore(LocalReport r) => save(r);

  Future<void> purge(LocalReport r) async {
    if (_items.contains(r)) return;
    for (final p in r.photos) {
      if (p.blob != null) await store.deleteBlob(p.blob!);
    }
  }

  /// Kirim semua yang menunggu. [force] mengabaikan jeda coba-lagi.
  /// Bila pengiriman sedang berjalan, menunggu sampai selesai lalu memeriksa sekali lagi,
  /// supaya permintaan baru (misalnya sinyal baru kembali) tidak terlewat.
  Future<void> syncNow({bool force = false}) {
    final acct = _account;
    final gen = _gen;
    if (acct == null) return Future.value();
    final running = _running;
    if (_syncingGen == gen && running != null) {
      return running.then((_) => gen == _gen ? syncNow(force: force) : null);
    }
    return _running = _sync(acct, gen, force);
  }

  Future<void> _sync(String acct, int gen, bool force) async {
    _syncingGen = gen;
    _timer?.cancel();
    needsLogin = false;
    _notify();
    try {
      for (final r in waiting) {
        if (gen != _gen) return;
        final due = r.nextAttemptAt;
        if (!force && due != null && due.isAfter(_now())) continue;
        final goOn = await _sendOne(r, acct, gen);
        if (!goOn) break;
      }
    } finally {
      if (_syncingGen == gen) {
        _syncingGen = null;
        _running = null;
      }
      if (gen == _gen) {
        _schedule();
        _notify();
      }
    }
  }

  /// Mengembalikan false bila sisa antrean sebaiknya menunggu (tanpa sinyal, sesi habis, akun berganti).
  Future<bool> _sendOne(LocalReport r, String acct, int gen) async {
    bool stale() => gen != _gen;
    try {
      if (!r.reportSent) {
        for (final p in r.photos) {
          if (p.uploadId != null) continue;
          final bytes = p.blob == null ? null : await store.getBlob(p.blob!);
          if (stale()) return false;
          if (bytes == null) continue; // berkas hilang dari perangkat, kirim sisanya
          final id = await api.upload(bytes, p.blob!, public: true, asUser: acct);
          if (stale()) return false;
          p.uploadId = id;
          await _persist(); // kemajuan sebagian tersimpan: foto ini tidak diunggah lagi
        }
        if (stale()) return false;
        try {
          if (r.serverId != null) {
            await api.patch('/reports/${r.serverId}', body: r.toBody(), asUser: acct);
          } else {
            await api.post('/reports', body: r.toBody(), asUser: acct);
          }
        } on ApiException catch (e) {
          // Perbaikan yang sudah diterima sebelumnya (jawaban hilang di jalan) ditolak
          // server karena statusnya bukan lagi "perlu diperbaiki": itu berarti sudah terkirim.
          if (!(r.serverId != null && e.code == 'INVALID_STATE')) rethrow;
        }
        if (stale()) return false;
        r.reportSent = true;
        await _persist();
      }
      if (r.taskId != null && !r.taskDone) {
        try {
          await api.post('/tasks/${r.taskId}/done', asUser: acct);
        } on ApiException catch (e) {
          if (e.isRetryable || e.isSessionExpired || e.isAccountChanged || e.status == 401) rethrow;
          // Tugas sudah ditandai selesai atau sudah tidak ada: tidak perlu diulang.
        }
        if (stale()) return false;
        r.taskDone = true;
      }
      r
        ..state = LocalState.sent
        ..sentAt = _now()
        ..lastError = null
        ..nextAttemptAt = null;
      for (final p in r.photos) {
        if (p.blob != null) await store.deleteBlob(p.blob!);
        p.blob = null;
      }
      await _persist();
      _notify();
      return true;
    } on ApiException catch (e) {
      if (stale() || e.isAccountChanged) return false;
      if (e.isSessionExpired || e.status == 401) {
        needsLogin = true; // laporan tetap di antrean, tidak dihitung sebagai percobaan gagal
        return false;
      }
      if (e.isRetryable) {
        r.attempts++;
        r.nextAttemptAt = _now().add(backoffFor(r.attempts, noSignal: e.isNetwork));
        r.lastError = e.isNetwork ? null : e.message;
        await _persist();
        _notify();
        return !e.isNetwork;
      }
      r
        ..state = LocalState.failed
        ..lastError = e.message;
      await _persist();
      _notify();
      return true;
    } catch (_) {
      // Kesalahan di perangkat (misalnya penyimpanan): laporan tetap di antrean, dicoba lagi nanti.
      if (stale()) return false;
      r.attempts++;
      r.nextAttemptAt = _now().add(backoffFor(r.attempts));
      await _persist();
      _notify();
      return false;
    }
  }

  void _schedule() {
    _timer?.cancel();
    if (!autoSchedule || _disposed || needsLogin) return;
    DateTime? next;
    for (final r in waiting) {
      final t = r.nextAttemptAt ?? _now();
      if (next == null || t.isBefore(next)) next = t;
    }
    if (next == null) return;
    var wait = next.difference(_now());
    if (wait < const Duration(seconds: 1)) wait = const Duration(seconds: 1);
    _timer = Timer(wait, () => syncNow());
  }

  /// Menunggu semua tulisan ke berkas selesai (dipakai di uji dan saat keluar).
  Future<void> flush() => _writes;

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
