# NANDUR Mobile

Aplikasi Flutter untuk NANDUR (nandur = tanam): penanam membiayai pohon, petani menanam dan
melapor, pembeli membeli hasil panen. Satu kode untuk Android dan iOS.

Ini **demo**. Semua data fiktif dan pembayaran adalah simulasi: tidak ada uang yang berpindah.

| Pohon saya (penanam) | Tugas (petani) | Laporan, satu pertanyaan per langkah |
| --- | --- | --- |
| ![Pohon saya](docs/screenshots/02-pohon-saya.png) | ![Tugas](docs/screenshots/06-tugas-petani.png) | ![Laporan](docs/screenshots/07-laporan-foto.png) |

## Tanpa internet

APK rilis (`--dart-define=DEMO=true`) berjalan **sepenuhnya di HP**: tidak perlu server, Wi-Fi, atau
data seluler. Data contoh dibungkus di aplikasi, perubahan disimpan di HP, dan tetap ada setelah
aplikasi ditutup. Kode: `lib/offline/` (`backend.dart` menjawab permintaan yang sama dengan
`nandur-api`, `client.dart` menggantikan jaringan).

Karena tidak ada pengelola di HP:

- laporan petani, lahan, dan verifikasi petani langsung disetujui;
- dana titipan cair sendiri (40/30/30) begitu laporan tahapnya masuk;
- kebun dan pesanan contoh dipegang satu akun petani dan satu akun pembeli.

Batasnya: data satu HP tidak terlihat di HP lain atau di web, dan hilang bila aplikasi dihapus.
Akun > Diagnostik > **Mulai ulang data contoh** mengembalikan semuanya ke awal.

Memperbarui data contoh (dari repo `nandur-api`, tidak menyentuh data yang sedang dipakai):

```sh
rm -r ../nandur-mobile/assets/data/foto
npx tsx scripts/ekspor-awal.ts ../nandur-mobile/assets/data/awal.json ../nandur-mobile/assets/data/foto
```

## Mencoba

1. Buka aplikasi, ketuk **Coba tanpa mendaftar** (`demo@nandur.com`, kata sandi `user123`).
2. Sebagai **Penanam**: buka satu kebun di "Pohon saya". Di tab "Tanam" pilih paket, tentukan
   jumlah pohon, setujui, lalu bayar (simulasi).
3. Tab "Akun", **Ganti peran**, pilih **Petani**: buka satu tugas dan kirim laporan. Di tab
   "Kebun" catat panen lalu jual.
4. **Ganti peran** ke **Pembeli**: beli dari "Pasar". Kembali jadi Petani untuk menerima dan
   mengirim pesanan, lalu jadi Pembeli lagi untuk menyelesaikannya.

Peran Admin hanya ada di web.

## Menjalankan

Butuh Flutter 3.50.1 (stable).

```sh
flutter pub get
flutter run --dart-define=DEMO=true   # tanpa server, data di HP
flutter run                       # emulator Android, memakai http://10.0.2.2:4000/v1
flutter run -d chrome             # pratinjau web, memakai http://localhost:4000/v1
flutter run --dart-define=API_BASE_URL=https://api.contoh.id/v1
```

Alamat server:

| Build | Alamat bawaan | Aturan |
| --- | --- | --- |
| Debug, emulator Android | `http://10.0.2.2:4000/v1` | http hanya ke localhost / 10.0.2.2 |
| Debug, simulator iOS dan web | `http://localhost:4000/v1` | sama |
| Rilis biasa | wajib `--dart-define=API_BASE_URL=https://...` | https saja |
| `DEMO=true` tanpa alamat | tidak ada, data di HP | tidak memakai jaringan |
| `DEMO=true` dengan `API_BASE_URL` | alamat itu, bisa diganti di layar masuk | https, atau http hanya ke localhost, 10.0.2.2, dan Wi-Fi lokal (10.x, 172.16-31.x, 192.168.x) |

Pratinjau web hanya untuk melihat tampilan: draf laporan di web tidak disimpan ke disk.

## Uji

```sh
flutter analyze
flutter test --concurrency=4
# Alur demo lengkap ke server sungguhan (mengubah data demo server itu):
NANDUR_E2E_URL=http://127.0.0.1:4000/v1 flutter test test/real_api_test.dart
```

## APK rilis (demo)

Kunci tanda tangan tidak ada di repo. Build rilis membaca dua variabel lingkungan dan **gagal
dengan pesan jelas** bila tidak ada; tidak pernah memakai kunci debug.

```sh
export NANDUR_KEYSTORE_FILE="$HOME/nandur-keys/nandur-release.jks"   # alias: nandur
export NANDUR_KEYSTORE_PASSWORD="$(cat "$HOME/nandur-keys/password.txt")"
flutter build apk --release --dart-define=DEMO=true
# hasil: build/app/outputs/flutter-apk/app-release.apk
```

Memasang di HP: salin APK, pasang, buka, lalu ketuk **Coba tanpa mendaftar**. Tidak ada yang perlu diatur.

Rilis lewat GitHub: dorong tag `v*` (misalnya `v0.1.0`). Workflow `release.yml` membangun APK
demo, memeriksa tanda tangannya, dan melampirkannya ke GitHub Release. Isi dulu dua secret repo:

- `NANDUR_KEYSTORE_BASE64`: isi berkas `.jks` dalam base64 (`base64 -i nandur-release.jks | pbcopy`)
- `NANDUR_KEYSTORE_PASSWORD`

Jaga berkas kunci dan kata sandinya. Kalau hilang, pembaruan aplikasi tidak bisa dipasang di
atas versi lama.

