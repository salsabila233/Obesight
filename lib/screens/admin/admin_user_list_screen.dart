import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/user_model.dart';
import '../../services/admin_user_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/admin_capsule_bottom_nav.dart';
import '../home/admin_home_screen.dart';
import 'admin_login_screen.dart';
import 'admin_user_screening_detail_screen.dart';
import '../../widgets/app_alert.dart';

class AdminUserListScreen extends StatefulWidget {
  final bool isEmbedded;
  final VoidCallback? onBackToHome;
  final ValueChanged<int>? onTabSelected;

  const AdminUserListScreen({
    super.key,
    this.isEmbedded = false,
    this.onBackToHome,
    this.onTabSelected,
  });

  @override
  State<AdminUserListScreen> createState() => _AdminUserListScreenState();
}

class _AdminUserListScreenState extends State<AdminUserListScreen> {
  final _adminUserService = AdminUserService.instance;
  final _searchController = TextEditingController();
  final Set<String> _locallyDeletedUserIds = {};
  String _searchQuery = '';
  late Stream<List<UserModel>> _usersStream;
  bool _hasRetriedAdminAuth = false;

  @override
  void initState() {
    super.initState();
    _usersStream = _createUsersStream();
    _ensureAdminAuthAndRefreshIfNeeded();
  }

  Stream<List<UserModel>> _createUsersStream() {
    if (Firebase.apps.isNotEmpty) {
      return FirebaseFirestore.instance
          .collection('users')
          .snapshots()
          .map(AdminUserService.parseNonAdminSnapshot);
    }
    return _adminUserService.streamUsers(excludeAdmins: true);
  }

  Future<void> _ensureAdminAuthAndRefreshIfNeeded() async {
    if (Firebase.apps.isEmpty) return;
    final fbUser = FirebaseAuth.instance.currentUser;
    final email = (fbUser?.email ?? '').trim().toLowerCase();
    final isKnownAdminEmail =
        email == 'adminobesight@gmail.com' || email == 'admin@obesight.com';
    if (fbUser == null || fbUser.isAnonymous || !isKnownAdminEmail) {
      await AuthService().ensureAdminFirebaseSession();
      if (mounted) {
        setState(() {
          _usersStream = _createUsersStream();
        });
      }
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _handleBack() {
    if (widget.onBackToHome != null) {
      widget.onBackToHome!();
    } else if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _confirmDeleteUser(UserModel user) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final displayName =
        user.name.trim().isNotEmpty ? user.name.trim() : 'Pengguna ObeSight';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFFECACA), width: 1.5),
              ),
              child: const Icon(
                Icons.delete_forever_rounded,
                color: Color(0xFFDC2626),
                size: 30,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Hapus Akun Pengguna?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Apakah kamu yakin ingin menghapus akun "$displayName"? Seluruh data riwayat skrining dan catatan kesehatannya akan dihapus secara permanen.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color:
                    isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            if (user.email.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  user.email,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFDC2626),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(false),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      side: BorderSide(
                        color: isDark
                            ? const Color(0xFF475569)
                            : const Color(0xFFCBD5E1),
                      ),
                    ),
                    child: Text(
                      'Batal',
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(ctx).pop(true),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFDC2626),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Hapus',
                      style: GoogleFonts.poppins(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );

