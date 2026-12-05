import 'dart:async';
import 'package:flutter/material.dart';
import '../../widgets/app_alert.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/satusehat_service.dart';
import '../../theme/app_colors.dart';
import '../../widgets/wilayah_dropdown_section.dart';
import '../home/admin_home_screen.dart';
import '../home/user_home_screen.dart';
import '../skrining/skrining_landing_screen.dart';

class CompleteProfileScreen extends StatefulWidget {
  final UserModel user;
  final bool isGatedFlow; // Jika true, diarahkan langsung ke skrining setelah simpan
  final bool redirectToHomeAfterSave; // Jika true, langsung arahkan ke beranda setelah simpan

  const CompleteProfileScreen({
    super.key,
    required this.user,
    this.isGatedFlow = false,
    this.redirectToHomeAfterSave = true,
  });

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();

  late TextEditingController _nikController;
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  late TextEditingController _dobController;
  late TextEditingController _phoneController;
  late TextEditingController _alamatDetailController;

  WilayahSelection _wilayahSelection = const WilayahSelection();
  String? _initialProvinsiId;
  String? _initialProvinsiName;
  String? _initialKabupatenKotaId;
  String? _initialKabupatenKotaName;
  String? _initialKecamatanId;
  String? _initialKecamatanName;
  String? _selectedGender;
  bool _isLoading = false;

