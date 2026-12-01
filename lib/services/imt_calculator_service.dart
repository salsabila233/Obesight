import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// Model data riwayat perhitungan IMT pada koleksi Firestore `kalkulator_imt`.
class ImtRecord {
  final String id;
  final String idPengguna;
  final double bmi;
  final String category;
  final String risk;
  final double? weight;
  final double? height;
  final String? gender;
  final int? age;
  final DateTime createdAt;

  const ImtRecord({
    required this.id,
    required this.idPengguna,
    required this.bmi,
    required this.category,
    required this.risk,
    this.weight,
    this.height,
    this.gender,
    this.age,
    required this.createdAt,
  });

  factory ImtRecord.fromMap(Map<String, dynamic> map, String docId) {
    DateTime parsedDate = DateTime.now();
    final ts = map['createdAt'];
    if (ts is Timestamp) {
      parsedDate = ts.toDate();
    } else if (ts is String) {
      parsedDate = DateTime.tryParse(ts) ?? DateTime.now();
    } else if (ts is int) {
      parsedDate = DateTime.fromMillisecondsSinceEpoch(ts);
    }

    return ImtRecord(
      id: docId,
      idPengguna: (map['idPengguna'] ?? map['userId'] ?? '').toString(),
      bmi: (map['bmi'] as num?)?.toDouble() ?? 0.0,
      category: (map['category'] ?? '').toString(),
      risk: (map['risk'] ?? '').toString(),
      weight: (map['weight'] as num?)?.toDouble(),
      height: (map['height'] as num?)?.toDouble(),
      gender: map['gender']?.toString(),
      age: (map['age'] as num?)?.toInt(),
      createdAt: parsedDate,
    );
  }
}

/// Service terpadu untuk perhitungan dan klasifikasi Indeks Massa Tubuh (IMT / BMI).
/// Digunakan oleh semua alur kalkulator IMT di aplikasi ObeSight.
class ImtCalculatorService {
  static final List<ImtRecord> _localHistoryCache = [];

