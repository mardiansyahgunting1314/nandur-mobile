// Semua kata yang dilihat pengguna untuk kode dari server. Kode yang tidak
// dikenal tidak pernah ditampilkan mentah.

const activities = ['PENANAMAN', 'PEMUPUKAN', 'PERAWATAN', 'PENGENDALIAN_HAMA', 'PENGUKURAN', 'PANEN'];

String activityLabel(String a) => const {
      'PENANAMAN': 'Menanam',
      'PEMUPUKAN': 'Memupuk',
      'PERAWATAN': 'Merawat',
      'PENGENDALIAN_HAMA': 'Atasi hama',
      'PENGUKURAN': 'Mengukur',
      'PANEN': 'Memanen',
    }[a] ??
    'Kegiatan lain';

String activityNoun(String a) => const {
      'PENANAMAN': 'Penanaman',
      'PEMUPUKAN': 'Pemupukan',
      'PERAWATAN': 'Perawatan',
      'PENGENDALIAN_HAMA': 'Pengendalian hama',
      'PENGUKURAN': 'Pengukuran',
      'PANEN': 'Panen',
    }[a] ??
    'Kegiatan lain';

String conditionLabel(String? c) => const {'BAIK': 'Baik', 'CUKUP': 'Cukup', 'BURUK': 'Buruk'}[c] ?? 'Belum diisi';

String reportStatusLabel(String s) => const {
      'SUBMITTED': 'Terkirim, menunggu diperiksa',
      'APPROVED': 'Disetujui',
      'NEEDS_REVISION': 'Perlu diperbaiki',
    }[s] ??
    'Sedang diproses';

String roleLabel(String r) =>
    const {'INVESTOR': 'Penanam', 'FARMER': 'Cultivator Online', 'BUYER': 'Pembeli', 'ADMIN': 'Pengelola'}[r] ?? 'Pengguna';

String treeStatusLabel(String s) => const {
      'PLANNED': 'Belum ditanam',
      'ALIVE': 'Hidup',
      'SICK': 'Sakit',
      'DEAD': 'Mati',
      'HARVESTED': 'Sudah dipanen',
    }[s] ??
    'Belum diketahui';

String investmentStatusLabel(String s) => const {
      'PENDING_PAYMENT': 'Menunggu pembayaran',
      'FUNDED': 'Menunggu ditanam',
      'PLANTING': 'Sedang ditanam',
      'GROWING': 'Sedang tumbuh',
      'HARVESTED': 'Sudah dipanen',
      'COMPLETED': 'Selesai',
      'CANCELLED': 'Dibatalkan',
    }[s] ??
    'Sedang diproses';

/// Kalimat penjelas di bawah cincin.
String investmentStageHint(String s) => const {
      'PENDING_PAYMENT': 'Selesaikan pembayaran supaya Cultivator Online bisa mulai.',
      'FUNDED': 'Dana sudah masuk. Berikutnya Cultivator Online menanam.',
      'PLANTING': 'Cultivator Online sedang menanam pohon Anda.',
      'GROWING': 'Dana dan tanam selesai. Berikutnya panen.',
      'HARVESTED': 'Panen selesai. Berikutnya hasil dijual dan dibagi.',
      'COMPLETED': 'Semua tahap selesai, hasil sudah dibagikan.',
      'CANCELLED': 'Pesanan ini dibatalkan.',
    }[s] ??
    '';

String productTypeLabel(String s) => const {'BUAH': 'Buah', 'KAYU': 'Kayu', 'LAIN': 'Hasil lain'}[s] ?? 'Hasil lain';

String orderStatusLabel(String s) => const {
      'PENDING': 'Menunggu penjual',
      'CONFIRMED': 'Diterima penjual',
      'SHIPPED': 'Sedang dikirim',
      'COMPLETED': 'Selesai',
      'CANCELLED': 'Dibatalkan',
    }[s] ??
    'Sedang diproses';