  final List<String> _months = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
  ];

  @override
  void initState() {
    super.initState();
    final profile = _authService.getUserProfile(widget.user.id);

    final initialNik = widget.user.nik.trim().isNotEmpty
        ? widget.user.nik.trim()
        : (profile['nik']?.trim() ?? '');
    final initialName = widget.user.name.isNotEmpty && widget.user.name != 'Pengguna ObeSight'
        ? widget.user.name
        : (profile['name']?.isNotEmpty == true ? profile['name']! : widget.user.name);
    final initialEmail = widget.user.email.isNotEmpty
        ? widget.user.email
        : (profile['email']?.isNotEmpty == true ? profile['email']! : widget.user.email);
    final initialDob = (profile['dob']?.isNotEmpty == true)
        ? profile['dob']!
        : (widget.user.dob ?? '');
    final initialPhone = (profile['phone']?.isNotEmpty == true)
        ? profile['phone']!
        : (widget.user.phone ?? '');
    final initialAlamatDetail = (profile['alamatDetail']?.isNotEmpty == true)
        ? profile['alamatDetail']!
        : (widget.user.alamatDetail ?? '');

    _initialProvinsiId = (widget.user.provinsiId?.trim().isNotEmpty == true)
        ? widget.user.provinsiId!.trim()
        : profile['provinsiId'];
    _initialProvinsiName = (widget.user.provinsi?.trim().isNotEmpty == true)
        ? widget.user.provinsi!.trim()
        : profile['provinsi'];
    _initialKabupatenKotaId = (widget.user.kabupatenKotaId?.trim().isNotEmpty == true)
        ? widget.user.kabupatenKotaId!.trim()
        : profile['kabupatenKotaId'];
    _initialKabupatenKotaName = (widget.user.kabupatenKota?.trim().isNotEmpty == true)
        ? widget.user.kabupatenKota!.trim()
        : (profile['kabupatenKota']?.isNotEmpty == true ? profile['kabupatenKota'] : profile['kota']);
    _initialKecamatanId = (widget.user.kecamatanId?.trim().isNotEmpty == true)
        ? widget.user.kecamatanId!.trim()
        : profile['kecamatanId'];
    _initialKecamatanName = (widget.user.kecamatan?.trim().isNotEmpty == true)
        ? widget.user.kecamatan!.trim()
        : profile['kecamatan'];

    _nikController = TextEditingController(text: initialNik);
    _nameController = TextEditingController(text: initialName);
    _emailController = TextEditingController(text: initialEmail);
    _dobController = TextEditingController(text: initialDob);
    _phoneController = TextEditingController(text: initialPhone);
    _alamatDetailController = TextEditingController(text: initialAlamatDetail);

    // Pilihan Jenis Kelamin harus sama-sama belum terpilih secara default jika belum ditentukan.
    // Jangan otomatis menetapkan jenis kelamin Perempuan jika profil belum memilihnya.
    final rawGender = (widget.user.gender != null && widget.user.gender!.trim().isNotEmpty)
        ? widget.user.normalizedGender
        : (profile['gender']?.trim().isNotEmpty == true ? profile['gender']!.trim() : null);
    if (rawGender != null && (rawGender == 'Perempuan' || rawGender == 'Laki-laki')) {
      _selectedGender = rawGender;
    } else {
      _selectedGender = null;
    }
  }

  @override
  void dispose() {
    _nikController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _dobController.dispose();
    _phoneController.dispose();
    _alamatDetailController.dispose();
    super.dispose();
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final initialDate = DateTime(2003, 7, 12);
    final firstDate = DateTime(1920);
    final lastDate = now;

    final isDark = Theme.of(context).brightness == Brightness.dark;

    final picked = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstDate,
      lastDate: lastDate,
      builder: (context, child) {
        return Theme(
          data: isDark
              ? ThemeData.dark().copyWith(
                  colorScheme: const ColorScheme.dark(
                    primary: AppColors.primaryGreen,
                    onPrimary: Colors.white,
                    surface: Color(0xFF1E293B),
                    onSurface: Colors.white,
                  ),
                  dialogTheme: const DialogThemeData(backgroundColor: Color(0xFF1E293B)),
                )
              : ThemeData.light().copyWith(
                  colorScheme: const ColorScheme.light(
                    primary: AppColors.primaryGreen,
                    onPrimary: Colors.white,
                    surface: Colors.white,
                    onSurface: Color(0xFF0F172A),
                  ),
                ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      final formatted = '${picked.day} ${_months[picked.month - 1]} ${picked.year}';
      setState(() {
        _dobController.text = formatted;
      });
    }
  }

  Future<void> _handleSave() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    if (_dobController.text.trim().isEmpty) {
      AppAlert.showError(
        context,
        'Silakan pilih Tanggal Lahir terlebih dahulu',
      );
      return;
    }

    if (_selectedGender == null || _selectedGender!.isEmpty) {
      AppAlert.showError(
        context,
        'Silakan pilih Jenis Kelamin terlebih dahulu',
      );
      return;
    }

    if (!_wilayahSelection.isComplete) {
      AppAlert.showError(
        context,
        'Silakan pilih Provinsi, Kabupaten/Kota, dan Kecamatan tempat tinggal secara lengkap',
      );
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final nik = _nikController.text.trim();
    final name = _nameController.text.trim();
    final dob = _dobController.text.trim();
    final gender = _selectedGender!;
    final phone = _phoneController.text.trim();
    final alamatDetail = _alamatDetailController.text.trim();
    final wilayahAddress = _wilayahSelection.formattedAddress;
    final address = alamatDetail.isNotEmpty
        ? (wilayahAddress.isNotEmpty ? '$alamatDetail, $wilayahAddress' : alamatDetail)
        : wilayahAddress;

    // 1. Simpan secara asinkron ke AuthService & Cloud Firestore users/{uid}
    await _authService.updateUserProfile(
      userId: widget.user.id,
      nik: nik,
      name: name,
      dob: dob,
      gender: gender,
      phone: phone,
      provinsi: _wilayahSelection.provinsiName,
      provinsiId: _wilayahSelection.provinsiId,
      kabupatenKota: _wilayahSelection.kabupatenKotaName,
      kabupatenKotaId: _wilayahSelection.kabupatenKotaId,
      kecamatan: _wilayahSelection.kecamatanName,
      kecamatanId: _wilayahSelection.kecamatanId,
      alamatDetail: alamatDetail,
      address: address,
    );

    // 1b. Alur B SATUSEHAT Sandbox: daftarkan/sinkronkan NIK ke resource Patient lewat backend
    SatuSehatSyncResult? satusehatResult;
    final syncFuture = _authService.syncPatientNikToSatusehat(
      userId: widget.user.id,
      nik: nik,
      name: name,
      gender: gender,
      dob: dob,
      phone: phone,
      email: _emailController.text.trim(),
      address: address,
      city: _wilayahSelection.kabupatenKotaName,
    );
    if (SatuSehatService.instance.testTransportOverride != null) {
      satusehatResult = await syncFuture;
    } else {
      unawaited(syncFuture);
    }

    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });

    final updatedUser = widget.user.copyWith(
      nik: nik,
      name: name,
      dob: dob,
      gender: gender,
      phone: phone,
      provinsi: _wilayahSelection.provinsiName,
      provinsiId: _wilayahSelection.provinsiId,
      kabupatenKota: _wilayahSelection.kabupatenKotaName,
      kabupatenKotaId: _wilayahSelection.kabupatenKotaId,
      kecamatan: _wilayahSelection.kecamatanName,
      kecamatanId: _wilayahSelection.kecamatanId,
      alamatDetail: alamatDetail.isNotEmpty ? alamatDetail : null,
      address: address,
      satusehatIhsNumber: satusehatResult?.ihsNumber,
      satusehatStatus: satusehatResult?.status,
      satusehatMessage: satusehatResult?.message,
      isBiodataComplete: true,
    );

    // 2. Tampilkan notifikasi sukses sebelum berpindah halaman
    AppAlert.showSuccess(
      context,
      'Berhasil menyimpan profil',
      duration: const Duration(seconds: 2),
    );

    await Future.delayed(const Duration(milliseconds: 300));
    if (!mounted) return;

    // 3. Arahkan pengguna dengan aman (mencegah bug layar hitam yang timbul akibat pop ke rute kosong)
    if (widget.isGatedFlow) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => SkriningLandingScreen(user: updatedUser),
        ),
      );
    } else {
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(
          builder: (_) => updatedUser.isAdmin
              ? AdminHomeScreen(user: updatedUser)
              : UserHomeScreen(user: updatedUser),
        ),
        (route) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerColor = isDark ? const Color(0xFF1E293B) : const Color(0xFF246B4D);
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).pop();
        } else {
          Navigator.of(context).pushAndRemoveUntil(
            MaterialPageRoute(
              builder: (_) => widget.user.isAdmin
                  ? AdminHomeScreen(user: widget.user)
                  : UserHomeScreen(user: widget.user),
            ),
            (route) => false,
          );
        }
      },
      child: Scaffold(
        backgroundColor: headerColor,
      appBar: AppBar(
        backgroundColor: headerColor,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
          onPressed: () {
            if (Navigator.of(context).canPop()) {
              Navigator.of(context).pop();
            } else {
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(
                  builder: (_) => widget.user.isAdmin
                      ? AdminHomeScreen(user: widget.user)
                      : UserHomeScreen(user: widget.user),
                ),
                (route) => false,
              );
            }
          },
        ),
        title: Text(
          'Lengkapi Profil',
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
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info Banner tentang Gating Skrining
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : const Color(0xFFE8F5EE),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF246B4D).withValues(alpha: isDark ? 0.4 : 0.25),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFF246B4D).withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.verified_user_rounded,
                          color: Color(0xFF246B4D),
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Persyaratan Skrining Obesitas',
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : const Color(0xFF1E4534),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Mohon lengkapi NIK (16 digit), Tanggal Lahir, Jenis Kelamin, Nomor Telepon, dan Alamat agar profil dan perhitungan risiko obesitas Anda tersimpan secara akurat.',
                              style: GoogleFonts.poppins(
                                fontSize: 12,
                                color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF2D5A45),
                                height: 1.4,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Form Container Card
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: cardColor,
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: cardBorder),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Field 0: NIK (Wajib 16 digit angka)
                      Row(
                        children: [
                          Text(
                            'NIK',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text('*', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _nikController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(16),
                        ],
                        style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
                        decoration: InputDecoration(
                          hintText: 'Contoh: 3515123456789012',
                          prefixIcon: Icon(Icons.badge_outlined, color: textMuted, size: 20),
                        ),
                        validator: UserModel.validateNik,
                      ),

                      const SizedBox(height: 18),

                      // Field 1: Nama Lengkap
                      Text(
                        'Nama Lengkap',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _nameController,
                        style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
                        decoration: InputDecoration(
                          hintText: 'Masukkan nama lengkap',
                          prefixIcon: Icon(Icons.person_outline_rounded, color: textMuted, size: 20),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nama lengkap tidak boleh kosong';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 18),

                      // Field 2: Email (Informasi Akun)
                      Text(
                        'Alamat Email',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _emailController,
                        readOnly: true,
                        style: GoogleFonts.poppins(fontSize: 13.5, color: textMuted),
                        decoration: InputDecoration(
                          hintText: 'Email terdaftar',
                          prefixIcon: Icon(Icons.email_outlined, color: textMuted, size: 20),
                          filled: true,
                          fillColor: isDark ? const Color(0xFF0F172A).withValues(alpha: 0.5) : const Color(0xFFF1F5F9),
                        ),
                      ),

                      const SizedBox(height: 18),

                      // Field 3: Tanggal Lahir (Wajib Gating)
                      Row(
                        children: [
                          Text(
                            'Tanggal Lahir',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text('*', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _pickDate(context),
                        child: AbsorbPointer(
                          child: TextFormField(
                            controller: _dobController,
                            style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
                            decoration: InputDecoration(
                              hintText: 'Contoh: 12 Juli 2003',
                              prefixIcon: Icon(Icons.calendar_today_rounded, color: textMuted, size: 20),
                              suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded, color: Color(0xFF246B4D)),
                            ),
                            validator: (value) {
                              if (value == null || value.trim().isEmpty) {
                                return 'Tanggal lahir wajib diisi';
                              }
                              return null;
                            },
                          ),
                        ),
                      ),

                      const SizedBox(height: 18),

                      // Field 4: Jenis Kelamin (Wajib Gating)
                      Row(
                        children: [
                          Text(
                            'Jenis Kelamin',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text('*', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: _buildGenderOption(
                              label: 'Laki-laki',
                              icon: Icons.male_rounded,
                              isSelected: _selectedGender == 'Laki-laki',
                              onTap: () => setState(() => _selectedGender = 'Laki-laki'),
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: _buildGenderOption(
                              label: 'Perempuan',
                              icon: Icons.female_rounded,
                              isSelected: _selectedGender == 'Perempuan',
                              onTap: () => setState(() => _selectedGender = 'Perempuan'),
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // Field 5: Nomor Telepon (Wajib Gating)
                      Row(
                        children: [
                          Text(
                            'Nomor Telepon',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: textDark,
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Text('*', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
                        decoration: InputDecoration(
                          hintText: 'Contoh: 081234567890',
                          prefixIcon: Icon(Icons.phone_outlined, color: textMuted, size: 20),
                        ),
                        validator: (value) {
                          if (value == null || value.trim().isEmpty) {
                            return 'Nomor telepon wajib diisi';
                          }
                          if (value.trim().length < 9) {
                            return 'Nomor telepon minimal 9 digit';
                          }
                          return null;
                        },
                      ),

                      const SizedBox(height: 18),

                      // Field 6: Sistem Dropdown Wilayah (Provinsi, Kab/Kota, Kecamatan)
                      WilayahDropdownSection(
                        initialProvinsiId: _initialProvinsiId,
                        initialProvinsiName: _initialProvinsiName,
                        initialKabupatenKotaId: _initialKabupatenKotaId,
                        initialKabupatenKotaName: _initialKabupatenKotaName,
                        initialKecamatanId: _initialKecamatanId,
                        initialKecamatanName: _initialKecamatanName,
                        isDark: isDark,
                        isRequired: true,
                        onChanged: (sel) {
                          _wilayahSelection = sel;
                        },
                      ),

                      const SizedBox(height: 18),

                      // Field 7: Detail Alamat (Opsional)
                      Text(
                        'Detail Alamat (Opsional)',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      TextFormField(
                        controller: _alamatDetailController,
                        style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
                        decoration: InputDecoration(
                          hintText: 'Contoh: Jl. Melati No. 12 RT 02/RW 04',
                          prefixIcon: Icon(Icons.home_outlined, color: textMuted, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 28),

                // Tombol Simpan & Lanjutkan
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _handleSave,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF246B4D),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  widget.isGatedFlow
                                      ? 'Simpan & Lanjutkan ke Skrining'
                                      : (widget.redirectToHomeAfterSave
                                          ? 'Simpan & Masuk ke Beranda'
                                          : 'Simpan Perubahan'),
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.poppins(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

  Widget _buildGenderOption({
    required String label,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    final activeBg = isDark ? const Color(0xFF1E3A2F) : const Color(0xFFEFF8F3);
    final inactiveBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final activeBorder = isDark ? const Color(0xFF58AF86) : const Color(0xFF3B8E67);
    final inactiveBorder = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final activeText = isDark ? const Color(0xFF6EE7B7) : const Color(0xFF1E5B3E);
    final inactiveText = isDark ? const Color(0xFF94A3B8) : const Color(0xFF334155);
    final greyIconColor = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        height: 48,
        decoration: BoxDecoration(
          color: isSelected ? activeBg : inactiveBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? activeBorder : inactiveBorder,
            width: isSelected ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.15 : 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 20,
              color: greyIconColor,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? activeText : inactiveText,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
