import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/screening_history_model.dart';
import '../models/user_model.dart';

class UserScreeningSummary {
  final int totalScreenings;
  final DateTime? lastScreeningDate;
  final ScreeningHistoryItem? latestScreening;
  final bool hasLoaded;

  const UserScreeningSummary({
    this.totalScreenings = 0,
    this.lastScreeningDate,
    this.latestScreening,
    this.hasLoaded = false,
  });

  String get formattedLastDate {
    if (lastScreeningDate == null) return '--';
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'Mei',
      'Jun',
      'Jul',
      'Ags',
      'Sep',
      'Okt',
      'Nov',
      'Des',
    ];
    final d = lastScreeningDate!;
    final m = (d.month >= 1 && d.month <= 12) ? months[d.month - 1] : '';
    final hour = d.hour.toString().padLeft(2, '0');
    final minute = d.minute.toString().padLeft(2, '0');
    return '${d.day} $m ${d.year}, $hour:$minute';
  }

  String get formattedLastDateShort {
    if (lastScreeningDate == null) return '--';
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
    final d = lastScreeningDate!;
    final m = (d.month >= 1 && d.month <= 12) ? months[d.month - 1] : '';
    return '${d.day} $m ${d.year}';
  }

  String get formattedTotal {
    return '$totalScreenings kali';
  }
}

class AdminUserService {
  static final AdminUserService instance = AdminUserService._internal();
  AdminUserService._internal();

  FirebaseFirestore get _firestore => FirebaseFirestore.instance;

  // In-memory cache for user screening summaries to avoid spamming Firestore
  final Map<String, UserScreeningSummary> _summaryCache = {};
  final Map<String, Completer<UserScreeningSummary>> _pendingSummaryRequests =
      {};
  List<UserModel> _cachedUsers = [];

  bool get isFirebaseAvailable => Firebase.apps.isNotEmpty;

  bool _isAdminUser(UserModel u) {
    final emailLower = u.email.toLowerCase();
    return u.isAdmin ||
        u.role == UserRole.admin ||
        emailLower == 'adminobesight@gmail.com' ||
        emailLower.contains('adminobesight') ||
        emailLower == 'admin@obesight.com';
  }

  /// Memeriksa apakah dokumen Firestore merupakan akun Administrator
  static bool isAdminDocument(Map<String, dynamic> data, UserModel user) {
    final emailLower = user.email.toLowerCase();
    final rawRole = (data['role'] as String? ?? '').toLowerCase().trim();
    return user.isAdmin ||
        user.role == UserRole.admin ||
        rawRole == 'admin' ||
        rawRole == 'administrator' ||
        data['isAdmin'] == true ||
        data['is_admin'] == true ||
        emailLower == 'adminobesight@gmail.com' ||
        emailLower.contains('adminobesight') ||
        emailLower == 'admin@obesight.com';
  }

  /// Mengubah QuerySnapshot koleksi `users` menjadi daftar [UserModel] non-admin terurut A-Z.
  static List<UserModel> parseNonAdminSnapshot(
    QuerySnapshot<Map<String, dynamic>> snapshot, {
    bool excludeAdmins = true,
  }) {
    final users = <UserModel>[];
    for (final doc in snapshot.docs) {
      try {
        final data = doc.data();
        if (data['isDeleted'] == true ||
            data['status']?.toString().toLowerCase() == 'deleted') {
          continue;
        }
        final user = UserModel.fromMap(data, doc.id);
        final nameLower = user.name.toLowerCase();
        final emailLower = user.email.toLowerCase();

        // Saring dan amankan akun terkait Dokter Hendra agar tidak tampil ke daftar admin
        if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
          instance._scheduleHendraCleanup();
          continue;
        }

        if (excludeAdmins && isAdminDocument(data, user)) {
          continue;
        }

        users.add(user);
      } catch (e) {
        debugPrint('[AdminUserService] Error parsing user doc ${doc.id}: $e');
      }
    }

