import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../models/user_model.dart';

/// Hasil sinkronisasi data NIK pasien ke backend SATUSEHAT Sandbox.
class SatuSehatSyncResult {
  final bool success;
  final String status; // 'verified' | 'created' | 'pending' | 'error' | 'not_configured'
  final String? action; // 'found' | 'created'
  final String? ihsNumber;
  final String message;

  const SatuSehatSyncResult({
    required this.success,
    required this.status,
    this.action,
    this.ihsNumber,
    required this.message,
  });

  factory SatuSehatSyncResult.fromJson(Map<String, dynamic> json) {
    final success = json['success'] == true;
    final ihs = (json['ihsNumber'] ?? json['ihs_number'])?.toString().trim();
    return SatuSehatSyncResult(
      success: success,
      status: (json['status'] ?? (success ? 'verified' : 'error')).toString(),
      action: json['action']?.toString(),
      ihsNumber: (ihs != null && ihs.isNotEmpty) ? ihs : null,
      message: (json['message'] ?? '').toString(),
    );
  }
}

typedef SatuSehatTransport = Future<SatuSehatSyncResult> Function(
  Uri endpoint,
  Map<String, dynamic> payload,
);

/// Layanan penghubung aplikasi Flutter ke Backend SATUSEHAT Sandbox ObeSight.
/// Kredensial Client ID & Client Secret SATUSEHAT disimpan aman di sisi backend,
/// bukan di dalam aplikasi Flutter.
class SatuSehatService {
  SatuSehatService._internal();
  static final SatuSehatService instance = SatuSehatService._internal();

  /// URL backend custom opsional via `--dart-define=SATUSEHAT_BACKEND_URL=http://192.168.1.10:3000`
  static const String configuredBackendUrl = String.fromEnvironment(
    'SATUSEHAT_BACKEND_URL',
    defaultValue: '',
  );

  /// Hook pengujian agar unit/widget test dapat memverifikasi alur tanpa jaringan nyata.
  SatuSehatTransport? testTransportOverride;

  /// Menentukan kandidat base URL backend lokal/custom.
  static List<String> resolveBackendBaseUrls() {
    final urls = <String>[];
    final custom = configuredBackendUrl.trim();
    if (custom.isNotEmpty) {
      urls.add(custom.replaceAll(RegExp(r'/+$'), ''));
    }
    if (!kIsWeb) {
      urls.addAll(const [
        'http://192.168.18.26:3000', // Wi-Fi LAN laptop saat ini (Opsi B)
        'http://10.0.2.2:3000', // Android Emulator -> Host PC
        'http://127.0.0.1:3000', // Android fisik + adb reverse / Desktop
        'http://localhost:3000',
      ]);
    }
    return urls.toSet().toList();
  }

