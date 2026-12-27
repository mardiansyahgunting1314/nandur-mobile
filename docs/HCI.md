# Prinsip HCI: di mana diterapkan dan uji yang menjaganya

Tabel pendek untuk demo. Kolom terakhir jujur soal apa yang baru bisa dipastikan dengan
mencoba bersama petani sungguhan.

| Prinsip | Di mana | Uji otomatis | Masih perlu uji dengan pengguna |
| --- | --- | --- | --- |
| Satu tindakan utama per layar | `AppPage` (`lib/ui/widgets.dart`): satu tombol utama di bawah | `dari tugas sampai terkirim paling banyak 6 ketukan` | Apakah tombolnya langsung ditemukan |
| Satu pertanyaan per langkah | `lib/screens/report_flow.dart`, 5 langkah dengan penanda kemajuan | `satu pertanyaan per langkah, dan draf selamat...` | Apakah urutan dan kata-katanya dipahami petani |
| Sedikit pilihan (paling banyak 3 tab) | `lib/screens/shell.dart` | `layar lebar memakai navigasi samping...` | - |
| Status sistem selalu terlihat | Kata antrean di Tugas dan "Laporan saya" (`farmer.dart`), `report_queue.dart` | `tanpa sinyal: tersimpan di HP dengan kata yang jelas...` | Apakah "menunggu sinyal" dimengerti |
| Mencegah dan memaafkan salah | Nilai janggal ditanya ulang; hapus draf bisa diurungkan; kembali tidak membuang isian | `nilai janggal ditanyakan ulang`, `hapus draf bisa diurungkan` | Batas "janggal" per jenis pohon |
| Tidak kehilangan pekerjaan | Draf dan foto disimpan tiap langkah, per akun | `draf dan antrean bertahan setelah aplikasi dimatikan`, `sesi habis: laporan tidak hilang`, `per akun: ...` | HP murah dengan penyimpanan hampir penuh |
| Bahasa pengguna | `lib/core/labels.dart`: tidak ada bahasa Inggris atau kode status | sebagian (teks layar utama di `app_test.dart`) | Istilah daerah, tingkat baca |
| Izin saat dipakai, ada jalan lain bila ditolak | `lib/core/device.dart`, langkah foto | `lokasi ditolak: laporan tetap bisa dikirim` | Dialog izin di HP sungguhan |
| Terbaca dan terjangkau | Huruf sampai 200%, sasaran sentuh minimal 48, kontras | `huruf 200% di layar 360 px` (dua uji) dengan pedoman aksesibilitas Flutter | Terbaca di bawah terik matahari, jari basah atau bersarung |
| Pembaca layar | Label untuk logo, Lingkar Tahun, ilustrasi | `logo dan cincin punya label untuk pembaca layar` | TalkBack dari awal sampai akhir |
| Jujur soal uang dan risiko | Harga dari server, "Simulasi, tidak ada uang yang berpindah", peringatan hasil tidak dijamin (`investor.dart`) | `real_api_test.dart` (harga dari server) | Apakah penanam benar-benar membaca peringatannya |
| Tidak menahan pengguna | Layar pembuka paling lama sekitar 1 detik, tidak menunggu jaringan, hormat "kurangi gerak" | `tanpa sinyal: tetap masuk...`, `gerak dikurangi...` | - |
| Konsisten di layar lebar | Navigasi samping dari 720 px, isi paling lebar 720 | `layar lebar memakai navigasi samping dan isi paling lebar 720` | iPad sungguhan (iOS belum diverifikasi) |
| Terbaca di balik kaca | `lib/ui/glass.dart`: teks kecil selalu di atas kaca, tidak langsung di atas gambar; kontras tinggi membuat kaca padat | `kontras terburuk: teks redup di kaca tipis...`, `kontras tinggi: kaca menjadi padat...`, dan `expectTextContrast` (`test/support/contrast.dart`) yang menghitung terhadap warna latar terburuk di setiap layar yang diuji | Terbaca di bawah terik matahari di HP murah |
| Akun bisa dipulihkan sendiri | Lupa kata sandi 3 langkah, kode bisa ditempel, kirim ulang setelah 60 detik (`auth.dart`) | `lupa kata sandi tiga langkah...`, `email tidak terdaftar mendapat jawaban yang sama...` | Apakah petani menemukan kodenya di email |
| Syarat terlihat sebelum salah | Syarat kata sandi tercentang saat terpenuhi | `daftar dua langkah...` | - |
| Data yang benar lebih mudah daripada yang salah | Tugas mengukur selalu memilih satu pohon contoh (`report_flow.dart`) | `tugas mengukur dicatat untuk satu pohon contoh...` | Apakah petani paham "pohon contoh" |
| Bantuan saat macet | Akun > Debug di build demo, "Salin info debug" tanpa rahasia (`more.dart`) | `versi, server, tes sambungan...`, `hanya di build demo` | - |

Belum pernah diuji dengan petani. Angka seperti "6 ketukan" mengukur usaha, bukan kemudahan:
hanya pengamatan langsung yang bisa memastikan alurnya benar-benar mudah.
