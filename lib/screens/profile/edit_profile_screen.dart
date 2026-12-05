import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../widgets/app_alert.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../services/satusehat_service.dart';
import '../../services/wilayah_service.dart';
import '../../widgets/wilayah_dropdown_section.dart';

class EditProfileScreen extends StatefulWidget {
  final UserModel user;
  final Map<String, String> initialProfile;

  const EditProfileScreen({
    super.key,
    required this.user,
    required this.initialProfile,
  });

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _authService = AuthService();
  final _picker = ImagePicker();

  late TextEditingController _nikController;
  late TextEditingController _nameController;
  late TextEditingController _dobController;
  late TextEditingController _emailController;
  late TextEditingController _phoneController;
  late TextEditingController _alamatDetailController;
  late String _selectedGender;
  bool _isSaving = false;

  // State dropdown wilayah
  WilayahSelection _wilayahSelection = const WilayahSelection();

  // State pengelolaan foto profil
  File? _selectedImageFile;
  bool _isPhotoRemoved = false;

  // Nilai awal untuk mendeteksi perubahan
  late String _initialNik;
  late String _initialName;
  late String _initialDob;
  late String _initialEmail;
  late String _initialPhone;
  late String _initialProvinsi;
  late String _initialProvinsiId;
  late String _initialKabupatenKota;
  late String _initialKabupatenKotaId;
  late String _initialKecamatan;
  late String _initialKecamatanId;
  late String _initialAlamatDetail;
  late String _initialGender;
  late String _initialPhotoPath;
  late bool _initialIsRemoved;

  @override
  void initState() {
    super.initState();
    final profNik = (widget.initialProfile['nik'] ?? '').trim();
    _initialNik = profNik.isNotEmpty ? profNik : widget.user.nik.trim();
    final profName = (widget.initialProfile['name'] ?? '').trim();
    _initialName = profName.isNotEmpty ? profName : widget.user.name;
    final profDob = (widget.initialProfile['dob'] ?? '').trim();
    _initialDob = profDob.isNotEmpty ? profDob : (widget.user.dob ?? '');
    final profEmail = (widget.initialProfile['email'] ?? '').trim();
    _initialEmail = profEmail.isNotEmpty ? profEmail : widget.user.email;
    final profPhone = (widget.initialProfile['phone'] ?? '').trim();
    _initialPhone = profPhone.isNotEmpty ? profPhone : (widget.user.phone ?? '');
    _initialProvinsi = widget.initialProfile['provinsi'] ?? widget.user.provinsi ?? '';
    _initialProvinsiId = widget.initialProfile['provinsiId'] ?? widget.user.provinsiId ?? '';
    _initialKabupatenKota = widget.initialProfile['kabupatenKota'] ??
        widget.initialProfile['kota'] ??
        widget.user.kabupatenKota ??
        '';
    _initialKabupatenKotaId = widget.initialProfile['kabupatenKotaId'] ?? widget.user.kabupatenKotaId ?? '';
    _initialKecamatan = widget.initialProfile['kecamatan'] ?? widget.user.kecamatan ?? '';
    _initialKecamatanId = widget.initialProfile['kecamatanId'] ?? widget.user.kecamatanId ?? '';
    _initialAlamatDetail = widget.initialProfile['alamatDetail'] ?? widget.user.alamatDetail ?? '';
    final rawInitialGender = (widget.initialProfile['gender'] ?? widget.user.gender ?? '').trim().toLowerCase();
    _initialGender = (rawInitialGender == 'l' || rawInitialGender == 'laki-laki' || rawInitialGender == 'laki' || rawInitialGender == 'pria' || rawInitialGender == 'male')
        ? 'Laki-laki'
        : 'Perempuan';
    _initialPhotoPath = widget.initialProfile['photo_path'] ?? '';
    _initialIsRemoved = widget.initialProfile['avatar'] == 'removed';

    _nikController = TextEditingController(text: _initialNik);
    _nameController = TextEditingController(text: _initialName);
    _dobController = TextEditingController(text: _initialDob);
    _emailController = TextEditingController(text: _initialEmail);
    _phoneController = TextEditingController(text: _initialPhone);
    _alamatDetailController = TextEditingController(text: _initialAlamatDetail);
    _selectedGender = _initialGender.isNotEmpty ? _initialGender : 'Perempuan';

    _wilayahSelection = WilayahSelection(
      provinsi: _initialProvinsi.isNotEmpty
          ? RegionItem(id: _initialProvinsiId, name: _initialProvinsi)
          : null,
      kabupatenKota: _initialKabupatenKota.isNotEmpty
          ? RegionItem(id: _initialKabupatenKotaId, name: _initialKabupatenKota)
          : null,
      kecamatan: _initialKecamatan.isNotEmpty
          ? RegionItem(id: _initialKecamatanId, name: _initialKecamatan)
          : null,
    );
  }

