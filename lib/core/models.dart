// Objek dari docs/KONTRAK-API.md. Pembacaan dibuat tahan terhadap kolom kosong.
typedef Json = Map<String, dynamic>;

String _s(Object? v, [String d = '']) => v is String ? v : (v == null ? d : '$v');
String? _sn(Object? v) => v is String && v.isNotEmpty ? v : null;
int _i(Object? v) => v is num ? v.round() : (v is String ? int.tryParse(v) ?? 0 : 0);
double? _dn(Object? v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) : null);
double _d(Object? v) => _dn(v) ?? 0;
bool _b(Object? v) => v == true;
DateTime? _dt(Object? v) => v is String ? DateTime.tryParse(v)?.toLocal() : null;
Json _m(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<String> _ls(Object? v) => v is List ? [for (final e in v) '$e'] : const [];
List<T> listOf<T>(Object? v, T Function(Json) f) => v is List ? [for (final e in v) if (e is Map) f(_m(e))] : <T>[];

class User {
  User(this.json);
  final Json json;
  String get id => _s(json['id']);
  String get name => _s(json['name']);
  String get email => _s(json['email']);
  String get phone => _s(json['phone']);
  String get role => _s(json['role']);
  bool get demo => json['demo'] == true;

  /// UNSUBMITTED | PENDING | VERIFIED | REJECTED (hanya berarti untuk petani).
  String get verificationStatus => _s(json['verificationStatus'], 'UNSUBMITTED');
}

class Species {
  Species(Json j)
      : slug = _s(j['slug']),
        name = _s(j['name']),
        latinName = _s(j['latinName']),
        category = _s(j['category']),
        description = _s(j['description']),
        harvestYearsMin = _i(j['harvestYearsMin']),
        harvestYearsMax = _i(j['harvestYearsMax']),
        yieldPerTree = _s(j['yieldPerTree']),
        risks = _ls(j['risks']),
        imageUrl = _sn(j['imageUrl']);
  final String slug, name, latinName, category, description, yieldPerTree;
  final int harvestYearsMin, harvestYearsMax;
  final List<String> risks;
  final String? imageUrl;
}

class Land {
  Land(Json j)
      : id = _s(j['id']),
        name = _s(j['name']),
        province = _s(j['province']),
        regency = _s(j['regency']),
        district = _s(j['district']),
        areaHa = _d(j['areaHa']),
        elevationM = _i(j['elevationM']),
        status = _s(j['status']),
        address = _s(j['address']),
        soilType = _s(j['soilType']),
        lat = _dn(j['lat']),
        lng = _dn(j['lng']),
        rejectionReason = _sn(j['rejectionReason']);
  final String id, name, province, regency, district, status, address, soilType;
  final double? lat, lng;
  final String? rejectionReason;
  final double areaHa;
  final int elevationM;
  String get place => [regency, province].where((e) => e.isNotEmpty).join(', ');

  /// Belum diajukan atau ditolak: masih bisa diperbaiki pemiliknya.
  bool get editable => status == 'DRAFT' || status == 'REJECTED';
}

class Package {
  Package(Json j)
      : id = _s(j['id']),
        title = _s(j['title']),
        status = _s(j['status']),
        species = Species(_m(j['species'])),
        land = Land(_m(j['land'])),
        farmerName = _s(_m(j['farmer'])['name']),
        pricePerTree = _i(j['pricePerTree']),
        totalSlots = _i(j['totalSlots']),
        availableSlots = _i(j['availableSlots']),
        minTrees = _i(j['minTrees']) < 1 ? 1 : _i(j['minTrees']),
        durationMonths = _i(j['durationMonths']),
        spacingOptions = _ls(j['spacingOptions']),
        shareInvestorPct = _i(j['shareInvestorPct']),
        description = _s(j['description']);
  final String id, title, status, farmerName, description;
  final Species species;
  final Land land;
  final int pricePerTree, totalSlots, availableSlots, minTrees, durationMonths, shareInvestorPct;
  final List<String> spacingOptions;

  /// "Durian di Lereng Timur". Nama lahan yang sudah menyebut jenisnya tidak diulang.
  String get displayName {
    final sp = species.name, ln = land.name;
    if (sp.isEmpty) return title.isEmpty ? 'Kebun' : title;
    if (ln.isEmpty) return sp;
    return ln.toLowerCase().contains(sp.toLowerCase()) ? ln : '$sp di $ln';
  }
}

class Quote {
  Quote(Json j)
      : treeCount = _i(j['treeCount']),
        unitPrice = _i(j['unitPrice']),
        subtotal = _i(j['subtotal']),
        managementFee = _i(j['managementFee']),
        total = _i(j['total']),
        projectionLow = _i(j['projectionLow']),
        projectionHigh = _i(j['projectionHigh']),
        disclaimer = _s(j['disclaimer']);
  final int treeCount, unitPrice, subtotal, managementFee, total, projectionLow, projectionHigh;
  final String disclaimer;
}

class Investment {
  Investment(Json j)
      : id = _s(j['id']),
        code = _s(j['code']),
        package = Package(_m(j['package'])),
        treeCount = _i(j['treeCount']),
        total = _i(j['total']),
        status = _s(j['status']),
        shareInvestorPct = _i(j['shareInvestorPct']),
        escrowBalance = _i(j['escrowBalance']),
        progressPct = _i(j['progressPct']).clamp(0, 100),
        plantedAt = _dt(j['plantedAt']);
  final String id, code, status;
  final Package package;
  final int treeCount, total, shareInvestorPct, escrowBalance, progressPct;
  final DateTime? plantedAt;

  String get displayName => package.displayName;

  /// "Durian, 8 pohon"
  String get shortName => '${package.species.name.isEmpty ? 'Pohon' : package.species.name}, $treeCount pohon';
}

class Tree {
  Tree(Json j)
      : id = _s(j['id']),
        code = _s(j['code']),
        investmentId = _s(j['investmentId']),
        speciesName = _s(j['speciesName']),
        status = _s(j['status']),
        lat = _dn(j['lat']),
        lng = _dn(j['lng']),
        latestHeightCm = _dn(j['latestHeightCm']),
        latestDiameterCm = _dn(j['latestDiameterCm']),
        latestPhotoUrl = _sn(j['latestPhotoUrl']),
        reports = listOf(j['reports'], Report.new);
  final String id, code, investmentId, speciesName, status;
  final double? lat, lng, latestHeightCm, latestDiameterCm;
  final String? latestPhotoUrl;
  final List<Report> reports;

  /// Nomor urut dari kode NDR-XXXXXX-004 -> 4.
  int get number => int.tryParse(code.split('-').last) ?? 0;

  /// "Sengon nomor 4": mudah dikenali tanpa menghafal kode.
  String get displayName {
    final sp = speciesName.isEmpty ? 'Pohon' : speciesName;
    return number > 0 ? '$sp nomor $number' : sp;
  }
}

class ReportPhoto {
  ReportPhoto(this.id, this.url);
  final String id, url;
}

class Report {
  Report(Json j)
      : id = _s(j['id']),
        clientId = _s(j['clientId']),
        investmentId = _s(j['investmentId']),
        treeId = _sn(j['treeId']),
        farmerName = _s(_m(j['farmer'])['name']),
        activity = _s(j['activity']),
        occurredAt = _dt(j['occurredAt']),
        notes = _s(j['notes']),
        heightCm = _dn(j['heightCm']),
        diameterCm = _dn(j['diameterCm']),
        condition = _sn(j['condition']),
        hasFlower = _b(j['hasFlower']),
        hasFruit = _b(j['hasFruit']),
        inputName = _sn(j['inputName']),
        inputDose = _sn(j['inputDose']),
        lat = _dn(j['lat']),
        lng = _dn(j['lng']),
        photos = listOf(j['photos'], (p) => ReportPhoto(_s(p['id']), _s(p['url']))),
        status = _s(j['status']),
        reviewNote = _sn(j['reviewNote']),
        recommendation = _sn(j['recommendation']),
        createdAt = _dt(j['createdAt']);
  final String id, clientId, investmentId, farmerName, activity, notes, status;
  final String? treeId, condition, inputName, inputDose, reviewNote, recommendation;
  final DateTime? occurredAt, createdAt;
  final double? heightCm, diameterCm, lat, lng;
  final bool hasFlower, hasFruit;
  final List<ReportPhoto> photos;
}

class FarmTask {
  FarmTask(Json j)
      : id = _s(j['id']),
        investmentId = _s(j['investmentId']),
        investmentCode = _s(j['investmentCode']),
        title = _s(j['title']),
        activity = _s(j['activity']),
        instructions = _s(j['instructions']),
        dueDate = _dt(j['dueDate']),
        status = _s(j['status']);
  final String id, investmentId, investmentCode, title, activity, instructions, status;
  final DateTime? dueDate;
}

class Harvest {
  Harvest(Json j)
      : id = _s(j['id']),
        packageId = _s(j['packageId']),
        packageTitle = _s(j['packageTitle']),
        productType = _s(j['productType']),
        quantity = _d(j['quantity']),
        unit = _s(j['unit']),
        harvestedAt = _dt(j['harvestedAt']),
        listingId = _sn(j['listingId']);
  final String id, packageId, packageTitle, productType, unit;
  final double quantity;
  final DateTime? harvestedAt;
  final String? listingId;
}

class Listing {
  Listing(Json j)
      : id = _s(j['id']),
        title = _s(j['title']),
        productType = _s(j['productType']),
        speciesName = _s(j['speciesName']),
        availableQuantity = _d(j['availableQuantity']),
        unit = _s(j['unit']),
        pricePerUnit = _i(j['pricePerUnit']),
        province = _s(j['province']),
        regency = _s(j['regency']),
        shippingNote = _s(j['shippingNote']),
        status = _s(j['status']),
        photoUrl = _sn(j['photoUrl']);
  final String id, title, productType, speciesName, unit, province, regency, shippingNote, status;
  final double availableQuantity;
  final int pricePerUnit;
  final String? photoUrl;
  String get place => [regency, province].where((e) => e.isNotEmpty).join(', ');
}

class Order {
  Order(Json j)
      : id = _s(j['id']),
        listing = Listing(_m(j['listing'])),
        buyerName = _s(_m(j['buyer'])['name']),
        quantity = _d(j['quantity']),
        total = _i(j['total']),
        status = _s(j['status']),
        shippingAddress = _s(j['shippingAddress']),
        createdAt = _dt(j['createdAt']);
  final String id, buyerName, status, shippingAddress;
  final Listing listing;
  final double quantity;
  final int total;
  final DateTime? createdAt;
}

class Portfolio {
  Portfolio(Json j)
      : totalInvested = _i(j['totalInvested']),
        activeTrees = _i(j['activeTrees']),
        escrowBalance = _i(j['escrowBalance']);
  final int totalInvested, activeTrees, escrowBalance;
}

/// Permintaan pembeli: apa yang dicari, berapa banyak, harga harapan.
class Demand {
  Demand(Json j)
      : id = _s(j['id']),
        type = _s(j['type']),
        commodity = _s(j['commodity']),
        productType = _s(j['productType']),
        unit = _s(j['unit'], 'kg'),
        intensity = _sn(j['intensity']),
        specification = _s(j['specification']),
        status = _s(j['status'], 'OPEN'),
        buyerName = _s(j['buyerName'], _s(_m(j['buyer'])['name'])),
        volume = _d(j['volume']),
        targetPrice = _i(j['targetPrice']);
  final String id, type, commodity, productType, unit, specification, status, buyerName;
  final String? intensity;
  final double volume;
  final int targetPrice;
}

/// Satu butir panduan perawatan.
class CareItem {
  CareItem(Json j)
      : id = _s(j['id']),
        category = _s(j['category']),
        name = _s(j['name']),
        purpose = _s(j['purpose']),
        benefit = _s(j['benefit']),
        dosage = _s(j['dosage']),
        method = _s(j['method']),
        timing = _s(j['timing']),
        priceNote = _s(j['priceNote']);
  final String id, category, name, purpose, benefit, dosage, method, timing, priceNote;
}
