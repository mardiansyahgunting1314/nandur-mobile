import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'local_store.dart';

/// Berkas di folder data aplikasi. Tulis ke berkas sementara lalu ganti nama,
/// supaya berkas tidak rusak bila aplikasi dimatikan di tengah menulis.
class FileLocalStore implements LocalStore {
  FileLocalStore(this.dir);
  final Directory dir;

  File _f(String name) => File('${dir.path}/${safeName(name)}');
  Directory get _blobDir => Directory('${dir.path}/foto');

  @override
  Future<String?> read(String name) async {
    final f = _f(name);
    if (!await f.exists()) return null;
    return f.readAsString();
  }

  @override
  Future<void> write(String name, String text) async {
    await dir.create(recursive: true);
    final tmp = File('${_f(name).path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(_f(name).path);
  }

  @override
  Future<void> delete(String name) async {
    final f = _f(name);
    if (await f.exists()) await f.delete();
  }

  @override
  Future<String> putBlob(String prefix, Uint8List bytes, String ext) async {
    await _blobDir.create(recursive: true);
    final name = newBlobName(prefix, ext);
    final tmp = File('${_blobDir.path}/$name.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename('${_blobDir.path}/$name');
    return name;
  }

  @override
  Future<Uint8List?> getBlob(String name) async {
    final f = File('${_blobDir.path}/${safeName(name)}');
    if (!await f.exists()) return null;
    return f.readAsBytes();
  }

  @override
  Future<void> deleteBlob(String name) async {
    final f = File('${_blobDir.path}/${safeName(name)}');
    if (await f.exists()) await f.delete();
  }

  @override
  Future<List<String>> listBlobs(String prefix) async {
    if (!await _blobDir.exists()) return [];
    final p = '${safeName(prefix)}_';
    return [
      await for (final e in _blobDir.list())
        if (e is File && e.uri.pathSegments.last.startsWith(p) && !e.path.endsWith('.tmp'))
          e.uri.pathSegments.last,
    ];
  }
}

Future<LocalStore> openLocalStore() async {
  final base = await getApplicationSupportDirectory();
  return FileLocalStore(Directory('${base.path}/nandur'));
}