  @override
  void dispose() {
    _nikController.dispose();
    _nameController.dispose();
    _dobController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _alamatDetailController.dispose();
    super.dispose();
  }

  /// Mengecek apakah ada perubahan data pada formulir atau foto
  bool get _hasChanges {
    final isNikChanged = _nikController.text.trim() != _initialNik;
    final isNameChanged = _nameController.text.trim() != _initialName;
    final isDobChanged = _dobController.text.trim() != _initialDob;
    final isEmailChanged = _emailController.text.trim() != _initialEmail;
    final isPhoneChanged = _phoneController.text.trim() != _initialPhone;
    final isProvinsiChanged = (_wilayahSelection.provinsiName ?? '') != _initialProvinsi;
    final isKabupatenKotaChanged = (_wilayahSelection.kabupatenKotaName ?? '') != _initialKabupatenKota;
    final isKecamatanChanged = (_wilayahSelection.kecamatanName ?? '') != _initialKecamatan;
    final isAlamatDetailChanged = _alamatDetailController.text.trim() != _initialAlamatDetail;
    final isGenderChanged = _selectedGender != _initialGender;
    final isPhotoChanged = _selectedImageFile != null || (_isPhotoRemoved != _initialIsRemoved);

    return isNikChanged ||
        isNameChanged ||
        isDobChanged ||
        isEmailChanged ||
        isPhoneChanged ||
        isProvinsiChanged ||
        isKabupatenKotaChanged ||
        isKecamatanChanged ||
        isAlamatDetailChanged ||
        isGenderChanged ||
        isPhotoChanged;
  }

  /// Menangani aksi kembali: jika ada perubahan, tampilkan konfirmasi
  void _handleBack() {
    if (_hasChanges) {
      _showCancelConfirmDialog();
    } else {
      Navigator.of(context).pop(false);
    }
  }