  /// Mengonversi tanggal lahir Indonesia/ISO ke format FHIR YYYY-MM-DD.
  static String? normalizeBirthDate(String? rawDob) {
    final clean = (rawDob ?? '').trim();
    if (clean.isEmpty) return null;

    final isoMatch = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(clean);
    if (isoMatch != null) {
      final y = isoMatch.group(1)!.padLeft(4, '0');
      final m = isoMatch.group(2)!.padLeft(2, '0');
      final d = isoMatch.group(3)!.padLeft(2, '0');
      return '$y-$m-$d';
    }

    final slashMatch =
        RegExp(r'^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$').firstMatch(clean);
    if (slashMatch != null) {
      final d = slashMatch.group(1)!.padLeft(2, '0');
      final m = slashMatch.group(2)!.padLeft(2, '0');
      final y = slashMatch.group(3)!;
      return '$y-$m-$d';
    }

    const months = {
      'januari': 1,
      'jan': 1,
      'februari': 2,
      'feb': 2,
      'maret': 3,
      'mar': 3,
      'april': 4,
      'apr': 4,
      'mei': 5,
      'may': 5,
      'juni': 6,
      'jun': 6,
      'juli': 7,
      'jul': 7,
      'agustus': 8,
      'ags': 8,
      'agu': 8,
      'aug': 8,
      'september': 9,
      'sep': 9,
      'oktober': 10,
      'okt': 10,
      'oct': 10,
      'november': 11,
      'nov': 11,
      'desember': 12,
      'des': 12,
      'dec': 12,
    };

    final parts = clean.split(RegExp(r'\s+'));
    if (parts.length >= 3) {
      final day = int.tryParse(parts[0]);
      final month = months[parts[1].toLowerCase()];
      final year = int.tryParse(parts[2]);
      if (day != null && month != null && year != null && year > 1900) {
        return '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      }
    }

    return null;
  }

  /// Mengonversi jenis kelamin aplikasi menjadi kode gender FHIR R4.
  static String? normalizeFhirGender(String? rawGender) {
    final g = (rawGender ?? '').trim().toLowerCase();
    if (g == 'laki-laki' || g == 'laki laki' || g == 'pria' || g == 'male' || g == 'l') {
      return 'male';
    }
    if (g == 'perempuan' || g == 'wanita' || g == 'female' || g == 'p') {
      return 'female';
    }
    return null;
  }

  /// Mengirim data NIK + biodata profil ke backend (`/api/satusehat/patient`)
  /// untuk dicek (`GET /Patient`) dan didaftarkan (`POST /Patient`) ke SATUSEHAT Sandbox.
  Future<SatuSehatSyncResult> syncPatientByNik({
    required String nik,
    required String name,
    required String gender,
    required String dob,
    String? phone,
    String? email,
    String? address,
    String? city,
  }) async {
    final cleanNik = nik.trim();
    if (UserModel.validateNik(cleanNik) != null) {
      return const SatuSehatSyncResult(
        success: false,
        status: 'invalid_input',
        message: 'NIK harus terdiri dari 16 digit angka.',
      );
    }

    final payload = <String, dynamic>{
      'nik': cleanNik,
      'name': name.trim(),
      'gender': normalizeFhirGender(gender) ?? gender.trim(),
      'dob': dob.trim(),
      'birthDate': normalizeBirthDate(dob),
      if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
      if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
      if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
      if (city != null && city.trim().isNotEmpty) 'city': city.trim(),
    };

    if (testTransportOverride != null) {
      final base = resolveBackendBaseUrls().firstOrNull ?? 'http://localhost:3000';
      return testTransportOverride!(
        Uri.parse('$base/api/satusehat/patient'),
        payload,
      );
    }

    final hosts = resolveBackendBaseUrls();
    if (hosts.isEmpty) {
      return const SatuSehatSyncResult(
        success: false,
        status: 'pending',
        message: 'URL backend SATUSEHAT belum tersedia untuk platform ini.',
      );
    }

    String? lastServerMessage;
    for (final baseUrl in hosts) {
      final endpoint = Uri.parse('$baseUrl/api/satusehat/patient');
      try {
        final client = HttpClient()
          ..connectionTimeout = const Duration(seconds: 2);
        final request = await client.postUrl(endpoint);
        request.headers.contentType = ContentType.json;
        request.write(jsonEncode(payload));

        final response = await request.close().timeout(
          const Duration(seconds: 12),
        );
        final bodyStr = await response.transform(utf8.decoder).join();
        client.close(force: true);

        final decoded = jsonDecode(bodyStr);
        if (decoded is Map<String, dynamic>) {
          final parsed = SatuSehatSyncResult.fromJson(decoded);
          if (parsed.success || response.statusCode < 500) {
            return parsed;
          }
          lastServerMessage = parsed.message;
        }
      } catch (e) {
        debugPrint('[SatuSehatService] Gagal menghubungi $endpoint: $e');
      }
    }

    return SatuSehatSyncResult(
      success: false,
      status: 'pending',
      message: (lastServerMessage != null && lastServerMessage.isNotEmpty)
          ? lastServerMessage
          : 'Backend SATUSEHAT belum terjangkau. Pastikan "npm run backend" menyala dan HP terhubung (adb reverse / Wi-Fi).',
    );
  }
}