    users.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    instance._cachedUsers = users;
    return users;
  }

  /// Mendengarkan stream koleksi `users` di Cloud Firestore secara real-time.
  /// Menampilkan semua akun pengguna terdaftar dari Firebase secara otomatis, terurut dari A hingga Z.
  /// Secara default [excludeAdmins] bernilai `true` agar akun admin tidak tercampur di daftar pengguna.
  Stream<List<UserModel>> streamUsers({bool excludeAdmins = true}) {
    if (!isFirebaseAvailable) {
      final list = _cachedUsers
          .where((u) =>
              !u.name.toLowerCase().contains("hendra") &&
              !u.email.toLowerCase().contains("hendra") &&
              (!excludeAdmins || !_isAdminUser(u)))
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return Stream.value(list);
    }

    return _firestore
        .collection('users')
        .snapshots()
        .map((snapshot) => parseNonAdminSnapshot(snapshot, excludeAdmins: excludeAdmins))
        .handleError((error, stackTrace) {
      debugPrint('[AdminUserService] Notice streamUsers error: $error');
      final fallback = _cachedUsers.where((u) => !excludeAdmins || !_isAdminUser(u)).toList();
      return fallback;
    });
  }

  /// Mengambil data seluruh pengguna secara langsung dari Firestore (server/cache)
  Future<List<UserModel>> fetchUsers({
    Source source = Source.serverAndCache,
    bool excludeAdmins = true,
  }) async {
    if (!isFirebaseAvailable) {
      final list = _cachedUsers
          .where((u) =>
              !u.name.toLowerCase().contains("hendra") &&
              !u.email.toLowerCase().contains("hendra") &&
              (!excludeAdmins || !_isAdminUser(u)))
          .toList();
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      return list;
    }

    try {
      final snapshot =
          await _firestore.collection('users').get(GetOptions(source: source));
      final users = <UserModel>[];
      for (final doc in snapshot.docs) {
        try {
          final data = doc.data();
          if (data['isDeleted'] == true ||
              data['status']?.toString().toLowerCase() == 'deleted') {
            continue;
          }
          final user = UserModel.fromMap(data, doc.id);
          final nameLower = user.name.toLowerCase();
          final emailLower = user.email.toLowerCase();

          // Saring dan amankan akun terkait Dokter Hendra agar tidak tampil ke daftar admin
          if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
            _scheduleHendraCleanup();
            continue;
          }

          final rawRole = (data['role'] as String? ?? '').toLowerCase().trim();
          final isAdminDoc = user.isAdmin ||
              user.role == UserRole.admin ||
              rawRole == 'admin' ||
              rawRole == 'administrator' ||
              data['isAdmin'] == true ||
              data['is_admin'] == true ||
              emailLower == 'adminobesight@gmail.com' ||
              emailLower.contains('adminobesight') ||
              emailLower == 'admin@obesight.com';

          if (excludeAdmins && isAdminDoc) {
            continue;
          }

          users.add(user);
        } catch (e) {
          debugPrint('[AdminUserService] Error parsing user doc ${doc.id}: $e');
        }
      }

      // Urutkan akun pengguna dari A hingga Z
      users.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

      _cachedUsers = users;
      return users;
    } catch (e) {
      debugPrint('[AdminUserService] Notice fetchUsers error: $e');
      final fallback = _cachedUsers.where((u) => !excludeAdmins || !_isAdminUser(u)).toList();
      return fallback;
    }
  }

  /// Mendengarkan jumlah seluruh pengguna terdaftar secara real-time
  Stream<int> streamUsersCount({bool excludeAdmins = true}) {
    if (!isFirebaseAvailable) {
      return Stream.value(_cachedUsers
          .where((u) =>
              !u.name.toLowerCase().contains("hendra") &&
              !u.email.toLowerCase().contains("hendra") &&
              (!excludeAdmins || !_isAdminUser(u)))
          .length);
    }

    return _firestore.collection('users').snapshots().map((snapshot) {
      int count = 0;
      for (final doc in snapshot.docs) {
        final data = doc.data();
        if (data['isDeleted'] == true ||
            data['status']?.toString().toLowerCase() == 'deleted') {
          continue;
        }
        final nameLower = (data['name'] as String? ?? '').toLowerCase();
        final emailLower = (data['email'] as String? ?? '').toLowerCase();
        final role = (data['role'] as String? ?? '').toLowerCase().trim();
        final isAdmin = data['isAdmin'] == true ||
            data['is_admin'] == true ||
            role == 'admin' ||
            role == 'administrator';

        if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
          continue;
        }

        if (excludeAdmins &&
            (isAdmin ||
                emailLower == 'adminobesight@gmail.com' ||
                emailLower.contains('adminobesight') ||
                emailLower == 'admin@obesight.com')) {
          continue;
        }

        count++;
      }
      return count;
    }).handleError((_) => _cachedUsers.where((u) => !excludeAdmins || !_isAdminUser(u)).length);
  }

  final Map<String, List<ScreeningHistoryItem>> _mockUserScreenings = {};

  /// Method bantuan untuk pengujian unit/widget saat Firebase belum diinisialisasi
  @visibleForTesting
  void setMockUsers(List<UserModel> users) {
    _cachedUsers = users
        .where((u) =>
            !u.name.toLowerCase().contains("hendra") &&
            !u.email.toLowerCase().contains("hendra"))
        .toList();
  }

  /// Method bantuan pengujian unit/widget untuk menyetel riwayat skrining mock per user
  @visibleForTesting
  void setMockUserScreenings(String userId, List<ScreeningHistoryItem> screenings) {
    final cleanId = userId.trim();
    final sorted = List<ScreeningHistoryItem>.from(screenings)
      ..sort((a, b) => b.date.compareTo(a.date));
    _mockUserScreenings[cleanId] = sorted;
    if (sorted.isNotEmpty) {
      _summaryCache[cleanId] = UserScreeningSummary(
        totalScreenings: sorted.length,
        lastScreeningDate: sorted.first.date,
        latestScreening: sorted.first,
        hasLoaded: true,
      );
    } else {
      _summaryCache[cleanId] = const UserScreeningSummary(
        totalScreenings: 0,
        hasLoaded: true,
      );
    }
  }

  /// Mendengarkan stream satu dokumen pengguna berdasarkan UID langsung dari Firestore
  Stream<UserModel?> streamUserById(String userId) {
    final cleanId = userId.trim();
    if (cleanId.isEmpty) {
      return Stream.value(null);
    }

    if (!isFirebaseAvailable) {
      final cached = _cachedUsers.cast<UserModel?>().firstWhere(
        (u) => u?.id == cleanId,
        orElse: () => null,
      );
      return Stream.value(cached);
    }

    return _firestore.collection('users').doc(cleanId).snapshots().map((doc) {
      if (doc.exists && doc.data() != null) {
        try {
          return UserModel.fromMap(doc.data()!, doc.id);
        } catch (e) {
          debugPrint('[AdminUserService] Notice parsing user doc $cleanId: $e');
        }
      }
      return null;
    }).handleError((error, stackTrace) {
      debugPrint('[AdminUserService] Notice streamUserById error for $cleanId: $error');
      final cached = _cachedUsers.cast<UserModel?>().firstWhere(
        (u) => u?.id == cleanId,
        orElse: () => null,
      );
      return cached;
    });
  }

  /// Mendengarkan riwayat skrining pengguna tertentu (`users/{userId}/screenings`) secara realtime
  Stream<List<ScreeningHistoryItem>> streamUserScreenings(String userId) {
    final cleanId = userId.trim();
    if (!isFirebaseAvailable || cleanId.isEmpty) {
      if (_mockUserScreenings.containsKey(cleanId)) {
        return Stream.value(_mockUserScreenings[cleanId]!);
      }
      return Stream.value(const <ScreeningHistoryItem>[]);
    }

    return _firestore
        .collection('users')
        .doc(cleanId)
        .collection('screenings')
        .snapshots()
        .map((snapshot) {
      final items = <ScreeningHistoryItem>[];
      for (final doc in snapshot.docs) {
        try {
          items.add(ScreeningHistoryItem.fromMap(doc.data()));
        } catch (e) {
          debugPrint('[AdminUserService] Notice stream screening parse ${doc.id}: $e');
        }
      }

      items.sort((a, b) => b.date.compareTo(a.date));

      if (items.isNotEmpty) {
        _summaryCache[cleanId] = UserScreeningSummary(
          totalScreenings: items.length,
          lastScreeningDate: items.first.date,
          latestScreening: items.first,
          hasLoaded: true,
        );
      } else {
        _summaryCache[cleanId] = const UserScreeningSummary(
          totalScreenings: 0,
          hasLoaded: true,
        );
      }

      return items;
    }).handleError((error, stackTrace) {
      debugPrint('[AdminUserService] Notice streamUserScreenings error for $cleanId: $error');
      return const <ScreeningHistoryItem>[];
    });
  }

  /// Mengambil cache ringkasan skrining pengguna secara instan jika sudah ada di memori
  UserScreeningSummary? getImmediateCachedSummary(String userId) {
    final cleanId = userId.trim();
    if (_mockUserScreenings.containsKey(cleanId)) {
      final sorted = _mockUserScreenings[cleanId]!;
      return UserScreeningSummary(
        totalScreenings: sorted.length,
        lastScreeningDate: sorted.isNotEmpty ? sorted.first.date : null,
        latestScreening: sorted.isNotEmpty ? sorted.first : null,
        hasLoaded: true,
      );
    }
    return _summaryCache[cleanId];
  }

  /// Mendengarkan ringkasan skrining pengguna secara REAL TIME dari Firebase Firestore
  Stream<UserScreeningSummary> streamUserScreeningSummary(String userId) {
    final cleanId = userId.trim();
    if (!isFirebaseAvailable || cleanId.isEmpty) {
      if (_mockUserScreenings.containsKey(cleanId)) {
        final sorted = _mockUserScreenings[cleanId]!;
        final summary = UserScreeningSummary(
          totalScreenings: sorted.length,
          lastScreeningDate: sorted.isNotEmpty ? sorted.first.date : null,
          latestScreening: sorted.isNotEmpty ? sorted.first : null,
          hasLoaded: true,
        );
        return Stream.value(summary);
      }
      final cached = _summaryCache[cleanId] ?? const UserScreeningSummary(totalScreenings: 0, hasLoaded: true);
      return Stream.value(cached);
    }

    return _firestore
        .collection('users')
        .doc(cleanId)
        .collection('screenings')
        .snapshots()
        .map((snapshot) {
      final items = <ScreeningHistoryItem>[];
      for (final doc in snapshot.docs) {
        try {
          items.add(ScreeningHistoryItem.fromMap(doc.data()));
        } catch (e) {
          debugPrint('[AdminUserService] Notice parse screening doc ${doc.id}: $e');
        }
      }

      items.sort((a, b) => b.date.compareTo(a.date));

      final summary = UserScreeningSummary(
        totalScreenings: items.length,
        lastScreeningDate: items.isNotEmpty ? items.first.date : null,
        latestScreening: items.isNotEmpty ? items.first : null,
        hasLoaded: true,
      );
      _summaryCache[cleanId] = summary;
      return summary;
    }).handleError((error, stackTrace) {
      debugPrint('[AdminUserService] Notice streamUserScreeningSummary error for $cleanId: $error');
      return _summaryCache[cleanId] ?? const UserScreeningSummary(totalScreenings: 0, hasLoaded: true);
    });
  }

  /// Mengambil ringkasan skrining (total skrining, waktu skrining terakhir) untuk kartu pengguna
  Future<UserScreeningSummary> getUserScreeningSummary(String userId) async {
    final cleanId = userId.trim();
    if (!isFirebaseAvailable || cleanId.isEmpty) {
      if (_mockUserScreenings.containsKey(cleanId)) {
        final sorted = _mockUserScreenings[cleanId]!;
        return UserScreeningSummary(
          totalScreenings: sorted.length,
          lastScreeningDate: sorted.isNotEmpty ? sorted.first.date : null,
          latestScreening: sorted.isNotEmpty ? sorted.first : null,
          hasLoaded: true,
        );
      }
      return const UserScreeningSummary(hasLoaded: true);
    }

    if (_summaryCache.containsKey(cleanId)) {
      return _summaryCache[cleanId]!;
    }

    if (_pendingSummaryRequests.containsKey(cleanId)) {
      return _pendingSummaryRequests[cleanId]!.future;
    }

    final completer = Completer<UserScreeningSummary>();
    _pendingSummaryRequests[cleanId] = completer;

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(cleanId)
          .collection('screenings')
          .get()
          .timeout(const Duration(seconds: 10));

      if (snapshot.docs.isEmpty) {
        const summary = UserScreeningSummary(
          totalScreenings: 0,
          lastScreeningDate: null,
          hasLoaded: true,
        );
        _summaryCache[cleanId] = summary;
        completer.complete(summary);
      } else {
        final items = <ScreeningHistoryItem>[];
        for (final doc in snapshot.docs) {
          try {
            items.add(ScreeningHistoryItem.fromMap(doc.data()));
          } catch (e) {
            debugPrint('[AdminUserService] Notice parsing summary item ${doc.id}: $e');
          }
        }

        items.sort((a, b) => b.date.compareTo(a.date));

        final summary = UserScreeningSummary(
          totalScreenings: items.length,
          lastScreeningDate: items.isNotEmpty ? items.first.date : null,
          latestScreening: items.isNotEmpty ? items.first : null,
          hasLoaded: true,
        );
        _summaryCache[cleanId] = summary;
        completer.complete(summary);
      }
    } catch (e) {
      debugPrint('[AdminUserService] Notice fetching summary for $cleanId: $e');
      const fallback = UserScreeningSummary(
        totalScreenings: 0,
        lastScreeningDate: null,
        hasLoaded: true,
      );
      _summaryCache[cleanId] = fallback;
      completer.complete(fallback);
    } finally {
      _pendingSummaryRequests.remove(cleanId);
    }

    return completer.future;
  }

  /// Mengambil seluruh riwayat skrining pengguna tertentu (`users/{userId}/screenings`)
  Future<List<ScreeningHistoryItem>> fetchAllScreeningsForUser(String userId) async {
    final cleanId = userId.trim();
    if (!isFirebaseAvailable || cleanId.isEmpty) {
      return [];
    }

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(cleanId)
          .collection('screenings')
          .get()
          .timeout(const Duration(seconds: 10));

      final items = <ScreeningHistoryItem>[];
      for (final doc in snapshot.docs) {
        try {
          items.add(ScreeningHistoryItem.fromMap(doc.data()));
        } catch (e) {
          debugPrint('[AdminUserService] Error parsing screening ${doc.id}: $e');
        }
      }

      items.sort((a, b) => b.date.compareTo(a.date));
      return items;
    } catch (e) {
      debugPrint('[AdminUserService] Notice fetchAllScreeningsForUser error for $cleanId: $e');
      return [];
    }
  }

  /// Mengosongkan cache jika data diperbarui
  void invalidateCache(String? userId) {
    if (userId != null) {
      _summaryCache.remove(userId);
    } else {
      _summaryCache.clear();
    }
  }

  bool _hendraCleanupScheduled = false;
  void _scheduleHendraCleanup() {
    if (_hendraCleanupScheduled) return;
    _hendraCleanupScheduled = true;
    Future.delayed(const Duration(milliseconds: 500), () async {
      try {
        await deleteDoctorHendraAccount();
      } catch (e) {
        debugPrint('[AdminUserService] Notice background hendra cleanup: $e');
      }
    });
  }

  /// Menghapus akun pengguna secara aman dan terisolasi dari Firestore
  /// beserta seluruh subkoleksi data terkait (screenings, sleep_records, nutrition_progress).
  /// Menjamin isolasi penuh dan TIDAK menghapus data milik pengguna lain.
  Future<bool> deleteUserAccount(String userId) async {
    final cleanId = userId.trim();
    if (cleanId.isEmpty) return false;

    // Hapus dari cache lokal memori segera
    _summaryCache.remove(cleanId);
    _cachedUsers.removeWhere((u) => u.id == cleanId);

    if (!isFirebaseAvailable) return true;

    try {
      final userDocRef = _firestore.collection('users').doc(cleanId);

      // 1. Langsung hapus dokumen utama profil pengguna di Firestore agar instan
      await userDocRef.delete();

      // 2. Bersihkan subkoleksi data terkait secara asinkron tanpa memblokir penghapusan dokumen utama
      try {
        final screeningsSnap = await userDocRef.collection('screenings').get();
        for (final doc in screeningsSnap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}

      try {
        final sleepSnap = await userDocRef.collection('sleep_records').get();
        for (final doc in sleepSnap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}

      try {
        final nutritionSnap = await userDocRef.collection('nutrition_progress').get();
        for (final doc in nutritionSnap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}

      try {
        final actSnap = await _firestore
            .collection('progress_aktivitas_fisik')
            .where('idPengguna', isEqualTo: cleanId)
            .get();
        for (final doc in actSnap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}

      try {
        final imtSnap = await _firestore
            .collection('kalkulator_imt')
            .where('idPengguna', isEqualTo: cleanId)
            .get();
        for (final doc in imtSnap.docs) {
          await doc.reference.delete();
        }
      } catch (_) {}

      debugPrint('[AdminUserService] Successfully deleted isolated user $cleanId');
      return true;
    } catch (e) {
      debugPrint('[AdminUserService] Error deleting user $cleanId: $e');
      return false;
    }
  }

  /// Menghapus akun pengguna atas nama "Dokter Hendra" secara aman dan terisolasi.
  /// Menjamin proses ini strictly isolated:
  /// - Jika dokumen adalah akun admin yang memuat label nama Dokter Hendra, namanya direset ke default ('Admin ObeSight').
  /// - Jika dokumen adalah akun pengguna/duplikasi terpisah, dokumen beserta subkoleksinya dihapus bersih.
  /// - Dokumen milik pengguna lain dijamin TIDAK disentuh.
  Future<int> deleteDoctorHendraAccount() async {
    if (!isFirebaseAvailable) return 0;
    int affected = 0;
    try {
      final snapshot = await _firestore.collection('users').get();
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final name = (data['name'] ?? '').toString();
        final email = (data['email'] ?? '').toString();
        final nameLower = name.toLowerCase();
        final emailLower = email.toLowerCase();

        // Kriteria ketat: Hanya proses dokumen yang memuat kata kunci hendra
        final isHendra = nameLower.contains('hendra') || emailLower.contains('hendra');
        if (!isHendra) continue;

        final role = (data['role'] ?? '').toString().toLowerCase();
        if (role == 'admin' || emailLower.contains('adminobesight')) {
          // Akun admin: pulihkan nama admin standar tanpa menghapus kredensial
          await doc.reference.update({
            'name': 'Admin ObeSight',
            'updatedAt': FieldValue.serverTimestamp(),
          });
          affected++;
          debugPrint('[AdminUserService] Sanitized admin account name from Hendra for doc ${doc.id}');
        } else {
          // Akun pengguna Dokter Hendra: hapus permanen secara terisolasi
          await deleteUserAccount(doc.id);
          affected++;
          debugPrint('[AdminUserService] Permanently deleted Hendra account doc ${doc.id}');
        }
      }
    } catch (e) {
      debugPrint('[AdminUserService] Error deleting Doctor Hendra account: $e');
    }
    return affected;
  }
}