  /// Pop-up konfirmasi di tengah layar saat menekan tombol kembali
  void _showCancelConfirmDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
        title: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF3E2D12) : const Color(0xFFFEF3C7),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.help_outline_rounded,
                color: Color(0xFFD97706),
                size: 32,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Konfirmasi Perubahan',
              style: GoogleFonts.poppins(
                fontSize: 16.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
          ],
        ),
        content: Text(
          'Batalkan perubahan pada profil Anda?',
          textAlign: TextAlign.center,
          style: GoogleFonts.poppins(
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
        actions: [
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(dialogCtx);
                    Navigator.of(context).pop(false);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    side: BorderSide(color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: Text(
                    'Batal',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(dialogCtx);
                    _saveProfileAndPop();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF246B4D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: Text(
                    'Simpan',
                    style: GoogleFonts.poppins(
                      fontWeight: FontWeight.w600,
                      fontSize: 13.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Mengambil foto menggunakan image_picker (Kamera atau Galeri)
  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 85,
      );
      if (picked != null) {
        setState(() {
          _selectedImageFile = File(picked.path);
          _isPhotoRemoved = false;
        });
      }
    } catch (e) {
      if (mounted) {
        AppAlert.showError(context, 'Gagal memilih gambar: $e');
      }
    }
  }

  /// Menghapus foto profil
  void _removePhoto() {
    setState(() {
      _selectedImageFile = null;
      _isPhotoRemoved = true;
    });
  }

  /// Menampilkan bottom sheet dengan 3 opsi: Kamera, Galeri, Hapus Foto
  void _showPhotoOptions() {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (bottomSheetCtx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Foto Profil',
              style: GoogleFonts.poppins(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 12),

            // 1. Ambil Foto (Kamera)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFF246B4D).withValues(alpha: isDark ? 0.2 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.camera_alt_rounded, color: Color(0xFF246B4D), size: 20),
              ),
              title: Text('Ambil Foto', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: isDark ? Colors.white : const Color(0xFF0F172A))),
              subtitle: Text('Gunakan kamera perangkat untuk mengambil foto baru', style: GoogleFonts.poppins(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))),
              onTap: () {
                Navigator.pop(bottomSheetCtx);
                _pickImage(ImageSource.camera);
              },
            ),

            // 2. Pilih dari Galeri
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFF0284C7).withValues(alpha: isDark ? 0.2 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.photo_library_rounded, color: Color(0xFF0284C7), size: 20),
              ),
              title: Text('Pilih dari Galeri', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: isDark ? Colors.white : const Color(0xFF0F172A))),
              subtitle: Text('Pilih foto dari galeri penyimpanan', style: GoogleFonts.poppins(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))),
              onTap: () {
                Navigator.pop(bottomSheetCtx);
                _pickImage(ImageSource.gallery);
              },
            ),

            // 3. Hapus Foto Profil
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withValues(alpha: isDark ? 0.2 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.delete_outline_rounded, color: Color(0xFFDC2626), size: 20),
              ),
              title: Text('Hapus Foto Profil', style: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600, color: const Color(0xFFDC2626))),
              subtitle: Text('Gunakan avatar bawaan ObeSight', style: GoogleFonts.poppins(fontSize: 12, color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B))),
              onTap: () {
                Navigator.pop(bottomSheetCtx);
                _removePhoto();
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Menyimpan perubahan dan kembali ke Halaman Profil Saya
  Future<void> _saveProfileAndPop() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() {
      _isSaving = true;
    });

    String? photoPathToSave;
    String? avatarToSave;

    if (_isPhotoRemoved) {
      avatarToSave = 'removed';
      photoPathToSave = '';
    } else if (_selectedImageFile != null) {
      avatarToSave = 'custom';
      photoPathToSave = _selectedImageFile!.path;
    } else {
      photoPathToSave = _initialPhotoPath;
      avatarToSave = widget.initialProfile['avatar'];
    }

    final detailText = _alamatDetailController.text.trim();
    final wilayahAddress = _wilayahSelection.formattedAddress;
    final effectiveAddress = detailText.isNotEmpty
        ? (wilayahAddress.isNotEmpty ? '$detailText, $wilayahAddress' : detailText)
        : wilayahAddress;

    final updatedNik = _nikController.text.trim();
    final updatedName = _nameController.text.trim();
    final updatedDob = _dobController.text.trim();
    final updatedEmail = _emailController.text.trim();
    final updatedPhone = _phoneController.text.trim();

    await _authService.updateUserProfile(
      userId: widget.user.id,
      nik: updatedNik,
      name: updatedName,
      dob: updatedDob,
      gender: _selectedGender,
      email: updatedEmail,
      phone: updatedPhone,
      provinsi: _wilayahSelection.provinsiName,
      provinsiId: _wilayahSelection.provinsiId,
      kabupatenKota: _wilayahSelection.kabupatenKotaName,
      kabupatenKotaId: _wilayahSelection.kabupatenKotaId,
      kecamatan: _wilayahSelection.kecamatanName,
      kecamatanId: _wilayahSelection.kecamatanId,
      alamatDetail: detailText,
      address: effectiveAddress,
      avatar: avatarToSave,
      photoPath: photoPathToSave,
    );

    if (UserModel.validateNik(updatedNik) == null &&
        updatedName.isNotEmpty &&
        updatedDob.isNotEmpty &&
        _selectedGender.isNotEmpty) {
      final syncFuture = _authService.syncPatientNikToSatusehat(
        userId: widget.user.id,
        nik: updatedNik,
        name: updatedName,
        gender: _selectedGender,
        dob: updatedDob,
        phone: updatedPhone,
        email: updatedEmail,
        address: effectiveAddress,
        city: _wilayahSelection.kabupatenKotaName,
      );
      if (SatuSehatService.instance.testTransportOverride != null) {
        await syncFuture;
      } else {
        unawaited(syncFuture);
      }
    }

    if (!mounted) return;
    setState(() {
      _isSaving = false;
    });

    // Pop kembali ke Halaman Profil dengan nilai true (memicu reload data & snackbar hijau)
    Navigator.of(context).pop(true);
  }

  /// Membangun widget avatar berdasarkan state (file kamera/galeri, default, atau removed)
  Widget _buildAvatarWidget() {
    // 1. Gambar baru dipilih dari ImagePicker (Kamera / Galeri)
    if (_selectedImageFile != null && _selectedImageFile!.existsSync()) {
      return Image.file(_selectedImageFile!, fit: BoxFit.cover);
    }

    // 2. Foto profil dihapus
    if (_isPhotoRemoved) {
      return Container(
        color: const Color(0xFFE2F1E8),
        child: const Icon(Icons.person, color: Color(0xFF246B4D), size: 48),
      );
    }

    // 3. Foto dari path lokal sebelumnya yang pernah disimpan
    if (_initialPhotoPath.isNotEmpty && File(_initialPhotoPath).existsSync()) {
      return Image.file(File(_initialPhotoPath), fit: BoxFit.cover);
    }

    // 3b. Foto dari URL (seperti Google Sign-In photoURL)
    if (_initialPhotoPath.startsWith('http://') || _initialPhotoPath.startsWith('https://')) {
      return Image.network(
        _initialPhotoPath,
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => Container(
          color: const Color(0xFFE2F1E8),
          child: const Icon(Icons.person, color: Color(0xFF246B4D), size: 48),
        ),
      );
    }

    // 4. Avatar default atau asset
    if (_initialIsRemoved) {
      return Container(
        color: const Color(0xFFE2F1E8),
        child: const Icon(Icons.person, color: Color(0xFF246B4D), size: 48),
      );
    }

    return Image.asset(
      widget.initialProfile['avatar'] ?? 'assets/avatar_zahra.png',
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => Container(
        color: const Color(0xFFE2F1E8),
        child: const Icon(Icons.person, color: Color(0xFF246B4D), size: 48),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final headerColor = isDark ? const Color(0xFF1E293B) : const Color(0xFF246B4D);
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final cardBorder = isDark ? const Color(0xFF334155) : const Color(0xFFEAEFEA);
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return PopScope(
      canPop: !_hasChanges,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _showCancelConfirmDialog();
      },
      child: Scaffold(
        backgroundColor: headerColor,
        appBar: AppBar(
          backgroundColor: headerColor,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white, size: 20),
            onPressed: _handleBack,
          ),
          title: Text(
            'Edit Profil',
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
                children: [
                  // Avatar dengan Tombol Kamera & Aksi Tap
                  Center(
                    child: Column(
                      children: [
                        GestureDetector(
                          onTap: _showPhotoOptions,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              Container(
                                width: 96,
                                height: 96,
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
                                  child: _buildAvatarWidget(),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.all(7),
                                decoration: const BoxDecoration(
                                  color: Color(0xFF246B4D),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(Icons.camera_alt_rounded, color: Colors.white, size: 16),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: _showPhotoOptions,
                          child: Text(
                            'Ubah Foto Profil',
                            style: GoogleFonts.poppins(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF246B4D),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Formulir Isian Profil
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardColor,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                          blurRadius: 14,
                          offset: const Offset(0, 4),
                        ),
                      ],
                      border: Border.all(color: cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildTextField(
                          label: 'NIK',
                          controller: _nikController,
                          icon: Icons.badge_outlined,
                          hint: 'Contoh: 3515123456789012',
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(16),
                          ],
                          validator: UserModel.validateNik,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),

                        _buildTextField(
                          label: 'Nama Lengkap',
                          controller: _nameController,
                          icon: Icons.person_outline_rounded,
                          validator: (val) => val == null || val.trim().isEmpty ? 'Nama tidak boleh kosong' : null,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),

                        _buildTextField(
                          label: 'Tanggal Lahir',
                          controller: _dobController,
                          icon: Icons.calendar_today_outlined,
                          hint: 'Contoh: 12 Juli 2003',
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),

                        // Dropdown Jenis Kelamin
                        Text(
                          'Jenis Kelamin',
                          style: GoogleFonts.poppins(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
                          ),
                        ),
                        const SizedBox(height: 6),
                        DropdownButtonFormField<String>(
                          initialValue: _selectedGender,
                          dropdownColor: cardColor,
                          decoration: InputDecoration(
                            prefixIcon: Icon(Icons.wc_outlined, size: 20, color: textMuted),
                            filled: true,
                            fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: cardBorder),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(color: cardBorder),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFF246B4D), width: 1.5),
                            ),
                          ),
                          style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
                          items: const [
                            DropdownMenuItem(value: 'Perempuan', child: Text('Perempuan')),
                            DropdownMenuItem(value: 'Laki-laki', child: Text('Laki-laki')),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() {
                                _selectedGender = val;
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 16),

                        _buildTextField(
                          label: 'Email',
                          controller: _emailController,
                          icon: Icons.mail_outline_rounded,
                          keyboardType: TextInputType.emailAddress,
                          validator: (val) => val == null || !val.contains('@') ? 'Masukkan email yang valid' : null,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),

                        _buildTextField(
                          label: 'Nomor Telepon',
                          controller: _phoneController,
                          icon: Icons.phone_outlined,
                          keyboardType: TextInputType.phone,
                          isDark: isDark,
                        ),
                        const SizedBox(height: 16),

                        // Dropdown Wilayah Bertingkat (Provinsi, Kab/Kota, Kecamatan)
                        WilayahDropdownSection(
                          initialProvinsiId: _initialProvinsiId,
                          initialProvinsiName: _initialProvinsi,
                          initialKabupatenKotaId: _initialKabupatenKotaId,
                          initialKabupatenKotaName: _initialKabupatenKota,
                          initialKecamatanId: _initialKecamatanId,
                          initialKecamatanName: _initialKecamatan,
                          isDark: isDark,
                          isRequired: false,
                          onChanged: (sel) {
                            setState(() {
                              _wilayahSelection = sel;
                            });
                          },
                        ),
                        const SizedBox(height: 16),

                        _buildTextField(
                          label: 'Detail Alamat (Opsional)',
                          controller: _alamatDetailController,
                          icon: Icons.home_outlined,
                          hint: 'Contoh: Jl. Melati No. 12 RT 02/RW 04',
                          isDark: isDark,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Tombol Simpan Perubahan
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveProfileAndPop,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF246B4D),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.2),
                            )
                          : Text(
                              'Simpan Perubahan',
                              style: GoogleFonts.poppins(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required String label,
    required TextEditingController controller,
    required IconData icon,
    String? hint,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    String? Function(String?)? validator,
    required bool isDark,
  }) {
    final textDark = isDark ? Colors.white : const Color(0xFF0F172A);
    final cardBorder = isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.poppins(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
          ),
        ),
        const SizedBox(height: 6),
        TextFormField(
          controller: controller,
          keyboardType: keyboardType,
          inputFormatters: inputFormatters,
          validator: validator,
          style: GoogleFonts.poppins(fontSize: 13.5, color: textDark),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: GoogleFonts.poppins(fontSize: 13, color: textMuted),
            prefixIcon: Icon(icon, size: 20, color: textMuted),
            filled: true,
            fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: cardBorder),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: cardBorder),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFF246B4D), width: 1.5),
            ),
          ),
        ),
      ],
    );
  }
}
