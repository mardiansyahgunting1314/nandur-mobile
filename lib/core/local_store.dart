import 'dart:typed_data';

/// Penyimpanan di perangkat: teks kecil (JSON) dan berkas foto.
abstract class LocalStore {
  Future<String?> read(String name);
  Future<void> write(String name, String text);
  Future<void> delete(String name);
  Future<String> putBlob(String prefix, Uint8List bytes, String ext);
  Future<Uint8List?> getBlob(String name);
  Future<void> deleteBlob(String name);
  Future<List<String>> listBlobs(String prefix);
}

String safeName(String s) => s.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');

int _blobSeq = 0;
String newBlobName(String prefix, String ext) =>
    '${safeName(prefix)}_${DateTime.now().microsecondsSinceEpoch}_${_blobSeq++}.${safeName(ext)}';

/// Dipakai di web (pratinjau saja, hilang saat halaman ditutup) dan di uji.
class MemoryLocalStore implements LocalStore {
  final Map<String, String> texts = {};
  final Map<String, Uint8List> blobs = {};

  @override
  Future<String?> read(String name) async => texts[name];
  @override
  Future<void> write(String name, String text) async => texts[name] = text;
  @override
  Future<void> delete(String name) async => texts.remove(name);
  @override
  Future<String> putBlob(String prefix, Uint8List bytes, String ext) async {
    final name = newBlobName(prefix, ext);
    blobs[name] = bytes;
    return name;
  }

  @override
  Future<Uint8List?> getBlob(String name) async => blobs[name];
  @override
  Future<void> deleteBlob(String name) async => blobs.remove(name);
  @override
  Future<List<String>> listBlobs(String prefix) async =>
      blobs.keys.where((k) => k.startsWith('${safeName(prefix)}_')).toList();
}
