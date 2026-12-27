import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

/// Izin ditolak. [forever] berarti harus dibuka lewat pengaturan HP.
class DeviceDenied implements Exception {
  DeviceDenied(this.message, {this.forever = false});
  final String message;
  final bool forever;
}

class PickedPhoto {
  PickedPhoto(this.bytes, this.ext);
  final Uint8List bytes;
  final String ext;
}

const maxUploadBytes = 8 * 1024 * 1024;

/// Kamera, galeri, dan lokasi. Izin diminta sistem tepat saat dipakai.
abstract class Device {
  /// macOS dan web tidak punya kamera lewat image_picker: pakai pilih berkas.
  bool get hasCamera;
  Future<PickedPhoto?> takePhoto();
  Future<PickedPhoto?> pickPhoto();
  Future<(double, double)> currentLocation();
}

class RealDevice implements Device {
  final _picker = ImagePicker();

  @override
  bool get hasCamera =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<PickedPhoto?> takePhoto() => _pick(ImageSource.camera);
  @override
  Future<PickedPhoto?> pickPhoto() => _pick(ImageSource.gallery);

  Future<PickedPhoto?> _pick(ImageSource source) async {
    final XFile? f;
    try {
      f = await _picker.pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 75);
    } on PlatformException catch (e) {
      if (e.code.contains('denied')) {
        throw DeviceDenied(
          source == ImageSource.camera
              ? 'Kamera belum diizinkan. Izinkan kamera di pengaturan HP, atau pilih foto dari galeri.'
              : 'Galeri belum diizinkan. Izinkan akses foto di pengaturan HP.',
          forever: true,
        );
      }
      throw DeviceDenied(source == ImageSource.camera
          ? 'Kamera tidak bisa dibuka. Coba pilih foto dari galeri.'
          : 'Galeri tidak bisa dibuka. Coba lagi.');
    }
    if (f == null) return null;
    final bytes = await f.readAsBytes();
    if (bytes.length > maxUploadBytes) {
      throw DeviceDenied('Foto terlalu besar (lebih dari 8 MB). Pilih foto lain.');
    }
    final n = f.name.toLowerCase();
    return PickedPhoto(bytes, n.endsWith('.png') ? 'png' : (n.endsWith('.webp') ? 'webp' : 'jpg'));
  }

  @override
  Future<(double, double)> currentLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw DeviceDenied('Lokasi di HP sedang mati. Nyalakan lokasi (GPS), lalu coba lagi.');
      }
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
      if (p == LocationPermission.deniedForever) {
        throw DeviceDenied('Lokasi belum diizinkan. Izinkan lokasi untuk NANDUR di pengaturan HP.', forever: true);
      }
      if (p == LocationPermission.denied) {
        throw DeviceDenied('Lokasi belum diizinkan. Laporan tetap bisa dikirim tanpa lokasi.');
      }
      final pos = await Geolocator.getCurrentPosition().timeout(const Duration(seconds: 12));
      return (pos.latitude, pos.longitude);
    } on DeviceDenied {
      rethrow;
    } on TimeoutException {
      throw DeviceDenied('Lokasi belum didapat. Coba lagi di tempat terbuka.');
    } catch (_) {
      throw DeviceDenied('Lokasi tidak bisa dibaca di perangkat ini.');
    }
  }
}