String fertilizerPlanLabel(String s) => const {'HEMAT': 'Hemat', 'STANDAR': 'Standar', 'INTENSIF': 'Intensif'}[s] ?? 'Standar';
String carePlanLabel(String s) => const {'DASAR': 'Dasar', 'LENGKAP': 'Lengkap'}[s] ?? 'Dasar';
String harvestMethodLabel(String s) => const {'SEKALIGUS': 'Sekaligus', 'BERTAHAP': 'Bertahap'}[s] ?? 'Sekaligus';

// ---------- Angka dan tanggal ----------

String _group(int n) {
  final s = n.abs().toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}

/// Rp1.250.000
String rupiah(int n) => '${n < 0 ? '-' : ''}Rp${_group(n)}';

/// 8,2 atau 325 (koma desimal, tanpa nol di belakang).
String num1(double v) {
  final r = (v * 10).round() / 10;
  if (r == r.roundToDouble()) return _group(r.round());
  return '${_group(r.truncate())},${((r - r.truncate()).abs() * 10).round()}';
}

/// Menerima "8,2" maupun "8.2".
double? parseNum(String s) {
  final t = s.trim().replaceAll(',', '.');
  if (t.isEmpty) return null;
  return double.tryParse(t);
}

const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

String dateLabel(DateTime? d) => d == null ? '-' : '${d.day} ${_months[d.month - 1]} ${d.year}';

int _dayDiff(DateTime a, DateTime b) =>
    DateTime(a.year, a.month, a.day).difference(DateTime(b.year, b.month, b.day)).inDays;

/// "hari ini", "kemarin", "3 hari lalu", atau tanggal.
String agoLabel(DateTime? d, [DateTime? now]) {
  if (d == null) return '';
  final n = _dayDiff(now ?? DateTime.now(), d);
  if (n <= 0) return 'hari ini';
  if (n == 1) return 'kemarin';
  if (n < 30) return '$n hari lalu';
  return dateLabel(d);
}

/// Tenggat tugas: (kata, terlambat?)
(String, bool) dueLabel(DateTime? d, [DateTime? now]) {
  if (d == null) return ('Tanpa tenggat', false);
  final n = _dayDiff(d, now ?? DateTime.now());
  if (n < 0) return ('Terlambat', true);
  if (n == 0) return ('Hari ini', false);
  if (n == 1) return ('Besok', false);
  if (n < 7) return ('$n hari lagi', false);
  return (dateLabel(d), false);
}

String landStatusLabel(String s) => const {
      'DRAFT': 'Belum diajukan',
      'SUBMITTED': 'Sedang diperiksa',
      'VERIFIED': 'Disetujui',
      'REJECTED': 'Perlu diperbaiki',
    }[s] ??
    'Belum diajukan';

String verificationLabel(String s) => const {
      'PENDING': 'Sedang diperiksa',
      'VERIFIED': 'Sudah terverifikasi',
      'REJECTED': 'Perlu diperbaiki',
    }[s] ??
    'Belum diajukan';

String demandTypeLabel(String s) => s == 'REGULAR' ? 'Rutin' : 'Sekali beli';
String demandStatusLabel(String s) => s == 'OPEN' ? 'Masih dicari' : 'Sudah ditutup';

const careCategories = ['PUPUK', 'SUPLEMEN', 'HERBISIDA', 'PESTISIDA', 'FUNGISIDA', 'PERAWATAN'];
String careCategoryLabel(String s) => const {
      'PUPUK': 'Pupuk',
      'SUPLEMEN': 'Suplemen',
      'HERBISIDA': 'Obat gulma',
      'PESTISIDA': 'Obat hama',
      'FUNGISIDA': 'Obat jamur',
      'PERAWATAN': 'Perawatan',
    }[s] ??
    'Lainnya';

const soilTypes = ['Lempung', 'Lempung berpasir', 'Liat', 'Berpasir', 'Gambut', 'Vulkanik'];