    if (confirmed == true && mounted) {
      final userId = user.id;

      // 1. Langsung perbarui state lokal seketika agar item otomatis hilang dari layar tanpa menunggu
      setState(() {
        _locallyDeletedUserIds.add(userId);
      });

      bool success = false;
      try {
        if (Firebase.apps.isNotEmpty) {
          // 2. Jalankan perintah penghapusan dokumen langsung ke Firestore
          await FirebaseFirestore.instance
              .collection('users')
              .doc(userId)
              .delete();
        }
        // 3. Jalankan juga pembersihan akun dan subkoleksi melalui AdminUserService
        success = await _adminUserService.deleteUserAccount(userId);
      } catch (e) {
        debugPrint('[AdminUserListScreen] Error deleting user $userId from Firestore: $e');
        success = await _adminUserService.deleteUserAccount(userId);
      }

      if (mounted) {
        if (success) {
          AppAlert.showSuccess(
            context,
            'Akun pengguna berhasil dihapus',
          );
        } else {
          // Jika gagal, kembalikan user ke daftar tampilan
          setState(() {
            _locallyDeletedUserIds.remove(userId);
          });
          AppAlert.showError(
            context,
            'Gagal menghapus akun pengguna.',
          );
        }
      }
    }
  }

  void _handleNavTap(int index) {
    if (index == 1) return; // Sudah di tab Pengguna
    if (widget.onTabSelected != null) {
      widget.onTabSelected!(index);
      return;
    }
    if (index == 0 && widget.onBackToHome != null) {
      widget.onBackToHome!();
      return;
    }
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop(index);
    } else {
      final currentUser = AuthService().currentUser ??
          const UserModel(
            id: 'admin',
            name: 'Admin',
            email: 'admin@obesight.com',
            username: 'admin',
            role: UserRole.admin,
          );
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (context) => AdminHomeScreen(
            user: currentUser,
            initialIndex: index,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const sageGreen = Color(
      0xFF246B4D,
    ); // Warna hijau selaras dengan Navbar Obesight (0xFF246B4D)

    final bodyContent = Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : Colors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: Column(
          children: [
            // 1. Search Bar "Cari" di pojok kanan atas (Persis Screenshot Referensi)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
              child: Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 175,
                  height: 34,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFF64748B),
                      width: 1.0,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.search_rounded,
                        size: 16,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val;
                            });
                          },
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                          decoration: InputDecoration(
                            hintText: 'Cari',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                            ),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            errorBorder: InputBorder.none,
                            focusedErrorBorder: InputBorder.none,
                            disabledBorder: InputBorder.none,
                            filled: false,
                            fillColor: Colors.transparent,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                      if (_searchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() {
                              _searchQuery = '';
                            });
                          },
                          child: const Icon(
                            Icons.close_rounded,
                            size: 14,
                            color: Color(0xFF64748B),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),

            // 2. Daftar Pengguna dari Stream Firestore Realtime
            Expanded(
              child: StreamBuilder<List<UserModel>>(
                stream: _usersStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const Center(
                      child: CircularProgressIndicator(
                        valueColor: AlwaysStoppedAnimation<Color>(sageGreen),
                      ),
                    );
                  }

                  if (snapshot.hasError) {
                    if (!_hasRetriedAdminAuth) {
                      _hasRetriedAdminAuth = true;
                      WidgetsBinding.instance.addPostFrameCallback((_) async {
                        await AuthService().ensureAdminFirebaseSession();
                        if (mounted) {
                          setState(() {
                            _usersStream = _createUsersStream();
                          });
                        }
                      });
                    }
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 44,
                              color: Color(0xFFEF4444),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Gagal memuat data pengguna dari Firestore.',
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              () {
                                final fbEmail = Firebase.apps.isNotEmpty
                                    ? (FirebaseAuth.instance.currentUser?.email ?? 'Belum login FirebaseAuth')
                                    : 'Offline';
                                final authErr = AuthService().lastAdminAuthError;
                                final diag = authErr != null
                                    ? '\nAuth: $fbEmail | $authErr'
                                    : '\nAuth: $fbEmail';
                                return 'Pastikan koneksi internet aktif dan hak akses admin valid.\n(${snapshot.error})$diag';
                              }(),
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () async {
                                    _adminUserService.invalidateCache(null);
                                    await AuthService().ensureAdminFirebaseSession();
                                    await _adminUserService.fetchUsers();
                                    if (mounted) {
                                      setState(() {
                                        _usersStream = _createUsersStream();
                                      });
                                    }
                                  },
                                  icon: const Icon(Icons.refresh_rounded, size: 14),
                                  label: Text(
                                    'Muat Ulang',
                                    style: GoogleFonts.poppins(fontSize: 12),
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: sageGreen,
                                    side: const BorderSide(color: sageGreen),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                                if (Firebase.apps.isNotEmpty &&
                                    FirebaseAuth.instance.currentUser == null)
                                  ElevatedButton.icon(
                                    onPressed: () async {
                                      final navigator = Navigator.of(context);
                                      await AuthService().logout();
                                      if (!mounted) return;
                                      navigator.pushAndRemoveUntil(
                                        MaterialPageRoute(
                                          builder: (_) => const AdminLoginScreen(),
                                        ),
                                        (route) => false,
                                      );
                                    },
                                    icon: const Icon(Icons.login_rounded, size: 14),
                                    label: Text(
                                      'Login Ulang Admin',
                                      style: GoogleFonts.poppins(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: sageGreen,
                                      foregroundColor: Colors.white,
                                      elevation: 0,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  final rawUsers = snapshot.data ?? [];
                  final allUsers = rawUsers.where((u) {
                    if (_locallyDeletedUserIds.contains(u.id)) return false;
                    final emailLower = u.email.toLowerCase();
                    final nameLower = u.name.toLowerCase();
                    // Saring akun Dokter Hendra
                    if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
                      return false;
                    }
                    // Filter/kecualikan seluruh akun admin (role admin, isAdmin true, email admin)
                    final isAdmin = u.isAdmin ||
                        u.role == UserRole.admin ||
                        emailLower == 'adminobesight@gmail.com' ||
                        emailLower.contains('adminobesight') ||
                        emailLower == 'admin@obesight.com';
                    return !isAdmin;
                  }).toList();

                  final query = _searchQuery.trim().toLowerCase();

                  final filteredUsers = allUsers.where((u) {
                    if (query.isEmpty) return true;
                    final emailLower = u.email.toLowerCase();
                    final nameMatch = u.name.toLowerCase().contains(query);
                    final emailMatch = emailLower.contains(query);
                    final phoneMatch =
                        u.phone != null && u.phone!.contains(query);
                    final usernameMatch =
                        u.username.toLowerCase().contains(query);
                    final addressMatch =
                        u.addressDisplay.toLowerCase().contains(query);
                    return nameMatch ||
                        emailMatch ||
                        phoneMatch ||
                        usernameMatch ||
                        addressMatch;
                  }).toList();

                  if (filteredUsers.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(32.0),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.search_off_rounded,
                              size: 44,
                              color: Color(0xFF94A3B8),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              query.isEmpty
                                  ? 'Belum ada pengguna terdaftar'
                                  : 'Pengguna "$query" tidak ditemukan',
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return RefreshIndicator(
                    color: sageGreen,
                    onRefresh: () async {
                      _adminUserService.invalidateCache(null);
                      await _adminUserService.fetchUsers();
                      if (mounted) setState(() {});
                    },
                    child: ListView.builder(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: const EdgeInsets.fromLTRB(
                        16,
                        4,
                        16,
                        110,
                      ),
                      itemCount: filteredUsers.length,
                      itemBuilder: (context, index) {
                        final user = filteredUsers[index];
                        return _AdminUserCardItem(
                          user: user,
                          onTap: () async {
                            final result =
                                await Navigator.of(context).push<dynamic>(
                              MaterialPageRoute(
                                builder: (context) =>
                                    AdminUserScreeningDetailScreen(
                                      userId: user.id,
                                      initialUser: user,
                                    ),
                              ),
                            );
                            if (mounted) {
                              setState(() {});
                            }
                            if (result is int && mounted) {
                              _handleNavTap(result);
                            }
                          },
                          onDelete: () => _confirmDeleteUser(user),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (widget.isEmbedded) {
      return Container(color: sageGreen, child: bodyContent);
    }

    return Scaffold(
      backgroundColor: sageGreen,
      extendBody: true,
      appBar: AppBar(
        backgroundColor: sageGreen,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
            size: 18,
          ),
          onPressed: _handleBack,
        ),
        title: Text(
          'Pengguna',
          style: GoogleFonts.poppins(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
      body: bodyContent,
      bottomNavigationBar: AdminCapsuleBottomNav(
        currentIndex: 1,
        onTap: _handleNavTap,
      ),
    );
  }
}

// =============================================================================
// KARTU PENGGUNA (Identik dengan Desain Screenshot Obesight)
// =============================================================================
class _AdminUserCardItem extends StatelessWidget {
  final UserModel user;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _AdminUserCardItem({
    required this.user,
    required this.onTap,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return StreamBuilder<UserScreeningSummary>(
      stream: AdminUserService.instance.streamUserScreeningSummary(user.id),
      initialData: AdminUserService.instance.getImmediateCachedSummary(user.id) ??
          const UserScreeningSummary(),
      builder: (context, snapshot) {
        final summary = snapshot.data ?? const UserScreeningSummary();

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(20),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // 1. BAGIAN KIRI: Foto Profil Pengguna
                    _buildAvatar(user),

                    const SizedBox(width: 12),

                    // 2. BAGIAN TENGAH: Nama, Email, Nomor Telepon, Gender • Usia
                    Expanded(
                      flex: 10,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              if (user.isAdmin) ...[
                                Container(
                                  margin: const EdgeInsets.only(right: 6),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1E3A2F)
                                        : const Color(0xFFE8F5EE),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF34D399)
                                          : const Color(0xFF246B4D),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Text(
                                    'Admin',
                                    style: GoogleFonts.poppins(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                      color: isDark
                                          ? const Color(0xFF6EE7B7)
                                          : const Color(0xFF267352),
                                    ),
                                  ),
                                ),
                              ],
                              Expanded(
                                child: Text(
                                  user.name.isNotEmpty
                                      ? user.name
                                      : 'Pengguna ObeSight',
                                  style: GoogleFonts.poppins(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 1),
                          Text(
                            user.email.isNotEmpty
                                ? user.email
                                : 'Email belum diisi',
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                              decoration: TextDecoration.underline,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            (user.phone != null &&
                                    user.phone!.trim().isNotEmpty)
                                ? user.phone!.trim()
                                : '-',
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w500,
                              color: isDark
                                  ? const Color(0xFFCBD5E1)
                                  : const Color(0xFF334155),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            user.genderAndAgeDotFormatted != '--'
                                ? user.genderAndAgeDotFormatted
                                : (user.isAdmin ? 'Administrator' : '-'),
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              color: isDark
                                  ? const Color(0xFFCBD5E1)
                                  : const Color(0xFF334155),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 3),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.location_on_outlined,
                                size: 11,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                              ),
                              const SizedBox(width: 3),
                              Expanded(
                                child: Text(
                                  user.addressDisplay,
                                  style: GoogleFonts.poppins(
                                    fontSize: 10,
                                    color: user.addressDisplay != 'Alamat belum diisi'
                                        ? (isDark
                                            ? const Color(0xFFCBD5E1)
                                            : const Color(0xFF334155))
                                        : const Color(0xFF94A3B8),
                                    fontStyle: user.addressDisplay != 'Alamat belum diisi'
                                        ? FontStyle.normal
                                        : FontStyle.italic,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Garis Pembatas Vertikal
                    Container(
                      width: 1,
                      height: 74,
                      color: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                    ),

                    // 3. BAGIAN KANAN: Bergabung, Total Skrining, Skrining Terakhir
                    Expanded(
                      flex: 9,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildRightMetricItem(
                            isDark: isDark,
                            icon: Icons.calendar_today_outlined,
                            label: 'Bergabung',
                            value: user.joinedFormatted != 'Belum tersedia'
                                ? user.joinedFormatted
                                : '-',
                          ),
                          const SizedBox(height: 5),
                          _buildRightMetricItem(
                            isDark: isDark,
                            icon: Icons.stacked_line_chart_rounded,
                            label: 'Total Skrining',
                            value: summary.totalScreenings > 0
                                ? summary.formattedTotal
                                : '0 kali',
                          ),
                          const SizedBox(height: 5),
                          _buildRightMetricItem(
                            isDark: isDark,
                            icon: Icons.access_time_rounded,
                            label: 'Skrining Terakhir',
                            value: summary.lastScreeningDate != null
                                ? summary.formattedLastDateShort
                                : '-',
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(width: 6),

                    // 4. BAGIAN AKSI: Tombol Hapus Pengguna & Chevron Detail
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Tooltip(
                          message: 'Hapus Pengguna',
                          child: IconButton(
                            onPressed: onDelete,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                            splashRadius: 20,
                            icon: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF450A0A)
                                    : const Color(0xFFFEE2E2),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                color: Color(0xFFDC2626),
                                size: 16,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF0F172A),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildRightMetricItem({
    required bool isDark,
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 11, color: const Color(0xFF3B82F6)),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: GoogleFonts.poppins(
                  fontSize: 8,
                  color: const Color(0xFF94A3B8),
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                value,
                style: GoogleFonts.poppins(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                  height: 1.1,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildAvatar(UserModel user) {
    final photo = user.avatarUrl ?? user.photoPath;

    if (photo != null &&
        (photo.startsWith('http://') || photo.startsWith('https://'))) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.network(
          photo,
          width: 58,
          height: 68,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              _buildPlaceholderAvatar(user),
        ),
      );
    } else if (photo != null && photo.startsWith('assets/')) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.asset(
          photo,
          width: 58,
          height: 68,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) =>
              _buildPlaceholderAvatar(user),
        ),
      );
    }

    return _buildPlaceholderAvatar(user);
  }

  Widget _buildPlaceholderAvatar(UserModel user) {
    return Container(
      width: 58,
      height: 68,
      decoration: BoxDecoration(
        color: user.isAdmin
            ? const Color(0xFFE8F5EE)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: user.isAdmin
              ? const Color(0xFF246B4D).withValues(alpha: 0.3)
              : const Color(0xFFCBD5E1),
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: Icon(
        user.isAdmin
            ? Icons.admin_panel_settings_rounded
            : Icons.person_rounded,
        size: 32,
        color: user.isAdmin
            ? const Color(0xFF267352)
            : const Color(0xFF64748B),
      ),
    );
  }
}