## iOS: belum diverifikasi

Folder `ios/` sudah disiapkan (bundle id `id.nandur.app`, nama NANDUR, ikon, layar pembuka
#12372A, teks izin kamera, galeri, dan lokasi dalam bahasa Indonesia, ATS ketat kecuali jaringan
lokal), tetapi **belum pernah dibangun atau dijalankan** karena Xcode belum terpasang di mesin
pembuat. Anggap belum teruji. Setelah Xcode dan CocoaPods terpasang:

```sh
sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
sudo xcodebuild -runFirstLaunch
brew install cocoapods            # atau: sudo gem install cocoapods
flutter doctor                    # pastikan bagian Xcode hijau
flutter run -d ios                # simulator, memakai http://localhost:4000/v1
flutter build ipa --dart-define=API_BASE_URL=https://...   # butuh akun Apple Developer
```

Yang perlu dicek saat itu: kamera dan izin, lokasi, Keychain (token), geser-kembali di alur
laporan (draf harus tetap ada), area aman di HP berponi, dan tata letak iPad (navigasi samping).

## Versi 0.2: desain kaca dan fitur lanjutan

- **Desain kaca.** Latar "Kebun pagi" digambar `CustomPainter` (`lib/ui/glass.dart`), diam, di dalam `RepaintBoundary`. Permukaan memakai `Glass` (tipis, tebal, gelap). Buram sungguhan hanya di bilah navigasi, dialog, dan panel masuk; kartu daftar tembus pandang tanpa buram supaya ringan di HP murah. Pengaturan "kontras tinggi" membuat kaca menjadi padat, dan "kurangi gerak" mematikan animasi.
- **Masuk, Daftar (2 langkah), Lupa kata sandi (3 langkah)**, dan Akun > Ganti kata sandi (`lib/screens/auth.dart`).
- **Petani:** Kebun > Lahan saya (ajukan lahan 3 langkah; lahan yang ditolak atau belum diajukan bisa diperbaiki lalu diajukan ulang), Kebun > Permintaan pembeli, Akun > Verifikasi petani, Akun > Panduan perawatan (tetap terbaca tanpa sinyal setelah pernah dibuka).
- **Penanam:** ringkasan dana di Pohon saya, Akun > Lahan saya, Akun > Panduan perawatan.
- **Pembeli:** Pesanan > Permintaan saya (pasang dan tutup permintaan).
- **Akun > Debug** hanya di build `DEMO=true`: versi, alamat server, tes sambungan, peran, antrean laporan, 50 kejadian terakhir, dan "Salin info debug". Tidak memuat kata sandi, token, kode, atau nomor identitas.
- **Tugas mengukur** selalu dicatat untuk satu pohon contoh (laporan ukuran tanpa pohon dianggap server berlaku untuk semua pohon). Setelah terkirim, petani ditawari "Ukur pohon lain".

Semua layar fitur ada di `lib/screens/more.dart`. Tab tetap paling banyak tiga per peran.

Tangkapan layar dibuat dari widget sungguhan dengan server tiruan:

```
SHOTS_DIR=/tmp/gambar flutter test test/screenshots_test.dart
```

## Tablet

Tata letak mengikuti lebar layar: navigasi samping, kartu 2 sampai 3 kolom, dan halaman detail dua
panel. Aturannya di [desain](docs/DESAIN.md) bagian "Tablet", ujinya di `test/tablet_test.dart`.
Tangkapan layar tablet ikut dibuat oleh `test/screenshots_test.dart`.

## Belum dikerjakan

- Penandaan pohon satu per satu dengan GPS
- Riwayat bagi hasil penanam
- Server belum mengenal "10 pohon contoh": tugas mengukur dianggap selesai setelah laporan pohon contoh pertama
- Pemberitahuan (push), kompresi foto sebelum unggah, kirim di latar belakang saat aplikasi tertutup
- Build dan uji iOS (lihat di atas); uji di HP Android sungguhan bersama petani

## Susunan kode

```
lib/core/      config (aturan alamat server), api (token, satu refresh bersama), session,
               report_queue (draf dan antrean per akun), local_store, device (kamera, lokasi)
lib/offline/   data dan aturan di HP untuk build tanpa server
lib/ui/        adaptive (tata letak tablet), theme, brand (logo, Lingkar Tahun, ilustrasi pengganti foto), widgets
lib/screens/   auth, shell (tab per peran), report_flow, farmer, investor, market
test/          queue_test (antrean, idempoten, refresh, per akun), app_test (alur, 200%, aksesibilitas)
tools/ikon.py  membuat ulang ikon dan layar pembuka Android, iOS, web dari assets/logo/
```

Tanpa paket state management: `ChangeNotifier` dan `InheritedWidget`. Paket: `http`, `crypto`,
`flutter_secure_storage`, `path_provider`, `image_picker`, `geolocator`.

Keamanan dan data: token di penyimpanan aman perangkat (Keystore / Keychain); satu refresh untuk
semua permintaan bersamaan karena server mencabut sesi bila refresh token dipakai ulang; draf
dan foto disalin ke folder aplikasi per akun; tiap laporan punya `clientId` sehingga kirim ulang
tidak membuat laporan dobel; `allowBackup` dimatikan.

Huruf Bricolage Grotesque dan Plus Jakarta Sans dibundel di `assets/fonts/` dengan lisensi OFL
(teks lisensi di folder yang sama). Tidak ada huruf yang diunduh saat aplikasi berjalan.

Dokumen: [desain](docs/DESAIN.md), [kontrak API](docs/KONTRAK-API.md), [prinsip HCI dan ujinya](docs/HCI.md).
