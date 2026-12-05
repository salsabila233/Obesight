import 'dart:io';
import 'package:flutter/material.dart';
import '../../widgets/app_alert.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import 'edit_profile_screen.dart';

class ProfileScreen extends StatefulWidget {
  final UserModel user;

  const ProfileScreen({super.key, required this.user});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _authService = AuthService();
  late Map<String, String> _profileData;
  bool _isSyncingSatusehat = false;

  @override
  void initState() {
    super.initState();
    _loadProfileData();
    _authService.profileUpdateNotifier.addListener(_loadProfileData);
    _authService.fetchUserProfile(widget.user.id);
  }

  @override
  void dispose() {
    _authService.profileUpdateNotifier.removeListener(_loadProfileData);
    super.dispose();
  }

  /// Memuat data profil terbaru yang tersinkronisasi dengan akun pengguna
  void _loadProfileData() {
    if (mounted) {
      setState(() {
        _profileData = _authService.getUserProfile(widget.user.id);
      });
    }
  }

  /// Membuka Halaman Edit Profil dan menangani hasil kembalian
  Future<void> _openEditProfile() async {
    final updated = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          user: widget.user,
          initialProfile: _profileData,
        ),
      ),
    );

    // Jika profil berhasil diperbarui, muat ulang data dan tampilkan Snackbar hijau
    if (updated == true && mounted) {
      _loadProfileData();
      AppAlert.showSuccess(
        context,
        'Profil berhasil diperbarui!',
        duration: const Duration(seconds: 3),
      );
    }
  }

  /// Sinkronkan NIK pengguna secara manual ke backend SATUSEHAT Sandbox
  Future<void> _syncSatusehatManual({
    required String rawNik,
    required String name,
    required String gender,
    required String dob,
    required String phone,
    required String email,
    required String address,
    required String city,
  }) async {
    if (_isSyncingSatusehat) return;
    if (UserModel.validateNik(rawNik) != null) {
      AppAlert.showError(
        context,
        'Lengkapi NIK 16 digit terlebih dahulu melalui Edit Profil.',
      );
      return;
    }

    setState(() => _isSyncingSatusehat = true);
    final res = await _authService.syncPatientNikToSatusehat(
      userId: widget.user.id,
      nik: rawNik,
      name: name,
      gender: gender,
      dob: dob,
      phone: phone,
      email: email,
      address: address,
      city: city,
    );
    if (!mounted) return;
    setState(() => _isSyncingSatusehat = false);
    _loadProfileData();

    if (res.success) {
      AppAlert.showSuccess(
        context,
        'NIK terhubung ke SATUSEHAT Sandbox (IHS: ${res.ihsNumber ?? '-'})',
      );
    } else {
      AppAlert.showError(
        context,
        res.message.isNotEmpty
            ? res.message
            : 'Gagal menyinkronkan NIK ke SATUSEHAT Sandbox.',
      );
    }
  }

  /// Membangun widget avatar foto profil yang responsif terhadap perubahan
  Widget _buildAvatar() {
    final photoPath = _profileData['photo_path'];
    final isRemoved = _profileData['avatar'] == 'removed';

    // 1. Menggunakan file gambar hasil kamera/galeri atau network url jika ada
    if (!isRemoved && photoPath != null && photoPath.isNotEmpty) {
      if (photoPath.startsWith('http://') || photoPath.startsWith('https://')) {
        return Image.network(
          photoPath,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallbackAvatar(),
        );
      }
      if (File(photoPath).existsSync()) {
        return Image.file(
          File(photoPath),
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => _buildFallbackAvatar(),
        );
      }
    }

    // 2. Foto profil dihapus (menggunakan avatar ikon placeholder)
    if (isRemoved) {
      return _buildFallbackAvatar();
    }

    // 3. Menggunakan avatar default aplikasi
    return Image.asset(
      _profileData['avatar'] ?? 'assets/avatar_zahra.png',
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => _buildFallbackAvatar(),
    );
  }

  Widget _buildFallbackAvatar() {
    return Container(
      color: const Color(0xFFE2F1E8),
      child: const Icon(Icons.person, color: Color(0xFF246B4D), size: 36),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Sinkronisasi nama, email, dan tanggal bergabung dari data akun
    final profileNik = (_profileData['nik'] ?? '').trim();
    final rawNik = profileNik.isNotEmpty ? profileNik : widget.user.nik.trim();
    final nik = rawNik.isNotEmpty ? rawNik : 'NIK belum diisi';
    final name = (_profileData['name']?.trim().isNotEmpty == true)
        ? _profileData['name']!
        : widget.user.name;
    final email = (_profileData['email']?.trim().isNotEmpty == true)
        ? _profileData['email']!
        : widget.user.email;
    final dob = (_profileData['dob']?.trim().isNotEmpty == true)
        ? _profileData['dob']!
        : (widget.user.dob?.trim().isNotEmpty == true ? widget.user.dob! : 'Belum diisi');
    final rawProfileGender = (_profileData['gender']?.trim().isNotEmpty == true)
        ? _profileData['gender']!
        : widget.user.normalizedGender;
    final gender = rawProfileGender.trim().isNotEmpty ? rawProfileGender : 'Belum diisi';
    final phone = (_profileData['phone']?.trim().isNotEmpty == true)
        ? _profileData['phone']!
        : (widget.user.phone?.trim().isNotEmpty == true ? widget.user.phone! : 'Belum diisi');

    final provinsi = (_profileData['provinsi'] ?? widget.user.provinsi ?? '').toString().trim();
    final kabupatenKota = (_profileData['kabupatenKota'] ??
            _profileData['kota'] ??
            widget.user.kabupatenKota ??
            '')
        .toString()
        .trim();
    final kecamatan = (_profileData['kecamatan'] ?? widget.user.kecamatan ?? '').toString().trim();
    final alamatDetail = (_profileData['alamatDetail'] ?? widget.user.alamatDetail ?? '').toString().trim();
    final hasStructuredAddress =
        provinsi.isNotEmpty && kabupatenKota.isNotEmpty && kecamatan.isNotEmpty;

    final rawAddress = (_profileData['alamat'] ?? _profileData['address'] ?? widget.user.address ?? '').toString().trim();
    final address = hasStructuredAddress
        ? (alamatDetail.isNotEmpty
            ? '$alamatDetail, Kec. $kecamatan, $kabupatenKota, $provinsi'
            : 'Kec. $kecamatan, $kabupatenKota, $provinsi')
        : (rawAddress.isNotEmpty ? rawAddress : 'Alamat belum diisi');
    final joined = _profileData['joined'] ?? widget.user.joinedFormatted;

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerColor = isDark ? const Color(0xFF1E293B) : const Color(0xFF246B4D);
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF334155) : const Color(0xFFEAEFEA);

    return Scaffold(
      backgroundColor: headerColor,
      appBar: AppBar(
        backgroundColor: headerColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Profil Saya',
          style: GoogleFonts.poppins(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        centerTitle: true,
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF4F8F6),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Column(
            children: [
              // Card 1: Ringkasan Akun (Summary Card)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(color: cardBorder),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Avatar Pengguna dengan border & shadow serasi dengan Edit Profil
                        Container(
                          width: 80,
                          height: 80,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: const Color(0xFF246B4D), width: 3),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF246B4D).withValues(alpha: 0.2),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ClipOval(
                            child: _buildAvatar(),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: GoogleFonts.poppins(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                email,
                                style: GoogleFonts.poppins(
                                  fontSize: 12.5,
                                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                ),
                              ),
                              const SizedBox(height: 8),
                              // Informasi Tanggal Bergabung
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.calendar_today_rounded,
                                      size: 11,
                                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        joined,
                                        style: GoogleFonts.poppins(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Divider(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                      height: 1,
                    ),
                    const SizedBox(height: 14),

                    // Tombol Masuk ke Halaman Edit Profil
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: _openEditProfile,
                        icon: const Icon(Icons.edit_rounded, size: 16, color: Colors.white),
                        label: Text(
                          'Edit Profil',
                          style: GoogleFonts.poppins(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF246B4D),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Card 2: Informasi Pribadi Lengkap
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: isDark ? 0.2 : 0.04),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
                  border: Border.all(color: cardBorder),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE2F1E8),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.badge_outlined, size: 18, color: Color(0xFF246B4D)),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Informasi Pribadi',
                          style: GoogleFonts.poppins(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Divider(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                      height: 1,
                    ),
                    const SizedBox(height: 14),

                    _buildInfoRow(
                      isDark: isDark,
                      icon: Icons.badge_outlined,
                      iconBg: isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE8F5EE),
                      iconColor: const Color(0xFF246B4D),
                      label: 'NIK',
                      value: nik,
                    ),
                    _buildSatusehatRow(
                      isDark: isDark,
                      rawNik: rawNik,
                      name: name,
                      gender: rawProfileGender,
                      dob: dob,
                      phone: phone,
                      email: email,
                      address: (_profileData['alamat'] ?? widget.user.addressDisplay).toString(),
                      city: kabupatenKota,
                    ),
                    _buildInfoRow(
                      isDark: isDark,
                      icon: Icons.person_outline_rounded,
                      iconBg: isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9),
                      iconColor: const Color(0xFF64748B),
                      label: 'Nama Lengkap',
                      value: name,
                    ),
                    _buildInfoRow(
                      isDark: isDark,
                      icon: Icons.cake_outlined,
                      iconBg: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),
                      iconColor: const Color(0xFF0284C7),
                      label: 'Tanggal Lahir',
                      value: dob,
                    ),
                    _buildInfoRow(
                      isDark: isDark,
                      icon: Icons.wc_outlined,
                      iconBg: isDark ? const Color(0xFF4A1D36) : const Color(0xFFFCE7F3),
                      iconColor: const Color(0xFFDB2777),
                      label: 'Jenis Kelamin',
                      value: gender,
                    ),
                    _buildInfoRow(
                      isDark: isDark,
                      icon: Icons.mail_outline_rounded,
                      iconBg: isDark ? const Color(0xFF4A2A1A) : const Color(0xFFFFEDD5),
                      iconColor: const Color(0xFFEA580C),
                      label: 'Email',
                      value: email,
                    ),
                    _buildInfoRow(
                      isDark: isDark,
                      icon: Icons.phone_outlined,
                      iconBg: isDark ? const Color(0xFF133E2B) : const Color(0xFFDCFCE7),
                      iconColor: const Color(0xFF16A34A),
                      label: 'Telepon',
                      value: phone,
                    ),
                    if (hasStructuredAddress) ...[
                      _buildInfoRow(
                        isDark: isDark,
                        icon: Icons.map_outlined,
                        iconBg: isDark ? const Color(0xFF2C2A4A) : const Color(0xFFEDE9FE),
                        iconColor: const Color(0xFF8B5CF6),
                        label: 'Provinsi',
                        value: provinsi,
                      ),
                      _buildInfoRow(
                        isDark: isDark,
                        icon: Icons.location_city_rounded,
                        iconBg: isDark ? const Color(0xFF1E3A5F) : const Color(0xFFE0F2FE),
                        iconColor: const Color(0xFF0284C7),
                        label: 'Kabupaten/Kota',
                        value: kabupatenKota,
                      ),
                      _buildInfoRow(
                        isDark: isDark,
                        icon: Icons.place_outlined,
                        iconBg: isDark ? const Color(0xFF133E2B) : const Color(0xFFDCFCE7),
                        iconColor: const Color(0xFF16A34A),
                        label: 'Kecamatan',
                        value: kecamatan,
                        isLast: alamatDetail.isEmpty,
                      ),
                      if (alamatDetail.isNotEmpty)
                        _buildInfoRow(
                          isDark: isDark,
                          icon: Icons.home_outlined,
                          iconBg: isDark ? const Color(0xFF2C2A4A) : const Color(0xFFEDE9FE),
                          iconColor: const Color(0xFF8B5CF6),
                          label: 'Detail Alamat',
                          value: alamatDetail,
                          isLast: true,
                        ),
                    ] else ...[
                      _buildInfoRow(
                        isDark: isDark,
                        icon: Icons.location_on_outlined,
                        iconBg: isDark ? const Color(0xFF2C2A4A) : const Color(0xFFEDE9FE),
                        iconColor: const Color(0xFF8B5CF6),
                        label: 'Alamat',
                        value: address,
                        isLast: true,
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSatusehatRow({
    required bool isDark,
    required String rawNik,
    required String name,
    required String gender,
    required String dob,
    required String phone,
    required String email,
    required String address,
    required String city,
  }) {
    final ihs = (_profileData['satusehatIhsNumber'] ?? widget.user.satusehatIhsNumber ?? '').trim();
    final isLinked = ihs.isNotEmpty;
    final hasValidNik = UserModel.validateNik(rawNik) == null;

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isLinked
                  ? (isDark ? const Color(0xFF143326) : const Color(0xFFDCFCE7))
                  : (isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              isLinked ? Icons.verified_user_rounded : Icons.cloud_sync_outlined,
              size: 17,
              color: isLinked ? const Color(0xFF16A34A) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'SATUSEHAT',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: isLinked
                  ? Text(
                      'IHS: $ihs',
                      textAlign: TextAlign.right,
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF16A34A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  : InkWell(
                      onTap: (hasValidNik && !_isSyncingSatusehat)
                          ? () => _syncSatusehatManual(
                                rawNik: rawNik,
                                name: name,
                                gender: gender,
                                dob: dob,
                                phone: phone,
                                email: email,
                                address: address,
                                city: city,
                              )
                          : null,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: hasValidNik
                              ? (isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE8F5EE))
                              : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _isSyncingSatusehat
                              ? 'Menyinkronkan...'
                              : (hasValidNik ? 'Hubungkan Sandbox' : 'Menunggu NIK'),
                          style: GoogleFonts.poppins(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: hasValidNik
                                ? const Color(0xFF246B4D)
                                : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                          ),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoRow({
    required bool isDark,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String label,
    required String value,
    bool isLast = false,
  }) {
    final isUnset = value == 'Alamat belum diisi' ||
        value == 'NIK belum diisi' ||
        value.isEmpty ||
        value == '-';
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 17, color: iconColor),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isUnset
                    ? (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
                    : (isDark ? Colors.white : const Color(0xFF0F172A)),
                fontStyle: isUnset ? FontStyle.italic : FontStyle.normal,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
