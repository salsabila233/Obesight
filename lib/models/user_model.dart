import 'package:cloud_firestore/cloud_firestore.dart';

enum UserRole { user, admin }

class UserModel {
  final String id;
  final String name;
  final String email;
  final String username;
  final UserRole role;
  final String? avatarUrl;
  final String? photoPath;
  final String? title;
  final String? dob;
  final int? directAge;
  final String? gender;
  final String? phone;
  final String nik;
  final String? address;
  final String? provinsi;
  final String? provinsiId;
  final String? kabupatenKota;
  final String? kabupatenKotaId;
  final String? kecamatan;
  final String? kecamatanId;
  final String? alamatDetail;
  final String? satusehatIhsNumber;
  final String? satusehatStatus;
  final String? satusehatMessage;
  final DateTime? satusehatSyncedAt;
  final bool isBiodataComplete;
  final double bmiScore;
  final String bmiCategory;
  final String obesityRisk;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final String? joined;

  const UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.username,
    required this.role,
    this.avatarUrl,
    this.photoPath,
    this.title,
    this.dob,
    this.directAge,
    this.gender,
    this.phone,
    this.nik = '',
    this.address,
    this.provinsi,
    this.provinsiId,
    this.kabupatenKota,
    this.kabupatenKotaId,
    this.kecamatan,
    this.kecamatanId,
    this.alamatDetail,
    this.satusehatIhsNumber,
    this.satusehatStatus,
    this.satusehatMessage,
    this.satusehatSyncedAt,
    this.isBiodataComplete = false,
    this.bmiScore = 22.8,
    this.bmiCategory = 'Normal',
    this.obesityRisk = 'Rendah',
    this.createdAt,
    this.updatedAt,
    this.joined,
  });

  bool get isAdmin => role == UserRole.admin;

  /// Validasi NIK: wajib tepat 16 digit angka.
  static String? validateNik(String? value) {
    final clean = (value ?? '').trim();
    if (!RegExp(r'^\d{16}$').hasMatch(clean)) {
      return 'NIK harus 16 digit angka';
    }
    return null;
  }

  /// True jika NIK terisi valid (16 digit angka).
  bool get hasValidNik => validateNik(nik) == null;

  /// True jika NIK sudah terhubung dengan IHS Number SATUSEHAT Sandbox.
  bool get hasSatusehatLinked =>
      satusehatIhsNumber != null && satusehatIhsNumber!.trim().isNotEmpty;

  String get roleDisplayName => isAdmin ? 'Administrator' : 'Pengguna Biasa';

  String? get alamat => addressDisplay != 'Alamat belum diisi' ? addressDisplay : null;

  bool get hasStructuredAddress =>
      (provinsi != null && provinsi!.trim().isNotEmpty) &&
      (kabupatenKota != null && kabupatenKota!.trim().isNotEmpty) &&
      (kecamatan != null && kecamatan!.trim().isNotEmpty);

  String get formattedAddress {
    final detail = alamatDetail?.trim() ?? '';
    if (hasStructuredAddress) {
      final base =
          'Kec. ${kecamatan!.trim()}, ${kabupatenKota!.trim()}, ${provinsi!.trim()}';
      return detail.isNotEmpty ? '$detail, $base' : base;
    }
    final parts = <String>[];
    if (detail.isNotEmpty) {
      parts.add(detail);
    }
    if (kecamatan != null && kecamatan!.trim().isNotEmpty) {
      final k = kecamatan!.trim();
      parts.add(k.toLowerCase().startsWith('kec') ? k : 'Kec. $k');
    }
    if (kabupatenKota != null && kabupatenKota!.trim().isNotEmpty) {
      parts.add(kabupatenKota!.trim());
    }
    if (provinsi != null && provinsi!.trim().isNotEmpty) {
      parts.add(provinsi!.trim());
    }
    if (parts.isNotEmpty) {
      return parts.join(', ');
    }
    if (address != null && address!.trim().isNotEmpty) {
      return address!.trim();
    }
    return '';
  }

  String get addressDisplay {
    final detail = alamatDetail?.trim() ?? '';
    if (hasStructuredAddress) {
      final base =
          'Kec. ${kecamatan!.trim()}, ${kabupatenKota!.trim()}, ${provinsi!.trim()}';
      return detail.isNotEmpty ? '$detail, $base' : base;
    }
    final parts = <String>[];
    if (detail.isNotEmpty) {
      parts.add(detail);
    }
    if (kecamatan != null && kecamatan!.trim().isNotEmpty) {
      final k = kecamatan!.trim();
      parts.add(k.toLowerCase().startsWith('kec') ? k : 'Kec. $k');
    }
    if (kabupatenKota != null && kabupatenKota!.trim().isNotEmpty) {
      parts.add(kabupatenKota!.trim());
    }
    if (provinsi != null && provinsi!.trim().isNotEmpty) {
      parts.add(provinsi!.trim());
    }
    if (parts.isNotEmpty) {
      return parts.join(', ');
    }
    if (address != null && address!.trim().isNotEmpty) {
      return address!.trim();
    }
    return 'Alamat belum diisi';
  }

  /// Baris terstruktur alamat untuk Halaman Profil & Detail Admin
  List<Map<String, String>> get addressRows {
    final detail = alamatDetail?.trim() ?? '';
    if (hasStructuredAddress) {
      return [
        {'label': 'Provinsi', 'value': provinsi!.trim()},
        {'label': 'Kabupaten/Kota', 'value': kabupatenKota!.trim()},
        {'label': 'Kecamatan', 'value': kecamatan!.trim()},
        if (detail.isNotEmpty) {'label': 'Detail Alamat', 'value': detail},
      ];
    }
    final rows = <Map<String, String>>[];
    if (provinsi != null && provinsi!.trim().isNotEmpty) {
      rows.add({'label': 'Provinsi', 'value': provinsi!.trim()});
    }
    if (kabupatenKota != null && kabupatenKota!.trim().isNotEmpty) {
      rows.add({'label': 'Kabupaten/Kota', 'value': kabupatenKota!.trim()});
    }
    if (kecamatan != null && kecamatan!.trim().isNotEmpty) {
      rows.add({'label': 'Kecamatan', 'value': kecamatan!.trim()});
    }
    if (detail.isNotEmpty) {
      rows.add({'label': 'Detail Alamat', 'value': detail});
    }
    if (rows.isNotEmpty) return rows;
    if (address != null && address!.trim().isNotEmpty) {
      return [
        {'label': 'Alamat', 'value': address!.trim()},
      ];
    }
    return [
      {'label': 'Alamat', 'value': 'Alamat belum diisi'},
    ];
  }

  /// True jika keempat syarat wajib profil (NIK 16 digit, Tanggal Lahir, Jenis Kelamin, Nomor Telepon) telah terisi valid.
  /// Pengguna lama sebelum penambahan NIK tetap wajib melengkapi NIK saat masuk.
  bool get hasCompletedRequiredProfile {
    final validNik = hasValidNik;
    final validDob = dob != null && dob!.trim().isNotEmpty;
    final validGender = gender != null && gender!.trim().isNotEmpty;
    final validPhone = phone != null && phone!.trim().isNotEmpty;
    return validNik && validDob && validGender && validPhone;
  }

  /// Format tanggal bergabung yang rapi
  String get joinedFormatted {
    if (joined != null && joined!.trim().isNotEmpty) {
      return joined!.trim();
    }
    if (createdAt != null) {
      const months = [
        'Januari',
        'Februari',
        'Maret',
        'April',
        'Mei',
        'Juni',
        'Juli',
        'Agustus',
        'September',
        'Oktober',
        'November',
        'Desember',
      ];
      return '${createdAt!.day} ${months[createdAt!.month - 1]} ${createdAt!.year}';
    }
    return 'Belum tersedia';
  }

  /// Normalisasi tampilan jenis kelamin (misal 'L' -> 'Laki-laki', 'P' -> 'Perempuan')
  String get normalizedGender {
    if (gender == null) return '';
    final g = gender!.trim();
    final lower = g.toLowerCase();
    if (lower == 'l' || lower == 'laki-laki' || lower == 'laki' || lower == 'pria' || lower == 'male') {
      return 'Laki-laki';
    }
    if (lower == 'p' || lower == 'perempuan' || lower == 'wanita' || lower == 'female') {
      return 'Perempuan';
    }
    return g;
  }

  /// Perkiraan usia dari direct field Firestore atau dari tanggal lahir
  int? get age {
    if (directAge != null && directAge! > 0) return directAge;
    if (dob == null || dob!.trim().isEmpty) return null;
    final cleanDob = dob!.trim();

    DateTime? parsed = DateTime.tryParse(cleanDob);

    if (parsed == null) {
      // Dukung format "12 Juli 2003" atau "12 Jul 2003"
      final parts = cleanDob.split(RegExp(r'\s+'));
      if (parts.length >= 3) {
        final day = int.tryParse(parts[0]);
        final year = int.tryParse(parts[2]);
        const mNames = {
          'januari': 1, 'jan': 1, 'februari': 2, 'feb': 2, 'maret': 3, 'mar': 3,
          'april': 4, 'apr': 4, 'mei': 5, 'may': 5, 'juni': 6, 'jun': 6,
          'juli': 7, 'jul': 7, 'agustus': 8, 'ags': 8, 'aug': 8,
          'september': 9, 'sep': 9, 'oktober': 10, 'okt': 10, 'oct': 10,
          'november': 11, 'nov': 11, 'desember': 12, 'des': 12, 'dec': 12,
        };
        final m = mNames[parts[1].toLowerCase()];
        if (day != null && m != null && year != null) {
          parsed = DateTime(year, m, day);
        }
      }
    }

    if (parsed == null) {
      // Dukung format "12/07/2003" atau "12-07-2003"
      final slashMatch = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})$').firstMatch(cleanDob);
      if (slashMatch != null) {
        final day = int.tryParse(slashMatch.group(1)!);
        final month = int.tryParse(slashMatch.group(2)!);
        final year = int.tryParse(slashMatch.group(3)!);
        if (day != null && month != null && year != null && month >= 1 && month <= 12) {
          parsed = DateTime(year, month, day);
        }
      }
    }

    if (parsed != null) {
      final now = DateTime.now();
      var calculatedAge = now.year - parsed.year;
      if (now.month < parsed.month ||
          (now.month == parsed.month && now.day < parsed.day)) {
        calculatedAge--;
      }
      if (calculatedAge >= 0) return calculatedAge;
    }

    // Fallback ekstrak 4 digit tahun
    final match = RegExp(r'\b(19\d\d|20\d\d)\b').firstMatch(cleanDob);
    if (match != null) {
      final y = int.tryParse(match.group(1)!);
      if (y != null && y <= DateTime.now().year) {
        return DateTime.now().year - y;
      }
    }
    return null;
  }

  /// Gabungan jenis kelamin dan usia dengan dot (contoh: "Perempuan • 23 Tahun")
  String get genderAndAgeDotFormatted {
    final effectiveGender = normalizedGender;
    final hasGender = effectiveGender.isNotEmpty;
    final userAge = age;

    if (hasGender && userAge != null) {
      return '$effectiveGender • $userAge Tahun';
    } else if (hasGender) {
      return effectiveGender;
    } else if (userAge != null) {
      return '$userAge Tahun';
    }
    return '--';
  }

  /// Gabungan jenis kelamin dan usia (contoh: "Perempuan, 21 tahun" atau "Laki-laki")
  String get genderAndAgeFormatted {
    final effectiveGender = normalizedGender;
    final hasGender = effectiveGender.isNotEmpty;
    final userAge = age;

    if (hasGender && userAge != null) {
      return '$effectiveGender, $userAge tahun';
    } else if (hasGender) {
      return effectiveGender;
    } else if (userAge != null) {
      return '$userAge tahun';
    }
    return '--';
  }

  factory UserModel.fromMap(Map<String, dynamic> map, String id) {
    DateTime? parsedCreatedAt;
    final createdVal = map['createdAt'] ??
        map['created_at'] ??
        map['created'] ??
        map['tanggalDaftar'];
    if (createdVal is Timestamp) {
      parsedCreatedAt = createdVal.toDate();
    } else if (createdVal is String) {
      parsedCreatedAt = DateTime.tryParse(createdVal);
    } else if (createdVal is int) {
      parsedCreatedAt = DateTime.fromMillisecondsSinceEpoch(createdVal);
    }

    DateTime? parsedUpdatedAt;
    final updatedVal =
        map['updatedAt'] ?? map['updated_at'] ?? map['updated'];
    if (updatedVal is Timestamp) {
      parsedUpdatedAt = updatedVal.toDate();
    } else if (updatedVal is String) {
      parsedUpdatedAt = DateTime.tryParse(updatedVal);
    } else if (updatedVal is int) {
      parsedUpdatedAt = DateTime.fromMillisecondsSinceEpoch(updatedVal);
    }

    final rawName = (map['name'] ??
            map['displayName'] ??
            map['nama'] ??
            map['fullName'])
        ?.toString()
        .trim();
    final rawEmail = (map['email'] ??
            map['userEmail'] ??
            map['surel'])
        ?.toString()
        .trim() ??
        '';
    final name = (rawName != null && rawName.isNotEmpty)
        ? rawName
        : (rawEmail.isNotEmpty
            ? rawEmail.split('@').first
            : 'Pengguna ObeSight');

    final rawUsername = (map['username'] ?? map['userName'])
        ?.toString()
        .trim();
    final username = (rawUsername != null && rawUsername.isNotEmpty)
        ? rawUsername
        : (rawEmail.isNotEmpty ? rawEmail.split('@').first : 'user');

    final rawRole = (map['role'] ?? map['userRole'])
        ?.toString()
        .trim()
        .toLowerCase();
    final bool isAdminRole = rawRole == 'admin' ||
        rawRole == 'administrator' ||
        map['isAdmin'] == true ||
        map['is_admin'] == true;
    final userRole = isAdminRole ? UserRole.admin : UserRole.user;

    final avatar = (map['photoUrl'] ??
            map['avatarUrl'] ??
            map['avatar'] ??
            map['photoURL'] ??
            map['profileImage'])
        ?.toString()
        .trim();
    final photo = (map['photoPath'] ?? map['photo_path'])?.toString().trim();
    final title = (map['title'] ?? map['gelar'])?.toString().trim();

    final rawAge = map['age'] ?? map['usia'] ?? map['umur'];
    int? parsedDirectAge;
    if (rawAge is num) {
      parsedDirectAge = rawAge.toInt();
    } else if (rawAge is String) {
      parsedDirectAge = int.tryParse(rawAge);
    }

    final rawDob = map['dob'] ??
        map['birthDate'] ??
        map['birth_date'] ??
        map['tanggalLahir'] ??
        map['tanggal_lahir'] ??
        map['tglLahir'] ??
        map['tgl_lahir'] ??
        map['dateOfBirth'] ??
        map['date_of_birth'];
    String? resolvedDob;
    if (rawDob is Timestamp) {
      final dt = rawDob.toDate();
      const months = [
        'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
        'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
      ];
      resolvedDob = '${dt.day} ${months[dt.month - 1]} ${dt.year}';
    } else if (rawDob is DateTime) {
      const months = [
        'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
        'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
      ];
      resolvedDob = '${rawDob.day} ${months[rawDob.month - 1]} ${rawDob.year}';
    } else if (rawDob != null) {
      resolvedDob = rawDob.toString().trim();
    }

    final gender = (map['gender'] ??
            map['jenisKelamin'] ??
            map['jenis_kelamin'] ??
            map['sex'])
        ?.toString()
        .trim();
    final phone = (map['phone'] ??
            map['phoneNumber'] ??
            map['noTelepon'] ??
            map['telepon'] ??
            map['no_hp'] ??
            map['noHp'])
        ?.toString()
        .trim();
    final nik = (map['nik'] ?? map['NIK'] ?? '').toString().trim();
    final rawAddress = (map['alamat'] ??
            map['address'] ??
            map['userAddress'] ??
            map['lokasi'] ??
            map['alamatLengkap'] ??
            map['fullAddress'] ??
            map['domisili'] ??
            map['daerah'] ??
            map['asalDaerah'])
        ?.toString()
        .trim();
    final provinsi = (map['provinsi'] ??
            map['province'] ??
            map['propinsi'] ??
            map['prov'] ??
            map['wilayahProvinsi'] ??
            map['namaProvinsi'])
        ?.toString()
        .trim();
    final provinsiId = (map['provinsiId'] ?? map['provinceId'])?.toString().trim();
    final kabupatenKota = (map['kabupatenKota'] ??
            map['kabupaten_kota'] ??
            map['kabupaten'] ??
            map['kota'] ??
            map['regency'] ??
            map['city'] ??
            map['kab_kota'] ??
            map['kabKota'] ??
            map['namaKabupaten'] ??
            map['namaKota'])
        ?.toString()
        .trim();
    final kabupatenKotaId = (map['kabupatenKotaId'] ?? map['regencyId'])?.toString().trim();
    final kecamatan = (map['kecamatan'] ??
            map['district'] ??
            map['kec'] ??
            map['subdistrict'] ??
            map['namaKecamatan'])
        ?.toString()
        .trim();
    final kecamatanId = (map['kecamatanId'] ?? map['districtId'])?.toString().trim();
    final alamatDetail = (map['alamatDetail'] ??
            map['alamat_detail'] ??
            map['detailAlamat'] ??
            map['detail_alamat'])
        ?.toString()
        .trim();

    String? resolvedAddress = (rawAddress != null && rawAddress.isNotEmpty) ? rawAddress : null;
    if (resolvedAddress == null &&
        provinsi != null &&
        provinsi.isNotEmpty &&
        kabupatenKota != null &&
        kabupatenKota.isNotEmpty &&
        kecamatan != null &&
        kecamatan.isNotEmpty) {
      final base = 'Kec. $kecamatan, $kabupatenKota, $provinsi';
      resolvedAddress = (alamatDetail != null && alamatDetail.isNotEmpty)
          ? '$alamatDetail, $base'
          : base;
    }

    final bool isBioComplete = (map['isBiodataComplete'] == true) ||
        (map['isBiodataComplete']?.toString().toLowerCase() == 'true') ||
        (map['isBiodataComplete'] == 1);

    double bmiVal = 22.8;
    final rawBmi = map['bmiScore'] ?? map['bmi'] ?? map['scoreBmi'];
    if (rawBmi is num) {
      bmiVal = rawBmi.toDouble();
    } else if (rawBmi is String) {
      bmiVal = double.tryParse(rawBmi) ?? 22.8;
    }

    final bmiCat = (map['bmiCategory'] ?? map['kategoriBmi'])
            ?.toString()
            .trim() ??
        'Normal';
    final obsRisk = (map['obesityRisk'] ??
            map['risikoObesitas'] ??
            map['risk'])
        ?.toString()
        .trim() ??
        'Rendah';
    final joined = (map['joined'] ?? map['bergabung'] ?? map['joinedFormatted'])?.toString().trim();

    final satusehatIhsNumber = (map['satusehatIhsNumber'] ??
            map['ihsNumber'] ??
            map['ihs_number'])
        ?.toString()
        .trim();
    final satusehatStatus =
        (map['satusehatStatus'] ?? map['satusehat_status'])?.toString().trim();
    final satusehatMessage =
        (map['satusehatMessage'] ?? map['satusehat_message'])?.toString().trim();

    DateTime? parsedSatusehatSyncedAt;
    final syncedVal = map['satusehatSyncedAt'] ?? map['satusehat_synced_at'];
    if (syncedVal is Timestamp) {
      parsedSatusehatSyncedAt = syncedVal.toDate();
    } else if (syncedVal is String) {
      parsedSatusehatSyncedAt = DateTime.tryParse(syncedVal);
    } else if (syncedVal is int) {
      parsedSatusehatSyncedAt = DateTime.fromMillisecondsSinceEpoch(syncedVal);
    }

    return UserModel(
      id: id,
      name: name,
      email: rawEmail,
      username: username,
      role: userRole,
      avatarUrl: (avatar != null && avatar.isNotEmpty) ? avatar : null,
      photoPath: (photo != null && photo.isNotEmpty) ? photo : null,
      title: (title != null && title.isNotEmpty) ? title : null,
      dob: (resolvedDob != null && resolvedDob.isNotEmpty) ? resolvedDob : null,
      directAge: parsedDirectAge,
      gender: (gender != null && gender.isNotEmpty) ? gender : null,
      phone: (phone != null && phone.isNotEmpty) ? phone : null,
      nik: nik,
      address: resolvedAddress,
      provinsi: (provinsi != null && provinsi.isNotEmpty) ? provinsi : null,
      provinsiId: (provinsiId != null && provinsiId.isNotEmpty) ? provinsiId : null,
      kabupatenKota: (kabupatenKota != null && kabupatenKota.isNotEmpty) ? kabupatenKota : null,
      kabupatenKotaId: (kabupatenKotaId != null && kabupatenKotaId.isNotEmpty) ? kabupatenKotaId : null,
      kecamatan: (kecamatan != null && kecamatan.isNotEmpty) ? kecamatan : null,
      kecamatanId: (kecamatanId != null && kecamatanId.isNotEmpty) ? kecamatanId : null,
      alamatDetail: (alamatDetail != null && alamatDetail.isNotEmpty) ? alamatDetail : null,
      satusehatIhsNumber: (satusehatIhsNumber != null && satusehatIhsNumber.isNotEmpty)
          ? satusehatIhsNumber
          : null,
      satusehatStatus: (satusehatStatus != null && satusehatStatus.isNotEmpty)
          ? satusehatStatus
          : null,
      satusehatMessage: (satusehatMessage != null && satusehatMessage.isNotEmpty)
          ? satusehatMessage
          : null,
      satusehatSyncedAt: parsedSatusehatSyncedAt,
      isBiodataComplete: isBioComplete,
      bmiScore: bmiVal,
      bmiCategory: bmiCat,
      obesityRisk: obsRisk,
      createdAt: parsedCreatedAt,
      updatedAt: parsedUpdatedAt,
      joined: (joined != null && joined.isNotEmpty) ? joined : null,
    );
  }

  Map<String, dynamic> toMap() {
    final detail = alamatDetail?.trim() ?? '';
    final effectiveAddress = (address != null && address!.isNotEmpty)
        ? address!
        : (hasStructuredAddress
            ? (detail.isNotEmpty
                ? '$detail, Kec. $kecamatan, $kabupatenKota, $provinsi'
                : 'Kec. $kecamatan, $kabupatenKota, $provinsi')
            : detail);

    return {
      'uid': id,
      'name': name,
      'email': email,
      'username': username,
      'role': isAdmin ? 'admin' : 'user',
      'photoUrl': avatarUrl ?? '',
      'photoPath': photoPath ?? '',
      'title': title ?? '',
      'dob': dob ?? '',
      if (directAge != null) 'age': directAge,
      if (directAge != null) 'usia': directAge,
      'gender': gender ?? '',
      'phone': phone ?? '',
      'nik': nik,
      'alamat': effectiveAddress,
      'address': effectiveAddress,
      'provinsi': provinsi ?? '',
      'provinsiId': provinsiId ?? '',
      'kota': kabupatenKota ?? '',
      'kabupatenKota': kabupatenKota ?? '',
      'kabupatenKotaId': kabupatenKotaId ?? '',
      'kecamatan': kecamatan ?? '',
      'kecamatanId': kecamatanId ?? '',
      'alamatDetail': detail,
      if (satusehatIhsNumber != null && satusehatIhsNumber!.isNotEmpty)
        'satusehatIhsNumber': satusehatIhsNumber,
      if (satusehatStatus != null && satusehatStatus!.isNotEmpty)
        'satusehatStatus': satusehatStatus,
      if (satusehatMessage != null && satusehatMessage!.isNotEmpty)
        'satusehatMessage': satusehatMessage,
      if (satusehatSyncedAt != null)
        'satusehatSyncedAt': Timestamp.fromDate(satusehatSyncedAt!),
      'isBiodataComplete': isBiodataComplete,
      'bmiScore': bmiScore,
      'bmiCategory': bmiCategory,
      'obesityRisk': obesityRisk,
      if (createdAt != null) 'createdAt': Timestamp.fromDate(createdAt!),
      if (updatedAt != null) 'updatedAt': Timestamp.fromDate(updatedAt!),
      if (joined != null) 'joined': joined,
    };
  }

  UserModel copyWith({
    String? id,
    String? name,
    String? email,
    String? username,
    UserRole? role,
    String? avatarUrl,
    String? photoPath,
    String? title,
    String? dob,
    int? directAge,
    String? gender,
    String? phone,
    String? nik,
    String? address,
    String? provinsi,
    String? provinsiId,
    String? kabupatenKota,
    String? kabupatenKotaId,
    String? kecamatan,
    String? kecamatanId,
    String? alamatDetail,
    String? satusehatIhsNumber,
    String? satusehatStatus,
    String? satusehatMessage,
    DateTime? satusehatSyncedAt,
    bool? isBiodataComplete,
    double? bmiScore,
    String? bmiCategory,
    String? obesityRisk,
    DateTime? createdAt,
    DateTime? updatedAt,
    String? joined,
  }) {
    return UserModel(
      id: id ?? this.id,
      name: name ?? this.name,
      email: email ?? this.email,
      username: username ?? this.username,
      role: role ?? this.role,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      photoPath: photoPath ?? this.photoPath,
      title: title ?? this.title,
      dob: dob ?? this.dob,
      directAge: directAge ?? this.directAge,
      gender: gender ?? this.gender,
      phone: phone ?? this.phone,
      nik: nik ?? this.nik,
      address: address ?? this.address,
      provinsi: provinsi ?? this.provinsi,
      provinsiId: provinsiId ?? this.provinsiId,
      kabupatenKota: kabupatenKota ?? this.kabupatenKota,
      kabupatenKotaId: kabupatenKotaId ?? this.kabupatenKotaId,
      kecamatan: kecamatan ?? this.kecamatan,
      kecamatanId: kecamatanId ?? this.kecamatanId,
      alamatDetail: alamatDetail ?? this.alamatDetail,
      satusehatIhsNumber: satusehatIhsNumber ?? this.satusehatIhsNumber,
      satusehatStatus: satusehatStatus ?? this.satusehatStatus,
      satusehatMessage: satusehatMessage ?? this.satusehatMessage,
      satusehatSyncedAt: satusehatSyncedAt ?? this.satusehatSyncedAt,
      isBiodataComplete: isBiodataComplete ?? this.isBiodataComplete,
      bmiScore: bmiScore ?? this.bmiScore,
      bmiCategory: bmiCategory ?? this.bmiCategory,
      obesityRisk: obesityRisk ?? this.obesityRisk,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      joined: joined ?? this.joined,
    );
  }
}