  static bool get _isFirebaseAvailable {
    try {
      return Firebase.apps.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Menyimpan riwayat kalkulasi IMT secara real-time ke koleksi Cloud Firestore `kalkulator_imt`.
  static Future<void> saveImtRecordToFirestore({
    required String userId,
    required double bmi,
    required String category,
    required String risk,
    double? weight,
    double? height,
    String? gender,
    int? age,
  }) async {
    String effectiveUid = userId.trim();
    if (_isFirebaseAvailable) {
      try {
        final fbUid = FirebaseAuth.instance.currentUser?.uid;
        if (fbUid != null && fbUid.isNotEmpty) {
          effectiveUid = fbUid;
        }
      } catch (_) {}
    }

    final now = DateTime.now();
    final docId = 'imt_${now.millisecondsSinceEpoch}';
    final localRec = ImtRecord(
      id: docId,
      idPengguna: effectiveUid,
      bmi: bmi,
      category: category,
      risk: risk,
      weight: weight,
      height: height,
      gender: gender,
      age: age,
      createdAt: now,
    );
    _localHistoryCache.insert(0, localRec);

    if (!_isFirebaseAvailable || effectiveUid.isEmpty || effectiveUid == 'usr_guest') {
      return;
    }

    try {
      await FirebaseFirestore.instance.collection('kalkulator_imt').doc(docId).set({
        'id': docId,
        'idPengguna': effectiveUid,
        'userId': effectiveUid,
        'bmi': bmi,
        'category': category,
        'risk': risk,
        'weight': ?weight,
        'height': ?height,
        'gender': ?gender,
        'age': ?age,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('[ImtCalculatorService] Notice saving kalkulator_imt: $e');
    }
  }

  /// Mendengarkan riwayat kalkulasi IMT pengguna secara real-time dari Firestore (`kalkulator_imt`).
  static Stream<List<ImtRecord>> streamUserImtHistory(String userId) {
    if (!_isFirebaseAvailable || userId.trim().isEmpty || userId == 'usr_guest') {
      return Stream.value(
        _localHistoryCache.where((r) => r.idPengguna == userId).toList(),
      );
    }

    String effectiveUid = userId.trim();
    try {
      final fbUid = FirebaseAuth.instance.currentUser?.uid;
      if (fbUid != null && fbUid.isNotEmpty) {
        effectiveUid = fbUid;
      }
    } catch (_) {}

    return FirebaseFirestore.instance
        .collection('kalkulator_imt')
        .where('idPengguna', isEqualTo: effectiveUid)
        .snapshots()
        .map((snap) {
          final records = snap.docs
              .map((doc) => ImtRecord.fromMap(doc.data(), doc.id))
              .toList();
          records.sort((a, b) => b.createdAt.compareTo(a.createdAt));
          return records;
        })
        .handleError((e) {
          debugPrint('[ImtCalculatorService] Stream kalkulator_imt notice: $e');
          return _localHistoryCache.where((r) => r.idPengguna == effectiveUid).toList();
        });
  }
  /// Menghitung IMT dari berat badan (kg) dan tinggi badan (cm).
  ///
  /// Rumus: IMT = berat (kg) / (tinggi (m))^2
  /// Tinggi yang dimasukkan dalam cm dikonversi ke meter (dibagi 100) sebelum dikuadratkan.
  /// Mengembalikan null jika input null, 0, negatif, atau tidak valid.
  static double? calculateBmi({required double? weight, required double? height}) {
    if (weight == null || height == null) return null;
    if (weight <= 0 || height <= 0) return null;

    final heightInMeters = height / 100.0;
    return weight / (heightInMeters * heightInMeters);
  }

  /// Membulatkan nilai IMT ke 1 tempat desimal (sesuai standar tampilan ObeSight).
  static double roundBmi(double bmi) {
    return double.parse(bmi.toStringAsFixed(1));
  }

  /// Mengonversi teks string angka menjadi double, mendukung tanda koma (',') maupun titik ('.').
  /// Contoh: "65,5" -> 65.5, " 170.2 " -> 170.2.
  static double? parseDecimal(String? text) {
    if (text == null) return null;
    final trimmed = text.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.replaceAll(',', '.');
    return double.tryParse(normalized);
  }

  /// Mengklasifikasikan IMT ke dalam kategori berat badan dan tingkat risiko kesehatan.
  ///
  /// Mengikuti rujukan standar ObeSight:
  /// - Kurus (< 18.5) -> Risiko: Rendah
  /// - Normal (18.5 - 24.9) -> Risiko: Rendah
  /// - Gemuk (25.0 - 29.9) -> Risiko: Sedang
  /// - Obesitas (>= 30.0 / > 29.9) -> Risiko: Tinggi
  static Map<String, String> classifyBmi(double bmi) {
    if (bmi < 18.5) {
      return {'category': 'Kurus', 'risk': 'Rendah'};
    } else if (bmi <= 24.9) {
      return {'category': 'Normal', 'risk': 'Rendah'};
    } else if (bmi <= 29.9) {
      return {'category': 'Gemuk', 'risk': 'Sedang'};
    } else {
      return {'category': 'Obesitas', 'risk': 'Tinggi'};
    }
  }

  /// Memvalidasi berat badan.
  /// Mengembalikan pesan error jika kosong, bukan angka, atau di luar rentang wajar (20 - 350 kg).
  static String? validateWeight(double? weight) {
    if (weight == null || weight < 20 || weight > 350) {
      return 'Harap masukkan berat badan yang valid (20 - 350 kg)';
    }
    return null;
  }

  /// Memvalidasi tinggi badan.
  /// Mengembalikan pesan error jika kosong, bukan angka, atau di luar rentang wajar (50 - 260 cm).
  static String? validateHeight(double? height) {
    if (height == null || height < 50 || height > 260) {
      return 'Harap masukkan tinggi badan yang valid (50 - 260 cm)';
    }
    return null;
  }
}
