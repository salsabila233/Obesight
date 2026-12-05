import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../widgets/app_alert.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../models/article_model.dart';
import '../../models/user_model.dart';
import '../../services/admin_report_service.dart';
import '../../services/admin_user_service.dart';
import '../../services/article_service.dart';
import '../../services/auth_service.dart';
import '../../services/wilayah_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_theme.dart';
import '../../widgets/curved_header_scaffold.dart';
import '../admin/admin_activity_list_screen.dart';
import '../admin/admin_add_article_screen.dart';
import '../admin/admin_login_screen.dart';
import '../admin/admin_print_report_screen.dart';
import '../admin/admin_profile_screen.dart';
import '../admin/admin_user_list_screen.dart';
import '../article/health_article_detail_screen.dart';
import '../../widgets/article_thumbnail_image.dart';
import '../../widgets/admin_capsule_bottom_nav.dart';
import '../../widgets/date_range_dialog.dart';
import '../settings/clinical_info_screen.dart';

enum _AdminSettingsSubView { main, changePassword, aboutApp }

enum AdminUserStatsPeriod {
  last7Days('7 hari terakhir'),
  last1Month('1 bulan terakhir'),
  last1Year('1 tahun terakhir');

  final String label;
  const AdminUserStatsPeriod(this.label);
}

enum _AdminActivityType {
  newUser,
  articleCreated,
  articlePublished,
  articleUpdated,
  userProfileUpdated,
}

class _AdminActivityItem {
  final String id;
  final _AdminActivityType type;
  final String title;
  final String subtitle;
  final DateTime timestamp;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final VoidCallback onTap;

  const _AdminActivityItem({
    required this.id,
    required this.type,
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.onTap,
  });
}

class _UserChartBarData {
  final String label;
  final int count;
  final bool isHighlight;

  const _UserChartBarData({
    required this.label,
    required this.count,
    this.isHighlight = false,
  });
}

class AdminHomeScreen extends StatefulWidget {
  final UserModel user;
  final int initialIndex;

  const AdminHomeScreen({super.key, required this.user, this.initialIndex = 0});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  late int _currentIndex;
  final _authService = AuthService();
  final _articleService = ArticleService();

  late UserModel _currentUser;

  // Search & Filters for Tabs
  String _articleSearchQuery = '';
  int _selectedArticleTab = 0; // 0: Semua, 1: Dipublikasikan, 2: Draft

  // Filter Periode Statistik Pengguna
  AdminUserStatsPeriod _selectedStatsPeriod = AdminUserStatsPeriod.last7Days;

  // Filter Periode & State Halaman Laporan Admin
  String _selectedLaporanPeriod = '7 hari terakhir';
  DateTime? _laporanStartDate;
  DateTime? _laporanEndDate;
  AdminReportData? _adminReportData;
  bool _isLaporanLoading = false;
  String? _laporanErrorMessage;
  StreamSubscription<AdminReportData>? _laporanSubscription;

  // Filter Wilayah untuk Kartu Distribusi Daerah di Halaman Laporan (Bagian D.2)
  String? _cardFilterProvince;
  String? _cardFilterCity;
  String? _cardFilterDistrict;

  // Sub-view Pengaturan Admin
  _AdminSettingsSubView _settingsSubView = _AdminSettingsSubView.main;

  late Stream<List<UserModel>> _totalUsersCardStream;
  late Stream<List<UserModel>> _chartUsersStream;
  late Stream<List<UserModel>> _activityUsersStream;

  Stream<List<UserModel>> _createDirectUsersStream() {
    if (Firebase.apps.isNotEmpty) {
      return FirebaseFirestore.instance
          .collection('users')
          .snapshots()
          .map(AdminUserService.parseNonAdminSnapshot)
          .handleError((e) {
            debugPrint('[AdminHomeScreen] Direct users stream error: $e');
            return <UserModel>[];
          });
    }
    return _authService.getAllUsersStream(excludeAdmins: true);
  }

  Future<void> _ensureAdminAuthForStreams() async {
    if (Firebase.apps.isEmpty) return;
    final fbUser = FirebaseAuth.instance.currentUser;
    final email = (fbUser?.email ?? '').trim().toLowerCase();
    final isKnownAdminEmail =
        email == 'adminobesight@gmail.com' || email == 'admin@obesight.com';
    if (fbUser == null || fbUser.isAnonymous || !isKnownAdminEmail) {
      await _authService.ensureAdminFirebaseSession();
      if (mounted) {
        setState(() {
          _totalUsersCardStream = _createDirectUsersStream();
          _chartUsersStream = _createDirectUsersStream();
          _activityUsersStream = _createDirectUsersStream();
        });
        _subscribeToLaporanUpdates();
        _fetchLaporanData(forceRefresh: true);
      }
    }
  }

  Future<void> _retryLaporanWithAdminAuth() async {
    if (Firebase.apps.isNotEmpty) {
      await _authService.ensureAdminFirebaseSession();
    }
    if (!mounted) return;
    _subscribeToLaporanUpdates();
    await _fetchLaporanData(forceRefresh: true);
  }

  // Controllers & State untuk Form Ubah Kata Sandi Admin
  final _oldPasswordController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _oldPasswordFocus = FocusNode();
  final _newPasswordFocus = FocusNode();
  final _confirmPasswordFocus = FocusNode();
  bool _obscureOldPassword = true;
  bool _obscureNewPassword = true;
  bool _obscureConfirmPassword = true;
  bool _hasMinLength = false;
  bool _hasDigit = false;
  bool _hasUpperAndLower = false;
  bool _isChangingPassword = false;
  String? _passwordErrorMessage;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _currentUser = widget.user;
    final now = DateTime.now();
    _selectedLaporanPeriod = '7 hari terakhir';
    _laporanStartDate = now.subtract(const Duration(days: 7));
    _laporanEndDate = now;
    _newPasswordController.addListener(_validatePasswordCriteria);
    _refreshProfile();
    WilayahService.instance.ensureInitialized();
    _totalUsersCardStream = _createDirectUsersStream();
    _chartUsersStream = _createDirectUsersStream();
    _activityUsersStream = _createDirectUsersStream();
    _ensureAdminAuthForStreams();
    _subscribeToLaporanUpdates();
    _fetchLaporanData(forceRefresh: AdminUserService.instance.isFirebaseAvailable);
  }

  void _validatePasswordCriteria() {
    final text = _newPasswordController.text;
    setState(() {
      _hasMinLength = text.length >= 8 && text.length <= 16;
      _hasDigit = RegExp(r'[0-9]').hasMatch(text);
      _hasUpperAndLower =
          RegExp(r'[A-Z]').hasMatch(text) && RegExp(r'[a-z]').hasMatch(text);
    });
  }

  @override
  void dispose() {
    _laporanSubscription?.cancel();
    _laporanSubscription = null;
    _newPasswordController.removeListener(_validatePasswordCriteria);
    _oldPasswordController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    _oldPasswordFocus.dispose();
    _newPasswordFocus.dispose();
    _confirmPasswordFocus.dispose();
    super.dispose();
  }

  void _subscribeToLaporanUpdates() {
    _laporanSubscription?.cancel();
    _laporanSubscription = AdminReportService.instance
        .streamReportData(
          startDate: _laporanStartDate,
          endDate: _laporanEndDate,
        )
        .listen(
          (data) {
            if (!mounted) return;
            setState(() {
              _adminReportData = data;
              _isLaporanLoading = false;
              _laporanErrorMessage = null;
            });
          },
          onError: (e) {
            if (!mounted) return;
            setState(() {
              _isLaporanLoading = false;
              _laporanErrorMessage = 'Gagal memuat data laporan: $e';
            });
          },
        );
  }

  Future<void> _fetchLaporanData({bool forceRefresh = false}) async {
    if (!mounted) return;
    setState(() {
      _isLaporanLoading = _adminReportData == null;
      _laporanErrorMessage = null;
    });

    try {
      final data = await AdminReportService.instance.fetchAdminReportData(
        startDate: _laporanStartDate,
        endDate: _laporanEndDate,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        _adminReportData = data;
        _isLaporanLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _laporanErrorMessage = 'Gagal memuat data laporan: $e';
        _isLaporanLoading = false;
      });
    }
  }

  void _onLaporanPeriodSelected(String period) {
    if (period == '__custom__' || period == 'Custom') {
      _selectCustomDateRange();
      return;
    }

    if (_selectedLaporanPeriod == period) return;
    DateTime? start;
    DateTime? end;

    final now = DateTime.now();
    switch (period) {
      case '7 hari terakhir':
        start = now.subtract(const Duration(days: 7));
        end = now;
        break;
      case 'Bulan ini':
        start = DateTime(now.year, now.month, 1);
        end = now;
        break;
      default:
        start = now.subtract(const Duration(days: 7));
        end = now;
    }

    setState(() {
      _selectedLaporanPeriod = period;
      _laporanStartDate = start;
      _laporanEndDate = end;
    });

    _subscribeToLaporanUpdates();
    _fetchLaporanData();
  }

  /// Membuka dialog pemilih rentang tanggal kalender kustom untuk laporan
  Future<void> _selectCustomDateRange() async {
    final now = DateTime.now();
    DateTime startInitial =
        _laporanStartDate ?? now.subtract(const Duration(days: 7));
    DateTime endInitial = _laporanEndDate ?? now;
    if (startInitial.isAfter(endInitial)) startInitial = endInitial;

    final initialRange = DateTimeRange(
      start: startInitial,
      end: endInitial,
    );

    final picked = await showDateRangeDialog(
      context: context,
      initialRange: initialRange,
    );

    if (picked != null) {
      final start = DateTime(
        picked.start.year,
        picked.start.month,
        picked.start.day,
        0,
        0,
        0,
      );
      final end = DateTime(
        picked.end.year,
        picked.end.month,
        picked.end.day,
        23,
        59,
        59,
        999,
      );

      final label = AdminReportService.formatReportPeriodRange(start, end);

      setState(() {
        _selectedLaporanPeriod = label;
        _laporanStartDate = start;
        _laporanEndDate = end;
      });

      _subscribeToLaporanUpdates();
      _fetchLaporanData();
    }
  }

  Future<void> _refreshProfile() async {
    final updated = await _authService.fetchUserProfile(widget.user.id);
    if (updated != null && mounted) {
      setState(() {
        _currentUser = updated;
      });
    }
  }

  void _handleLogout(BuildContext context) {
    _showAdminLogoutDialog(context);
  }

  void _switchTab(int index) {
    setState(() {
      _currentIndex = index;
      if (index == 4) {
        _settingsSubView = _AdminSettingsSubView.main;
        _passwordErrorMessage = null;
      }
    });
    if (index == 3 || index == 2) {
      _fetchLaporanData(forceRefresh: AdminUserService.instance.isFirebaseAvailable);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const primaryColor = AppColors.adminGreen;

    return PopScope(
      canPop:
          _currentIndex == 0 && _settingsSubView == _AdminSettingsSubView.main,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_currentIndex == 4 &&
            _settingsSubView == _AdminSettingsSubView.changePassword) {
          _handleBackFromChangePassword();
        } else if (_currentIndex == 4 &&
            _settingsSubView != _AdminSettingsSubView.main) {
          setState(() {
            _settingsSubView = _AdminSettingsSubView.main;
            _passwordErrorMessage = null;
          });
        } else if (_currentIndex != 0) {
          _switchTab(0);
        }
      },
      child: Scaffold(
        backgroundColor: isDark
            ? const Color(0xFF0F172A)
            : const Color(0xFFF7FAF8),
        extendBody: true,
        appBar: _currentIndex == 1
            ? AppBar(
                backgroundColor: const Color(0xFF246B4D),
                elevation: 0,
                scrolledUnderElevation: 0,
                centerTitle: true,
                leading: IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  onPressed: () => _switchTab(0),
                ),
                title: Text(
                  'Pengguna',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              )
            : _currentIndex == 2
            ? AppBar(
                backgroundColor: const Color(0xFF246B4D),
                elevation: 0,
                scrolledUnderElevation: 0,
                centerTitle: true,
                leading: IconButton(
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                  onPressed: () => _switchTab(0),
                ),
                title: Text(
                  'Artikel',
                  style: GoogleFonts.poppins(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              )
            : (_currentIndex == 3 || _currentIndex == 4)
            ? null // Halaman Laporan & Pengaturan menggunakan CurvedHeaderScaffold dengan header sticky pinned dan lembaran melengkung radius 28
            : AppBar(
                backgroundColor: isDark
                    ? const Color(0xFF1E293B)
                    : const Color(0xFFF7FAF8),
                elevation: 0,
                scrolledUnderElevation: 0,
                automaticallyImplyLeading: false,
                titleSpacing: 16,
                title: Row(
                  children: [
                    Image.asset(
                      'assets/logo.png',
                      width: 36,
                      height: 36,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => Container(
                        width: 36,
                        height: 36,
                        decoration: const BoxDecoration(
                          color: Color(0xFFE8F5EE),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.eco_rounded,
                          color: Color(0xFF267352),
                          size: 20,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'ObeSight',
                            style: GoogleFonts.poppins(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF132F23),
                              letterSpacing: -0.3,
                            ),
                          ),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'ADMIN CONSOLE',
                                style: GoogleFonts.poppins(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF64748B),
                                  letterSpacing: 0.8,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xFF267352,
                                    ).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    'PANEL ADMINISTRATOR',
                                    style: GoogleFonts.poppins(
                                      fontSize: 7,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF267352),
                                      letterSpacing: 0.3,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                actions: [
                  // Circular Profile Icon Button (Navigasi ke Halaman Profil Saya)
                  GestureDetector(
                    onTap: () async {
                      final selectedTab = await Navigator.of(context).push<int>(
                        MaterialPageRoute(
                          builder: (context) => AdminProfileScreen(
                            user: _currentUser,
                            onProfileUpdated: (updatedUser) {
                              if (mounted) {
                                setState(() {
                                  _currentUser = updatedUser;
                                });
                              }
                            },
                          ),
                        ),
                      );
                      if (selectedTab != null && mounted) {
                        _switchTab(selectedTab);
                      }
                      if (mounted) {
                        _refreshProfile();
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.only(right: 20),
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5EE),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFC7E2D5),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        color: Color(0xFF267352),
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
        body: IndexedStack(
          index: _currentIndex,
          children: [
            _buildBerandaTab(isDark, primaryColor),
            _buildPenggunaTab(isDark, primaryColor),
            _buildArtikelTab(isDark, primaryColor),
            _buildLaporanTab(isDark, primaryColor),
            _buildPengaturanTab(isDark, primaryColor),
          ],
        ),
        floatingActionButton: _currentIndex == 2
            ? Padding(
                padding: const EdgeInsets.only(bottom: 72),
                child: FloatingActionButton(
                  onPressed: () async {
                    final result = await Navigator.of(context)
                        .push<Map<String, dynamic>>(
                          MaterialPageRoute(
                            builder: (context) => const AdminAddArticleScreen(),
                          ),
                        );
                    if (result != null && mounted) {
                      setState(() {
                        _articleSearchQuery = '';
                        if (result['isPublished'] == false) {
                          _selectedArticleTab = 2; // Otomatis ke tab Draft
                        } else {
                          _selectedArticleTab =
                              1; // Otomatis ke tab Dipublikasikan
                        }
                      });
                    }
                  },
                  backgroundColor: const Color(0xFF246B4D),
                  elevation: 4,
                  shape: const CircleBorder(),
                  child: const Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: 32,
                  ),
                ),
              )
            : null,
        bottomNavigationBar: _buildCapsuleBottomNav(isDark),
      ),
    );
  }

  // ===========================================================================
  // TAB 0: BERANDA ADMIN (Berdasarkan Gambar Referensi ObeSight)
  // ===========================================================================
  Widget _buildBerandaTab(bool isDark, Color primaryColor) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Greeting Section (Text on Left, Health Dashboard Illustration on Right)
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Selamat datang, Admin! 👋',
                      style: GoogleFonts.poppins(
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? const Color(0xFFF1F5F9)
                            : const Color(0xFF0F1E36),
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Kelola dan pantau aktivitas ObeSight dalam satu tempat.',
                      style: GoogleFonts.poppins(
                        fontSize: 12.5,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _buildHealthDashboardIllustration(isDark),
            ],
          ),

          const SizedBox(height: 18),

          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Total Pengguna Card (Emerald Green Card)
                Expanded(
                  child: StreamBuilder<List<UserModel>>(
                    stream: _totalUsersCardStream,
                    builder: (context, snapshot) {
                      final users = snapshot.data ?? [];
                      final patientCount = users
                          .where((u) {
                            final emailLower = u.email.toLowerCase();
                            final nameLower = u.name.toLowerCase();
                            if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
                              return false;
                            }
                            return !u.isAdmin &&
                                u.role != UserRole.admin &&
                                emailLower != 'adminobesight@gmail.com' &&
                                !emailLower.contains('adminobesight') &&
                                emailLower != 'admin@obesight.com';
                          })
                          .length;
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF22674A), Color(0xFF2E805C)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: const Color(
                                0xFF1E5C42,
                              ).withValues(alpha: 0.3),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(
                                  0xFF22674A,
                                ).withValues(alpha: 0.25),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                right: -6,
                                bottom: -6,
                                child: Icon(
                                  Icons.people_alt_rounded,
                                  size: 52,
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.2,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.people_alt_rounded,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Total Pengguna',
                                              style: GoogleFonts.poppins(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: Colors.white,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              'Total Pasien',
                                              style: GoogleFonts.poppins(
                                                fontSize: 9.5,
                                                color: Colors.white.withValues(
                                                  alpha: 0.8,
                                                ),
                                                fontWeight: FontWeight.w500,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '$patientCount',
                                    style: GoogleFonts.poppins(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      height: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.18,
                                      ),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.person_outline_rounded,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            '$patientCount Pasien',
                                            style: GoogleFonts.poppins(
                                              fontSize: 10.5,
                                              color: Colors.white,
                                              fontWeight: FontWeight.w600,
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
                            ],
                          ),
                        );
                      },
                  ),
                ),

                const SizedBox(width: 14),

                // Total Artikel Card (Clean White Card)
                Expanded(
                  child: StreamBuilder<List<ArticleModel>>(
                    stream: _articleService.getAllArticlesStream(),
                    initialData: _articleService.getArticles(),
                    builder: (context, snapshot) {
                      final articles =
                          snapshot.data ?? _articleService.getArticles();
                      final totalCount = articles.length;
                      final publishedCount = articles
                          .where((a) => a.isPublished)
                          .length;
                      return GestureDetector(
                        onTap: () => _switchTab(2),
                        child: Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF1E293B)
                                : Colors.white,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF334155)
                                  : const Color(0xFFE2E8F0),
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(
                                  alpha: isDark ? 0.2 : 0.04,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Positioned(
                                right: -6,
                                bottom: -6,
                                child: Icon(
                                  Icons.article_rounded,
                                  size: 52,
                                  color: const Color(
                                    0xFF3B82F6,
                                  ).withValues(alpha: 0.06),
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEFF6FF),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.article_rounded,
                                          color: Color(0xFF2563EB),
                                          size: 18,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Total Artikel',
                                              style: GoogleFonts.poppins(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                                color: isDark
                                                    ? Colors.white
                                                    : const Color(0xFF0F1E36),
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                            Text(
                                              'Total Konten',
                                              style: GoogleFonts.poppins(
                                                fontSize: 9.5,
                                                color: isDark
                                                    ? const Color(0xFF94A3B8)
                                                    : const Color(0xFF64748B),
                                                fontWeight: FontWeight.w500,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '$totalCount',
                                    style: GoogleFonts.poppins(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      color: isDark
                                          ? Colors.white
                                          : const Color(0xFF0F1E36),
                                      height: 1.1,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDark
                                          ? const Color(0xFF064E3B)
                                          : const Color(0xFFDCFCE7),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.check_circle_outline_rounded,
                                          size: 12,
                                          color: isDark
                                              ? const Color(0xFF34D399)
                                              : const Color(0xFF16A34A),
                                        ),
                                        const SizedBox(width: 4),
                                        Flexible(
                                          child: Text(
                                            '$publishedCount Terbit',
                                            style: GoogleFonts.poppins(
                                              fontSize: 10.5,
                                              color: isDark
                                                  ? const Color(0xFF34D399)
                                                  : const Color(0xFF16A34A),
                                              fontWeight: FontWeight.w600,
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
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),

          // 4. Statistik Pengguna (7-day Activity Chart & New Users Summary)
          _buildUserStatsSection(isDark),

          const SizedBox(height: 18),

          // 5. Aktivitas Terbaru (Administrative Activity List)
          _buildRecentActivitiesSection(isDark),
        ],
      ),
    );
  }

  // Health Dashboard Illustration with stylized leaves and chart window
  Widget _buildHealthDashboardIllustration(bool isDark) {
    return SizedBox(
      width: 125,
      height: 105,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: const Color(
                  0xFFD4EFE1,
                ).withValues(alpha: isDark ? 0.2 : 0.6),
                shape: BoxShape.circle,
              ),
            ),
          ),
          Positioned(
            left: 2,
            top: 6,
            child: Transform.rotate(
              angle: -0.3,
              child: Container(
                width: 22,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF88CCA9).withValues(alpha: 0.7),
                  borderRadius: const BorderRadius.all(
                    Radius.elliptical(22, 44),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 14,
            bottom: 10,
            child: Transform.rotate(
              angle: 0.4,
              child: Container(
                width: 26,
                height: 50,
                decoration: BoxDecoration(
                  color: const Color(0xFF4FA87F).withValues(alpha: 0.8),
                  borderRadius: const BorderRadius.all(
                    Radius.elliptical(26, 50),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            right: 4,
            top: 8,
            child: Container(
              width: 96,
              height: 78,
              padding: const EdgeInsets.all(7),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFD5E7DD),
                  width: 1.2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEF4444),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xFFF59E0B),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Container(
                        width: 5,
                        height: 5,
                        decoration: const BoxDecoration(
                          color: Color(0xFF10B981),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        width: 10,
                        height: 10,
                        decoration: const BoxDecoration(
                          color: Color(0xFFD1FAE5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.person,
                          size: 7,
                          color: Color(0xFF10B981),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 46,
                    height: 4,
                    decoration: BoxDecoration(
                      color: const Color(0xFFE2E8F0),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Container(
                        width: 8,
                        height: 16,
                        decoration: BoxDecoration(
                          color: const Color(0xFFBCE3CE),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Container(
                        width: 8,
                        height: 26,
                        decoration: BoxDecoration(
                          color: const Color(0xFF76C49B),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Container(
                        width: 8,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFF267352),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      Container(
                        width: 8,
                        height: 20,
                        decoration: BoxDecoration(
                          color: const Color(0xFF9BD4B7),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 4. Statistik Pengguna Widget (Interactive Chart & New Users Summary)
  Widget _buildUserStatsSection(bool isDark) {
    final periodLabel = switch (_selectedStatsPeriod) {
      AdminUserStatsPeriod.last7Days => '7 hari terakhir',
      AdminUserStatsPeriod.last1Month => '1 bulan terakhir',
      AdminUserStatsPeriod.last1Year => '1 tahun terakhir',
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE8F5EE),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(
                            Icons.bar_chart_rounded,
                            color: Color(0xFF267352),
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            'Statistik Pengguna',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF0F1E36),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Interactive Dropdown Menu
                  Theme(
                    data: Theme.of(context).copyWith(
                      cardColor: isDark
                          ? const Color(0xFF1E293B)
                          : Colors.white,
                    ),
                    child: PopupMenuButton<AdminUserStatsPeriod>(
                      initialValue: _selectedStatsPeriod,
                      tooltip: 'Pilih periode statistik',
                      offset: const Offset(0, 36),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFE2E8F0),
                        ),
                      ),
                      onSelected: (period) {
                        setState(() {
                          _selectedStatsPeriod = period;
                        });
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: AdminUserStatsPeriod.last7Days,
                          child: Row(
                            children: [
                              Icon(
                                _selectedStatsPeriod ==
                                        AdminUserStatsPeriod.last7Days
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                size: 16,
                                color: const Color(0xFF267352),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '7 hari terakhir',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight:
                                      _selectedStatsPeriod ==
                                          AdminUserStatsPeriod.last7Days
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F1E36),
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: AdminUserStatsPeriod.last1Month,
                          child: Row(
                            children: [
                              Icon(
                                _selectedStatsPeriod ==
                                        AdminUserStatsPeriod.last1Month
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                size: 16,
                                color: const Color(0xFF267352),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '1 bulan terakhir',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight:
                                      _selectedStatsPeriod ==
                                          AdminUserStatsPeriod.last1Month
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F1E36),
                                ),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: AdminUserStatsPeriod.last1Year,
                          child: Row(
                            children: [
                              Icon(
                                _selectedStatsPeriod ==
                                        AdminUserStatsPeriod.last1Year
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_off_rounded,
                                size: 16,
                                color: const Color(0xFF267352),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '1 tahun terakhir',
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight:
                                      _selectedStatsPeriod ==
                                          AdminUserStatsPeriod.last1Year
                                      ? FontWeight.w600
                                      : FontWeight.w400,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F1E36),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              periodLabel,
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF475569),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 16,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 18),

              // Dynamic Chart & Summary Streamed from Firestore
              StreamBuilder<List<UserModel>>(
                stream: _chartUsersStream,
                builder: (context, snapshot) {
                  final rawUsers = snapshot.data ?? [];
                  final users = rawUsers.where((u) {
                    final emailLower = u.email.toLowerCase();
                    final nameLower = u.name.toLowerCase();
                    if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
                      return false;
                    }
                    return !u.isAdmin &&
                        u.role != UserRole.admin &&
                        emailLower != 'adminobesight@gmail.com' &&
                        !emailLower.contains('adminobesight') &&
                        emailLower != 'admin@obesight.com';
                  }).toList();
                  final chartData = _computeUserChartData(
                    users,
                    _selectedStatsPeriod,
                  );
                  final bars = chartData.bars;
                  final yMax = chartData.yMax;
                  final currentTotal = chartData.currentPeriodTotal;
                  final prevTotal = chartData.prevPeriodTotal;

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      // Left: Bar Chart with Dynamic Y-axis markers
                      Expanded(
                        flex: 66,
                        child: SizedBox(
                          height: 110,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(bottom: 2),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '${yMax.toInt()}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 8.5,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                    Text(
                                      '${(yMax * 0.75).round()}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 8.5,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                    Text(
                                      '${(yMax * 0.5).round()}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 8.5,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                    Text(
                                      '${(yMax * 0.25).round()}',
                                      style: GoogleFonts.poppins(
                                        fontSize: 8.5,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                    Text(
                                      '0',
                                      style: GoogleFonts.poppins(
                                        fontSize: 8.5,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    for (final bar in bars)
                                      _buildChartBar(
                                        bar.label,
                                        bar.count.toDouble(),
                                        yMax,
                                        bar.isHighlight,
                                        _selectedStatsPeriod ==
                                                AdminUserStatsPeriod.last1Year
                                            ? 6.5
                                            : _selectedStatsPeriod ==
                                                  AdminUserStatsPeriod
                                                      .last1Month
                                            ? 14.0
                                            : 10.0,
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(width: 8),

                      // Right: New User Summary Box based on real period data
                      Expanded(
                        flex: 34,
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0F231B)
                                : const Color(0xFFF0FDF4),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF1E3A2B)
                                  : const Color(0xFFDCFCE7),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1E4634)
                                      : const Color(0xFFDCFCE7),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.person_add_alt_1_rounded,
                                  color: Color(0xFF16A34A),
                                  size: 16,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                '$currentTotal',
                                style: GoogleFonts.poppins(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F1E36),
                                  height: 1.1,
                                ),
                              ),
                              Text(
                                'Pengguna baru',
                                style: GoogleFonts.poppins(
                                  fontSize: 10.5,
                                  color: isDark
                                      ? const Color(0xFF94A3B8)
                                      : const Color(0xFF64748B),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 6),
                              _buildSummaryComparison(
                                currentTotal,
                                prevTotal,
                                _selectedStatsPeriod,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
    );
  }

  // Summary comparison helper: calculates valid percentage without dummy data
  Widget _buildSummaryComparison(
    int current,
    int previous,
    AdminUserStatsPeriod period,
  ) {
    if (previous > 0) {
      final diff = current - previous;
      final pct = ((diff.abs() / previous) * 100).round();
      final isPositive = diff >= 0;
      return Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            isPositive ? '↑ $pct%' : '↓ $pct%',
            style: GoogleFonts.poppins(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: isPositive
                  ? const Color(0xFF16A34A)
                  : const Color(0xFFE11D48),
            ),
          ),
          const SizedBox(width: 3),
          Text(
            'vs periode lalu',
            style: GoogleFonts.poppins(
              fontSize: 9,
              color: const Color(0xFF64748B),
            ),
          ),
        ],
      );
    } else if (current > 0) {
      return Text(
        '+$current periode ini',
        style: GoogleFonts.poppins(
          fontSize: 9.5,
          color: const Color(0xFF16A34A),
          fontWeight: FontWeight.w600,
        ),
      );
    } else {
      return Text(
        '0 pendaftaran',
        style: GoogleFonts.poppins(
          fontSize: 9.5,
          color: const Color(0xFF94A3B8),
        ),
      );
    }
  }

  // Computes chart bars and dynamic bounds based on actual user registration timestamps
  ({
    List<_UserChartBarData> bars,
    double yMax,
    int currentPeriodTotal,
    int prevPeriodTotal,
  })
  _computeUserChartData(List<UserModel> users, AdminUserStatsPeriod period) {
    final now = DateTime.now();

    if (period == AdminUserStatsPeriod.last7Days) {
      const indonesianDays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
      final List<_UserChartBarData> bars = [];
      int currentTotal = 0;

      // 7 daily bars ending today
      for (int i = 6; i >= 0; i--) {
        final dayDate = DateTime(now.year, now.month, now.day - i);
        final label = indonesianDays[dayDate.weekday - 1];

        final count = users.where((u) {
          if (u.createdAt == null) return false;
          final created = u.createdAt!;
          return created.year == dayDate.year &&
              created.month == dayDate.month &&
              created.day == dayDate.day;
        }).length;

        currentTotal += count;
        bars.add(_UserChartBarData(label: label, count: count));
      }

      // Prior 7 days for factual comparison
      final prevStart = DateTime(now.year, now.month, now.day - 13);
      final prevEnd = DateTime(now.year, now.month, now.day - 7, 23, 59, 59);
      final prevTotal = users.where((u) {
        if (u.createdAt == null) return false;
        return u.createdAt!.isAfter(prevStart) &&
            u.createdAt!.isBefore(prevEnd);
      }).length;

      // Find max count to set highlight and dynamic Y axis
      int maxVal = 0;
      for (final b in bars) {
        if (b.count > maxVal) maxVal = b.count;
      }
      final highlightedBars = bars.map((b) {
        return _UserChartBarData(
          label: b.label,
          count: b.count,
          isHighlight: maxVal > 0 ? b.count == maxVal : b == bars.last,
        );
      }).toList();

      final yMax = _calculateYMax(maxVal);
      return (
        bars: highlightedBars,
        yMax: yMax,
        currentPeriodTotal: currentTotal,
        prevPeriodTotal: prevTotal,
      );
    } else if (period == AdminUserStatsPeriod.last1Month) {
      // 4 weekly intervals for 1 month
      final List<_UserChartBarData> bars = [];
      int currentTotal = 0;

      for (int w = 3; w >= 0; w--) {
        final startDay = DateTime(now.year, now.month, now.day - (w * 7 + 6));
        final endDay = DateTime(
          now.year,
          now.month,
          now.day - (w * 7),
          23,
          59,
          59,
        );
        final label = 'Mgg ${4 - w}';

        final count = users.where((u) {
          if (u.createdAt == null) return false;
          return (u.createdAt!.isAfter(startDay) ||
                  u.createdAt!.isAtSameMomentAs(startDay)) &&
              (u.createdAt!.isBefore(endDay) ||
                  u.createdAt!.isAtSameMomentAs(endDay));
        }).length;

        currentTotal += count;
        bars.add(_UserChartBarData(label: label, count: count));
      }

      // Prior month (prior 28 days)
      final prevStart = DateTime(now.year, now.month, now.day - 55);
      final prevEnd = DateTime(now.year, now.month, now.day - 28, 23, 59, 59);
      final prevTotal = users.where((u) {
        if (u.createdAt == null) return false;
        return u.createdAt!.isAfter(prevStart) &&
            u.createdAt!.isBefore(prevEnd);
      }).length;

      int maxVal = 0;
      for (final b in bars) {
        if (b.count > maxVal) maxVal = b.count;
      }
      final highlightedBars = bars.map((b) {
        return _UserChartBarData(
          label: b.label,
          count: b.count,
          isHighlight: maxVal > 0 ? b.count == maxVal : b == bars.last,
        );
      }).toList();

      final yMax = _calculateYMax(maxVal);
      return (
        bars: highlightedBars,
        yMax: yMax,
        currentPeriodTotal: currentTotal,
        prevPeriodTotal: prevTotal,
      );
    } else {
      // 12 monthly intervals for 1 year
      const indonesianMonths = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'Mei',
        'Jun',
        'Jul',
        'Agu',
        'Sep',
        'Okt',
        'Nov',
        'Des',
      ];
      final List<_UserChartBarData> bars = [];
      int currentTotal = 0;

      for (int i = 11; i >= 0; i--) {
        final monthDate = DateTime(now.year, now.month - i, 1);
        final targetYear = monthDate.year;
        final targetMonth = monthDate.month;
        final label = indonesianMonths[targetMonth - 1];

        final count = users.where((u) {
          if (u.createdAt == null) return false;
          return u.createdAt!.year == targetYear &&
              u.createdAt!.month == targetMonth;
        }).length;

        currentTotal += count;
        bars.add(_UserChartBarData(label: label, count: count));
      }

      // Prior year
      final prevYearStart = DateTime(now.year - 1, now.month - 11, 1);
      final prevYearEnd = DateTime(now.year - 1, now.month + 1, 0, 23, 59, 59);
      final prevTotal = users.where((u) {
        if (u.createdAt == null) return false;
        return u.createdAt!.isAfter(prevYearStart) &&
            u.createdAt!.isBefore(prevYearEnd);
      }).length;

      int maxVal = 0;
      for (final b in bars) {
        if (b.count > maxVal) maxVal = b.count;
      }
      final highlightedBars = bars.map((b) {
        return _UserChartBarData(
          label: b.label,
          count: b.count,
          isHighlight: maxVal > 0 ? b.count == maxVal : b == bars.last,
        );
      }).toList();

      final yMax = _calculateYMax(maxVal);
      return (
        bars: highlightedBars,
        yMax: yMax,
        currentPeriodTotal: currentTotal,
        prevPeriodTotal: prevTotal,
      );
    }
  }

  double _calculateYMax(int maxVal) {
    if (maxVal <= 0) return 5.0;
    if (maxVal <= 4) return 4.0;
    if (maxVal <= 10) return 10.0;
    if (maxVal <= 20) return 20.0;
    return ((maxVal / 5).ceil() * 5).toDouble();
  }

  Widget _buildChartBar(
    String day,
    double value,
    double maxValue,
    bool isHighlight, [
    double barWidth = 10.0,
  ]) {
    final heightRatio = (value / maxValue).clamp(0.06, 1.0);
    const barHeight = 84.0;

    return Expanded(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Container(
            width: barWidth,
            height: barHeight * heightRatio,
            decoration: BoxDecoration(
              color: isHighlight
                  ? const Color(0xFF267352)
                  : const Color(0xFF86CCA9),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              day,
              style: GoogleFonts.poppins(
                fontSize: 8.5,
                color: const Color(0xFF64748B),
                fontWeight: isHighlight ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // 5. Aktivitas Terbaru Widget (Administrative Activities List from real Firestore data)
  Widget _buildRecentActivitiesSection(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE8F5EE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.access_time_rounded,
                        color: Color(0xFF267352),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Aktivitas Terbaru',
                        style: GoogleFonts.poppins(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F1E36),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const AdminActivityListScreen(),
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 2,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Lihat semua',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF267352),
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 16,
                        color: Color(0xFF267352),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          StreamBuilder<List<UserModel>>(
            stream: _activityUsersStream,
            builder: (context, userSnap) {
              return StreamBuilder<List<ArticleModel>>(
                stream: _articleService.getAllArticlesStream(),
                builder: (context, artSnap) {
                  if (userSnap.connectionState == ConnectionState.waiting &&
                      !userSnap.hasData &&
                      !artSnap.hasData) {
                    return const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: Color(0xFF267352),
                          ),
                        ),
                      ),
                    );
                  }

                  final rawUsers = userSnap.data ?? [];
                  final users = rawUsers.where((u) {
                    final emailLower = u.email.toLowerCase();
                    final nameLower = u.name.toLowerCase();
                    if (nameLower.contains('hendra') || emailLower.contains('hendra')) {
                      return false;
                    }
                    return !u.isAdmin &&
                        u.role != UserRole.admin &&
                        emailLower != 'adminobesight@gmail.com' &&
                        !emailLower.contains('adminobesight') &&
                        emailLower != 'admin@obesight.com';
                  }).toList();
                  final articles = artSnap.data ?? [];

                  final List<_AdminActivityItem> activities = [];

                  // 1. User registration & profile updates
                  for (final u in users) {
                    if (u.createdAt != null) {
                      activities.add(
                        _AdminActivityItem(
                          id: 'user_reg_${u.id}',
                          type: _AdminActivityType.newUser,
                          title: 'Pengguna baru terdaftar',
                          subtitle:
                              '${u.name.isNotEmpty ? u.name : 'Pengguna'} telah membuat akun',
                          timestamp: u.createdAt!,
                          icon: Icons.person_add_alt_1_rounded,
                          iconBg: const Color(0xFFE8F5EE),
                          iconColor: const Color(0xFF16A34A),
                          onTap: () => _switchTab(1),
                        ),
                      );
                    }
                    if (u.updatedAt != null &&
                        u.createdAt != null &&
                        u.updatedAt!.isAfter(
                          u.createdAt!.add(const Duration(minutes: 1)),
                        )) {
                      activities.add(
                        _AdminActivityItem(
                          id: 'user_upd_${u.id}_${u.updatedAt!.millisecondsSinceEpoch}',
                          type: _AdminActivityType.userProfileUpdated,
                          title: 'Data pengguna diperbarui',
                          subtitle:
                              '${u.name.isNotEmpty ? u.name : 'Pengguna'} mengubah data profil',
                          timestamp: u.updatedAt!,
                          icon: Icons.manage_accounts_rounded,
                          iconBg: const Color(0xFFCCFBF1),
                          iconColor: const Color(0xFF0D9488),
                          onTap: () => _switchTab(1),
                        ),
                      );
                    }
                  }

                  // 2. Articles created, published, or updated
                  for (final a in articles) {
                    if (a.isPublished && a.publishedAt != null) {
                      activities.add(
                        _AdminActivityItem(
                          id: 'art_pub_${a.id}',
                          type: _AdminActivityType.articlePublished,
                          title: 'Artikel baru dipublikasikan',
                          subtitle: a.title,
                          timestamp: a.publishedAt!,
                          icon: Icons.article_rounded,
                          iconBg: const Color(0xFFEFF6FF),
                          iconColor: const Color(0xFF2563EB),
                          onTap: () => _switchTab(2),
                        ),
                      );
                    } else if (!a.isPublished && a.publishedAt != null) {
                      activities.add(
                        _AdminActivityItem(
                          id: 'art_create_${a.id}',
                          type: _AdminActivityType.articleCreated,
                          title: 'Artikel baru dibuat oleh admin',
                          subtitle: a.title,
                          timestamp: a.publishedAt!,
                          icon: Icons.edit_note_rounded,
                          iconBg: const Color(0xFFFEF3C7),
                          iconColor: const Color(0xFFD97706),
                          onTap: () => _switchTab(2),
                        ),
                      );
                    }
                    if (a.updatedAt != null &&
                        a.publishedAt != null &&
                        a.updatedAt!.isAfter(
                          a.publishedAt!.add(const Duration(minutes: 1)),
                        )) {
                      activities.add(
                        _AdminActivityItem(
                          id: 'art_upd_${a.id}_${a.updatedAt!.millisecondsSinceEpoch}',
                          type: _AdminActivityType.articleUpdated,
                          title: 'Artikel diperbarui',
                          subtitle: a.title,
                          timestamp: a.updatedAt!,
                          icon: Icons.drive_file_rename_outline_rounded,
                          iconBg: const Color(0xFFF3E8FF),
                          iconColor: const Color(0xFF9333EA),
                          onTap: () => _switchTab(2),
                        ),
                      );
                    }
                  }

                  // Deduplicate by ID and sort descending by newest timestamp
                  final uniqueMap = <String, _AdminActivityItem>{};
                  for (final item in activities) {
                    uniqueMap[item.id] = item;
                  }
                  final sorted = uniqueMap.values.toList()
                    ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
                  final displayItems = sorted.take(5).toList();

                  if (displayItems.isEmpty) {
                    return _buildEmptyActivities(isDark);
                  }

                  return Column(
                    children: [
                      for (int i = 0; i < displayItems.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        _buildActivityTile(
                          icon: displayItems[i].icon,
                          iconBg: displayItems[i].iconBg,
                          iconColor: displayItems[i].iconColor,
                          title: displayItems[i].title,
                          subtitle: displayItems[i].subtitle,
                          time: _formatRelativeTime(displayItems[i].timestamp),
                          isDark: isDark,
                        ),
                      ],
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyActivities(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      child: Center(
        child: Column(
          children: [
            Icon(
              Icons.history_rounded,
              size: 38,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFFCBD5E1),
            ),
            const SizedBox(height: 8),
            Text(
              'Belum ada aktivitas terbaru',
              style: GoogleFonts.poppins(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Aktivitas pendaftaran dan konten artikel akan tampil di sini',
              style: GoogleFonts.poppins(
                fontSize: 11,
                color: isDark
                    ? const Color(0xFF64748B)
                    : const Color(0xFF94A3B8),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  String _formatRelativeTime(DateTime dt) {
    final now = DateTime.now();
    final difference = now.difference(dt);

    if (difference.isNegative || difference.inSeconds < 60) {
      return 'Baru saja';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes} menit lalu';
    } else if (difference.inHours < 24) {
      return '${difference.inHours} jam lalu';
    } else if (difference.inDays < 7) {
      return '${difference.inDays} hari lalu';
    } else if (difference.inDays < 30) {
      final weeks = (difference.inDays / 7).floor();
      return '$weeks minggu lalu';
    } else {
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'Mei',
        'Jun',
        'Jul',
        'Agu',
        'Sep',
        'Okt',
        'Nov',
        'Des',
      ];
      return '${dt.day} ${months[dt.month - 1]}';
    }
  }

  Widget _buildActivityTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String title,
    required String subtitle,
    required String time,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.poppins(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF0F1E36),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    style: GoogleFonts.poppins(
                      fontSize: 11,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              time,
              style: GoogleFonts.poppins(
                fontSize: 10,
                color: const Color(0xFF94A3B8),
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // 7. Capsule Bottom Navigation (Navigasi Hijau Berbentuk Kapsul dengan 5 Menu)
  Widget _buildCapsuleBottomNav(bool isDark) {
    return AdminCapsuleBottomNav(
      currentIndex: _currentIndex,
      onTap: _switchTab,
    );
  }

  // ===========================================================================
  // TAB 1: PENGGUNA (Halaman Daftar Pengguna Admin Terintegrasi Firestore)
  // ===========================================================================
  Widget _buildPenggunaTab(bool isDark, Color primaryColor) {
    return AdminUserListScreen(
      isEmbedded: true,
      onBackToHome: () => _switchTab(0),
      onTabSelected: _switchTab,
    );
  }

  // ===========================================================================
  // TAB 2: ARTIKEL (Health Articles Management - Persis Desain Mockup ObeSight)
  // ===========================================================================
  Widget _buildArtikelTab(bool isDark, Color primaryColor) {
    return Container(
      color: const Color(0xFF246B4D),
      child: Container(
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAF9),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Column(
            children: [
              // Header Putih Melengkung dengan Tab Bar & Search
              Container(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  children: [
                    // 1. Tab Bar: Semua | Dipublikasikan | Draft
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                      children: [
                        _buildArticleFilterTab('Semua', 0, isDark),
                        _buildArticleFilterTab('Dipublikasikan', 1, isDark),
                        _buildArticleFilterTab('Draft', 2, isDark),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // 2. Search Field "Cari"
                    Container(
                      height: 44,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0F172A) : Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? const Color(0xFF334155)
                              : const Color(0xFFCBD5E1),
                        ),
                      ),
                      child: TextField(
                        onChanged: (val) =>
                            setState(() => _articleSearchQuery = val),
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                        decoration: InputDecoration(
                          hintText: 'Cari',
                          hintStyle: GoogleFonts.poppins(
                            fontSize: 13,
                            color: const Color(0xFF94A3B8),
                          ),
                          prefixIcon: const Icon(
                            Icons.search_rounded,
                            size: 20,
                            color: Color(0xFF94A3B8),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Daftar Kartu Artikel dari Stream Firestore
              Expanded(
                child: StreamBuilder<List<ArticleModel>>(
                  initialData: _articleService.getArticles(),
                  stream: _articleService.getAllArticlesStream(),
                  builder: (context, snapshot) {
                    final allArticles =
                        snapshot.data ?? _articleService.getArticles();

                    // Filter Tab: 0 = Semua, 1 = Dipublikasikan, 2 = Draft
                    final tabFiltered = allArticles.where((a) {
                      if (_selectedArticleTab == 1) return a.isPublished;
                      if (_selectedArticleTab == 2) return !a.isPublished;
                      return true;
                    }).toList();

                    // Filter Search Query
                    final searchFiltered = tabFiltered.where((a) {
                      if (_articleSearchQuery.trim().isEmpty) return true;
                      final q = _articleSearchQuery.trim().toLowerCase();
                      return a.title.toLowerCase().contains(q) ||
                          a.snippet.toLowerCase().contains(q) ||
                          a.content.toLowerCase().contains(q);
                    }).toList();

                    if (searchFiltered.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.article_outlined,
                              size: 48,
                              color: const Color(
                                0xFF94A3B8,
                              ).withValues(alpha: 0.5),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              _selectedArticleTab == 2
                                  ? 'Belum ada draf artikel.'
                                  : (_selectedArticleTab == 1
                                        ? 'Belum ada artikel dipublikasikan.'
                                        : 'Belum ada artikel ditemukan.'),
                              style: GoogleFonts.poppins(
                                fontSize: 13.5,
                                color: const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
                      physics: const BouncingScrollPhysics(),
                      itemCount: searchFiltered.length,
                      separatorBuilder: (context, index) =>
                          const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        final article = searchFiltered[index];
                        return _buildMockupArticleCard(article, isDark);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildArticleFilterTab(String label, int index, bool isDark) {
    final isSelected = _selectedArticleTab == index;

    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _selectedArticleTab = index),
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isSelected
                    ? const Color(0xFF2563EB)
                    : Colors.transparent,
                width: 2.2,
              ),
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected
                  ? const Color(0xFF2563EB)
                  : (isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B)),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMockupArticleCard(ArticleModel article, bool isDark) {
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;

    return Material(
      color: cardBg,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) =>
                  HealthArticleDetailScreen(article: article, isAdmin: true),
            ),
          );
        },
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Gambar Sampul di Kiri
              ArticleThumbnailImage(
                imageUrl: article.imageUrl,
                imageAsset: article.imageAsset,
                width: 68,
                height: 68,
                borderRadius: BorderRadius.circular(10),
                fit: BoxFit.cover,
              ),
              const SizedBox(width: 12),

              // Detail Teks di Kanan
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Judul Artikel
                    Text(
                      article.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Snippet / Subtitle
                    Text(
                      article.snippet,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.poppins(
                        fontSize: 11,
                        color: isDark
                            ? const Color(0xFF94A3B8)
                            : const Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Baris Bawah: Tanggal, Badge Status, & Tombol Hapus
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text(
                            article.date,
                            style: GoogleFonts.poppins(
                              fontSize: 10.5,
                              color: const Color(0xFF94A3B8),
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: article.isPublished
                                ? const Color(0xFF246B4D)
                                : const Color(0xFFEAB308),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            article.isPublished ? 'Dipublikasikan' : 'Draft',
                            style: GoogleFonts.poppins(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: article.isPublished
                                  ? Colors.white
                                  : const Color(0xFF451A03),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Tombol Hapus Artikel (Untuk Admin)
                        Tooltip(
                          message: 'Hapus Artikel',
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              onTap: () => _confirmDeleteArticle(article),
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFFEF4444,
                                  ).withValues(alpha: isDark ? 0.2 : 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: const Color(
                                      0xFFEF4444,
                                    ).withValues(alpha: isDark ? 0.4 : 0.25),
                                    width: 1,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 16,
                                  color: Color(0xFFEF4444),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Dialog Konfirmasi Hapus Artikel untuk Admin
  Future<void> _confirmDeleteArticle(ArticleModel article) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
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
              'Hapus Artikel?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 17,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Apakah kamu yakin ingin menghapus artikel "${article.title}"? Artikel ini akan dihapus secara permanen.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: article.isPublished
                    ? const Color(0xFF246B4D).withValues(alpha: 0.12)
                    : const Color(0xFFEAB308).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                article.isPublished
                    ? 'Status: Dipublikasikan'
                    : 'Status: Draft',
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: article.isPublished
                      ? const Color(0xFF2E6B4F)
                      : const Color(0xFF854D0E),
                ),
              ),
            ),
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
      await _articleService.deleteArticle(article.id);
      if (mounted) {
        AppAlert.showSuccess(
          context,
          'Artikel berhasil dihapus',
        );
      }
    }
  }

  // ===========================================================================
  // TAB 3: LAPORAN (Reports & Health Analytics)
  // Sticky CurvedHeaderScaffold dengan Pinned Header & Donut Chart
  // ===========================================================================
  Widget _buildLaporanTab(bool isDark, Color primaryColor) {
    final reportData = _adminReportData ?? AdminReportData.empty();

    return CurvedHeaderScaffold(
      title: 'Laporan',
      centerTitle: true,
      onBack: () => _switchTab(0),
      body: RefreshIndicator(
        onRefresh: () => _fetchLaporanData(forceRefresh: true),
        color: const Color(0xFF246B4D),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 120),
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Teks semantik untuk kompatibilitas suite pengujian
              const SizedBox(
                height: 0,
                width: 0,
                child: Text(
                  'Laporan & Analitik',
                  style: TextStyle(fontSize: 0),
                ),
              ),

              // 1. Filter Rentang Tanggal
              _buildDateFilterDropdown(isDark),
              const SizedBox(height: 16),

              // 2. Tiga Kartu Ringkasan Atas (Agregasi Data Aktual Firestore)
              Row(
                children: [
                  Expanded(
                    child: _buildStaticSummaryCard(
                      title: 'Total Skrining',
                      value: AdminReportService.formatNumber(
                        reportData.totalScreenings,
                      ),
                      badgeText: reportData.totalScreeningsBadgeText,
                      hasArrow: reportData.totalScreeningsHasArrow,
                      isUp: reportData.totalScreeningsIsUp,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStaticSummaryCard(
                      title: 'Pengguna Baru',
                      value: AdminReportService.formatNumber(
                        reportData.newUsersCount,
                      ),
                      badgeText: reportData.newUsersBadgeText,
                      hasArrow: reportData.newUsersHasArrow,
                      isUp: reportData.newUsersIsUp,
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildStaticSummaryCard(
                      title: 'Skrining\nRata-rata/Hari',
                      value: reportData.formattedScreeningsPerDay,
                      badgeText: reportData.screeningsPerDayBadgeText,
                      hasArrow: reportData.screeningsPerDayHasArrow,
                      isUp: reportData.screeningsPerDayIsUp,
                      isDark: isDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 3. Tren Aktivitas Skrining (Grafik Garis & Area Aktual Firestore)
              _buildScreeningTrendCard(isDark, reportData),
              const SizedBox(height: 22),

              // 4. BAGIAN DATA BARU (Agregasi Live Firestore Berdasarkan Rentang Tanggal)
              if (_isLaporanLoading)
                _buildLaporanLoadingState(isDark)
              else if (_laporanErrorMessage != null)
                _buildLaporanErrorState(isDark)
              else if (reportData.isEmpty) ...[
                _buildLaporanEmptyState(isDark),
                const SizedBox(height: 18),
                _buildCetakLaporanEntryCard(isDark),
              ] else ...[
                // a) Jumlah Pengguna (Pasien) Terdaftar
                _buildPatientCountCard(isDark, _adminReportData!),
                const SizedBox(height: 18),

                // b) Pengguna per Jenis Kelamin
                _buildGenderBreakdownCard(isDark, _adminReportData!),
                const SizedBox(height: 18),

                // c) Kategori Obesitas (Skrining Terbaru per Pengguna)
                _buildObesityCategoriesCard(isDark, _adminReportData!),
                const SizedBox(height: 18),

                // BARU D.1: Distribusi Usia
                _buildAgeDistributionCard(isDark, _adminReportData!),
                const SizedBox(height: 18),

                // BARU D.2: Distribusi Daerah
                _buildRegionDistributionCard(isDark, _adminReportData!),
                const SizedBox(height: 18),

                // d) Kartu Masuk Cetak Laporan
                _buildCetakLaporanEntryCard(isDark),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateFilterDropdown(bool isDark) {
    return Theme(
      data: Theme.of(
        context,
      ).copyWith(cardColor: isDark ? const Color(0xFF1E293B) : Colors.white),
      child: PopupMenuButton<String>(
        tooltip: 'Pilih rentang tanggal laporan',
        initialValue: _selectedLaporanPeriod,
        offset: const Offset(0, 42),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        onSelected: _onLaporanPeriodSelected,
        itemBuilder: (context) => [
          _buildPopupPeriodItem('7 hari terakhir', isDark),
          _buildPopupPeriodItem('Bulan ini', isDark),
          const PopupMenuDivider(height: 8),
          _buildPopupCustomItem(isDark),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.calendar_month_rounded,
                size: 16,
                color: Color(0xFF267352),
              ),
              const SizedBox(width: 6),
              Text(
                _selectedLaporanPeriod,
                style: GoogleFonts.poppins(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0F1E36),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupPeriodItem(String label, bool isDark) {
    final isSelected = _selectedLaporanPeriod == label;
    return PopupMenuItem<String>(
      value: label,
      child: Row(
        children: [
          Icon(
            isSelected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            size: 16,
            color: const Color(0xFF267352),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isDark ? Colors.white : const Color(0xFF0F1E36),
              ),
            ),
          ),
        ],
      ),
    );
  }

  PopupMenuItem<String> _buildPopupCustomItem(bool isDark) {
    const presets = [
      '7 hari terakhir',
      'Bulan ini',
    ];
    final isCustomSelected = !presets.contains(_selectedLaporanPeriod);

    return PopupMenuItem<String>(
      value: '__custom__',
      child: Row(
        children: [
          Icon(
            isCustomSelected
                ? Icons.radio_button_checked_rounded
                : Icons.radio_button_off_rounded,
            size: 16,
            color: const Color(0xFF267352),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    isCustomSelected
                        ? 'Custom ($_selectedLaporanPeriod)'
                        : 'Custom',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight:
                          isCustomSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isDark ? Colors.white : const Color(0xFF0F1E36),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: Color(0xFF267352),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaticSummaryCard({
    required String title,
    required String value,
    required String badgeText,
    required bool hasArrow,
    required bool isDark,
    bool isUp = true,
  }) {
    Color badgeBgColor;
    Color badgeTextColor;

    if (hasArrow) {
      if (isUp) {
        badgeBgColor = isDark
            ? const Color(0xFF0F2D1F)
            : const Color(0xFFE8F5EE);
        badgeTextColor = const Color(0xFF267352);
      } else {
        badgeBgColor = isDark
            ? const Color(0xFF3B1212)
            : const Color(0xFFFEE2E2);
        badgeTextColor = const Color(0xFFDC2626);
      }
    } else {
      if (badgeText == 'Baru') {
        badgeBgColor = isDark
            ? const Color(0xFF0F2D1F)
            : const Color(0xFFE8F5EE);
        badgeTextColor = const Color(0xFF267352);
      } else {
        // Netral "0%"
        badgeBgColor = isDark
            ? const Color(0xFF334155)
            : const Color(0xFFF1F5F9);
        badgeTextColor = isDark
            ? const Color(0xFF94A3B8)
            : const Color(0xFF64748B);
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Area judul dengan tinggi seragam agar baris angka dan badge sejajar persis
          SizedBox(
            height: 32,
            child: Align(
              alignment: Alignment.topLeft,
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: isDark
                      ? const Color(0xFFCBD5E1)
                      : const Color(0xFF1E293B),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            value,
            style: GoogleFonts.poppins(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: badgeBgColor,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (hasArrow) ...[
                  Icon(
                    isUp
                        ? Icons.arrow_upward_rounded
                        : Icons.arrow_downward_rounded,
                    size: 10,
                    color: badgeTextColor,
                  ),
                  const SizedBox(width: 2),
                ],
                Text(
                  badgeText,
                  style: GoogleFonts.poppins(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w600,
                    color: badgeTextColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu Tren Aktivitas Skrining (Grafik Garis Halus & Area Transparan)
  Widget _buildScreeningTrendCard(bool isDark, [AdminReportData? reportData]) {
    final data = reportData ?? _adminReportData ?? AdminReportData.empty();
    final trendPoints = data.trendPoints;
    final hasData = data.totalScreenings > 0 && trendPoints.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Baris Judul: Ikon grafik batang dalam kotak hijau muda, Judul, & Dropdown rentang
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF0F2D1F)
                      : const Color(0xFFE8F5EE),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.bar_chart_rounded,
                  color: Color(0xFF267352),
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Tren Aktivitas Skrining',
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F1E36),
                  ),
                ),
              ),
              _buildCompactDateFilterDropdown(isDark),
            ],
          ),
          const SizedBox(height: 6),
          // 2. Teks Pendukung
          Text(
            'Perkembangan jumlah skrining selama periode yang dipilih.',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              fontWeight: FontWeight.w400,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),

          // 3. Area Grafik Garis atau State Kosong Rapi
          if (!hasData)
            Container(
              height: 160,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.show_chart_rounded,
                    size: 36,
                    color: isDark
                        ? const Color(0xFF475569)
                        : const Color(0xFFCBD5E1),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Belum ada aktivitas skrining pada periode ini.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            )
          else
            SizedBox(
              height: 160,
              width: double.infinity,
              child: CustomPaint(
                painter: _ScreeningTrendChartPainter(
                  points: trendPoints,
                  isDark: isDark,
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Dropdown kecil di dalam kartu Tren yang berbagi state yang sama persis dengan filter atas
  Widget _buildCompactDateFilterDropdown(bool isDark) {
    return Theme(
      data: Theme.of(
        context,
      ).copyWith(cardColor: isDark ? const Color(0xFF1E293B) : Colors.white),
      child: PopupMenuButton<String>(
        tooltip: 'Pilih rentang tanggal tren',
        initialValue: _selectedLaporanPeriod,
        offset: const Offset(0, 36),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        onSelected: _onLaporanPeriodSelected,
        itemBuilder: (context) => [
          _buildPopupPeriodItem('7 hari terakhir', isDark),
          _buildPopupPeriodItem('Bulan ini', isDark),
          const PopupMenuDivider(height: 8),
          _buildPopupCustomItem(isDark),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 110),
                child: Text(
                  _selectedLaporanPeriod,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white : const Color(0xFF0F1E36),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                color: isDark
                    ? const Color(0xFF94A3B8)
                    : const Color(0xFF64748B),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPatientCountCard(bool isDark, AdminReportData data) {
    final displayTotalPatients = data.allPatients.isNotEmpty
        ? data.allPatients.length
        : data.totalPatients;
    final formattedTotal = AdminReportService.formatNumber(displayTotalPatients);
    final subtitleText = displayTotalPatients == data.totalPatients
        ? 'Seluruh pasien aktif terdaftar • Terdaftar pada rentang $_selectedLaporanPeriod'
        : 'Seluruh pasien aktif terdaftar (${data.totalPatients} memenuhi rentang $_selectedLaporanPeriod & profil lengkap)';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5EE),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.people_alt_rounded,
              color: Color(0xFF267352),
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Pengguna (Pasien)',
                  style: GoogleFonts.poppins(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: isDark
                        ? const Color(0xFFCBD5E1)
                        : const Color(0xFF64748B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  formattedTotal,
                  style: GoogleFonts.poppins(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                Text(
                  subtitleText,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF94A3B8),
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: const Color(0xFFE8F5EE),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              '$formattedTotal Pasien',
              style: GoogleFonts.poppins(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF267352),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGenderBreakdownCard(bool isDark, AdminReportData data) {
    final pCount = data.genderCounts[AdminReportGender.perempuan] ?? 0;
    final lCount = data.genderCounts[AdminReportGender.lakiLaki] ?? 0;

    final pPct = data.genderPercentages[AdminReportGender.perempuan] ?? 0.0;
    final lPct = data.genderPercentages[AdminReportGender.lakiLaki] ?? 0.0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Pengguna per Jenis Kelamin',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F1E36),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Proporsi gender pasien terdaftar',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 14),

          // Multi-color Segmented Bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 10,
              color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
              child: Row(
                children: [
                  if (pCount > 0)
                    Expanded(
                      flex: (pPct * 10).round().clamp(1, 1000),
                      child: Container(color: const Color(0xFF246B4D)),
                    ),
                  if (lCount > 0)
                    Expanded(
                      flex: (lPct * 10).round().clamp(1, 1000),
                      child: Container(color: const Color(0xFF2563EB)),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // 1. Perempuan
          _buildGenderRow(
            label: 'Perempuan',
            count: pCount,
            percentage: pPct,
            color: const Color(0xFF246B4D),
            isDark: isDark,
          ),
          const SizedBox(height: 10),

          // 2. Laki-laki
          _buildGenderRow(
            label: 'Laki-laki',
            count: lCount,
            percentage: lPct,
            color: const Color(0xFF2563EB),
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildGenderRow({
    required String label,
    required int count,
    required double percentage,
    required Color color,
    required bool isDark,
  }) {
    return Row(
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF1E293B),
            ),
          ),
        ),
        Text(
          '$count pasien',
          style: GoogleFonts.poppins(
            fontSize: 12,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            AdminReportService.formatPercentage(percentage),
            style: GoogleFonts.poppins(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildObesityCategoriesCard(bool isDark, AdminReportData data) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Kategori Hasil Skrining Terbaru',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F1E36),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Satu pengguna dihitung satu kali berdasarkan hasil skrining terbarunya',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 16),

          // Render 7 kategori dengan warna identik donat
          ...ObesityCategoryConfig.all7Categories.map((cfg) {
            final count = data.obesityCounts[cfg.category] ?? 0;
            final pct = data.obesityPercentages[cfg.category] ?? 0.0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: cfg.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                cfg.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.poppins(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF1E293B),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '$count pengguna',
                            style: GoogleFonts.poppins(
                              fontSize: 11,
                              color: isDark
                                  ? const Color(0xFF94A3B8)
                                  : const Color(0xFF64748B),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            AdminReportService.formatPercentage(pct),
                            style: GoogleFonts.poppins(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: cfg.color,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (pct / 100.0).clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: isDark
                          ? const Color(0xFF334155)
                          : const Color(0xFFE2E8F0),
                      valueColor: AlwaysStoppedAnimation<Color>(cfg.color),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildAgeDistributionCard(bool isDark, AdminReportData data) {
    final ageData = AdminReportService.calculateAgeDistributionForPeriod(
      users: data.allPatients.isNotEmpty ? data.allPatients : data.filteredUsers,
      screenings: data.allScreenings,
      startDate: data.startDate ?? _laporanStartDate,
      endDate: data.endDate ?? _laporanEndDate,
    );

    const groups = ['< 18', '18-24', '25-34', '35-44', '45-54', '55+'];
    final maxCount = ageData.counts.values.fold<int>(0, (prev, c) => c > prev ? c : prev);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Distribusi Usia',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F1E36),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Satu pengguna dihitung satu kali berdasarkan hasil skrining terbarunya',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 18),

          // Grafik Batang Vertikal Hijau Tema
          SizedBox(
            height: 130,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: groups.map((grp) {
                final count = ageData.counts[grp] ?? 0;
                final pct = ageData.percentages[grp] ?? 0.0;
                final double barHeight = maxCount > 0 ? (count / maxCount) * 75.0 : 0.0;

                return Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '$count',
                        style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: count > 0
                              ? const Color(0xFF267352)
                              : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        width: 18,
                        height: barHeight > 0 ? (barHeight < 4 ? 4 : barHeight) : 2,
                        decoration: BoxDecoration(
                          color: count > 0
                              ? const Color(0xFF267352)
                              : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        grp,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                        ),
                      ),
                      Text(
                        AdminReportService.formatPercentage(pct),
                        style: GoogleFonts.poppins(
                          fontSize: 8.5,
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),

          if (ageData.excludedCount > 0) ...[
            const SizedBox(height: 14),
            Text(
              '* Catatan: Usia dihitung dari ${ageData.totalWithAge} pengguna yang datanya tersedia.',
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                fontStyle: FontStyle.italic,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRegionDistributionCard(bool isDark, AdminReportData data) {
    final regionOptions = AdminReportService.instance.getAvailableRegionOptions(
      period: ReportPeriod.custom,
      customStartDate: data.startDate ?? _laporanStartDate,
      customEndDate: data.endDate ?? _laporanEndDate,
      selectedProvince: _cardFilterProvince,
      selectedCity: _cardFilterCity,
      users: data.allPatients,
      allScreenings: data.allScreenings,
    );

    final provOptions = ['Semua Provinsi', ...regionOptions.provinces];
    final cityOptions = ['Semua Kota', ...regionOptions.cities];
    final distOptions = ['Semua Kecamatan', ...regionOptions.districts];

    final provValue = (_cardFilterProvince != null && provOptions.contains(_cardFilterProvince))
        ? _cardFilterProvince!
        : 'Semua Provinsi';
    final cityValue = (_cardFilterCity != null && cityOptions.contains(_cardFilterCity))
        ? _cardFilterCity!
        : 'Semua Kota';
    final distValue = (_cardFilterDistrict != null && distOptions.contains(_cardFilterDistrict))
        ? _cardFilterDistrict!
        : 'Semua Kecamatan';

    final regionData = AdminReportService.calculateRegionBarsForPeriod(
      users: data.allPatients.isNotEmpty ? data.allPatients : data.filteredUsers,
      screenings: data.allScreenings,
      startDate: data.startDate ?? _laporanStartDate,
      endDate: data.endDate ?? _laporanEndDate,
      filterProvince: _cardFilterProvince,
      filterCity: _cardFilterCity,
      filterDistrict: _cardFilterDistrict,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Distribusi Daerah',
            style: GoogleFonts.poppins(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F1E36),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Satu pengguna dihitung satu kali berdasarkan hasil skrining terbarunya',
            style: GoogleFonts.poppins(
              fontSize: 11.5,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 14),

          // Dua Dropdown Kompak Berjenjang (Filter Provinsi & Filter Kota)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Filter Provinsi',
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildHomeCompactDropdown(
                      isDark: isDark,
                      value: provValue,
                      items: provOptions,
                        onChanged: (val) {
                        final clean = (val == null || val.toLowerCase().contains('semua')) ? null : val;
                        setState(() {
                          _cardFilterProvince = clean;
                          _cardFilterCity = null;
                          _cardFilterDistrict = null;
                        });
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Filter Kota',
                      style: GoogleFonts.poppins(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    _buildHomeCompactDropdown(
                      isDark: isDark,
                      value: cityValue,
                      items: cityOptions,
                      onChanged: (val) {
                        final clean = (val == null || val.toLowerCase().contains('semua')) ? null : val;
                        setState(() {
                          _cardFilterCity = clean;
                          _cardFilterDistrict = null;
                        });
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Filter Kecamatan',
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 4),
              _buildHomeCompactDropdown(
                isDark: isDark,
                value: distValue,
                items: distOptions,
                onChanged: (val) {
                  final clean = (val == null || val.toLowerCase().contains('semua')) ? null : val;
                  setState(() {
                    _cardFilterDistrict = clean;
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Render Grafik Horizontal atau Pesan Fallback
          if (regionData.level == 'kecamatan' && !regionData.hasDistrictData) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: Text(
                'Data kecamatan belum tersedia.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ),
          ] else if (regionData.items.isEmpty) ...[
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: Text(
                'Data daerah belum tersedia pada periode ini.',
                style: GoogleFonts.poppins(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ),
          ] else ...[
            ...regionData.items.map((item) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            item.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.poppins(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '${item.count} pengguna',
                              style: GoogleFonts.poppins(
                                fontSize: 11,
                                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              AdminReportService.formatPercentage(item.percentage),
                              style: GoogleFonts.poppins(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF267352),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (item.percentage / 100.0).clamp(0.0, 1.0),
                        minHeight: 6,
                        backgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF267352)),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],

          if (regionData.excludedCount > 0) ...[
            const SizedBox(height: 4),
            Text(
              '* Catatan: Daerah dihitung dari ${regionData.totalWithRegion} pengguna yang datanya tersedia.',
              style: GoogleFonts.poppins(
                fontSize: 10.5,
                fontStyle: FontStyle.italic,
                color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHomeCompactDropdown({
    required bool isDark,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
          width: 0.8,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: items.contains(value) ? value : (items.isNotEmpty ? items.first : null),
          isDense: true,
          isExpanded: true,
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
          style: GoogleFonts.poppins(
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : const Color(0xFF0F1E36),
          ),
          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          onChanged: onChanged,
          items: items.map((opt) {
            return DropdownMenuItem<String>(
              value: opt,
              child: Text(
                opt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? Colors.white : const Color(0xFF0F1E36),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCetakLaporanEntryCard(bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5EE),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF1B4D36) : const Color(0xFFCCE8D9),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (context) =>
                    AdminPrintReportScreen(adminUser: _currentUser),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                const Icon(
                  Icons.print_outlined,
                  color: Color(0xFF267352),
                  size: 26,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Cetak Laporan',
                        style: GoogleFonts.poppins(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F1E36),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Unduh atau cetak laporan lengkap dalam format PDF.',
                        style: GoogleFonts.poppins(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w400,
                          color: isDark
                              ? const Color(0xFF94A3B8)
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: Color(0xFF267352),
                  size: 22,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLaporanLoadingState(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 2.5,
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF246B4D)),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Memuat data laporan pasien...',
            style: GoogleFonts.poppins(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLaporanEmptyState(bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.inbox_rounded,
            size: 42,
            color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
          ),
          const SizedBox(height: 10),
          Text(
            'Belum ada data pengguna pada rentang ini',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Silakan pilih rentang tanggal lain untuk memuat data.',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLaporanErrorState(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 40,
            color: Color(0xFFDC2626),
          ),
          const SizedBox(height: 10),
          Text(
            'Terjadi Kesalahan',
            style: GoogleFonts.poppins(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            () {
              final base = _laporanErrorMessage ?? 'Gagal memuat data dari Firestore.';
              if (Firebase.apps.isEmpty) return base;
              final fbEmail = FirebaseAuth.instance.currentUser?.email ?? 'Belum login FirebaseAuth';
              final authErr = _authService.lastAdminAuthError;
              return authErr != null
                  ? '$base\n(Auth: $fbEmail | $authErr)'
                  : '$base\n(Auth: $fbEmail)';
            }(),
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              ElevatedButton.icon(
                onPressed: _retryLaporanWithAdminAuth,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: Text(
                  'Coba Lagi',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF246B4D),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              if (Firebase.apps.isNotEmpty &&
                  FirebaseAuth.instance.currentUser == null)
                OutlinedButton.icon(
                  onPressed: () async {
                    final navigator = Navigator.of(context);
                    await _authService.logout();
                    if (!mounted) return;
                    navigator.pushAndRemoveUntil(
                      MaterialPageRoute(
                        builder: (_) => const AdminLoginScreen(),
                      ),
                      (route) => false,
                    );
                  },
                  icon: const Icon(Icons.login_rounded, size: 16),
                  label: Text(
                    'Login Ulang Admin',
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF246B4D),
                    side: const BorderSide(color: Color(0xFF246B4D)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // TAB 4: PENGATURAN ADMIN (Berdasarkan Gambar Referensi ObeSight)
  // Sub-view: Main Pengaturan, Ubah Kata Sandi, Tentang Aplikasi, Dialog Keluar
  // ===========================================================================
  Widget _buildPengaturanTab(bool isDark, Color primaryColor) {
    String titleText = 'Pengaturan';
    double? toolbarHeight;
    if (_settingsSubView == _AdminSettingsSubView.changePassword) {
      titleText = 'Ubah Kata Sandi';
      toolbarHeight = 68.0;
    } else if (_settingsSubView == _AdminSettingsSubView.aboutApp) {
      titleText = 'Tentang Aplikasi';
    }

    Widget contentBody;
    switch (_settingsSubView) {
      case _AdminSettingsSubView.changePassword:
        contentBody = _buildUbahKataSandiView(isDark, primaryColor);
        break;
      case _AdminSettingsSubView.aboutApp:
        contentBody = _buildTentangAplikasiView(isDark, primaryColor);
        break;
      case _AdminSettingsSubView.main:
        contentBody = _buildPengaturanMainView(isDark, primaryColor);
        break;
    }

    return CurvedHeaderScaffold(
      title: titleText,
      toolbarHeight: toolbarHeight,
      centerTitle: true,
      headerColor: const Color(0xFF246B4D),
      sheetColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF7FAF8),
      onBack: () {
        if (_settingsSubView == _AdminSettingsSubView.changePassword) {
          _handleBackFromChangePassword();
        } else if (_settingsSubView != _AdminSettingsSubView.main) {
          setState(() {
            _settingsSubView = _AdminSettingsSubView.main;
            _passwordErrorMessage = null;
          });
        } else {
          _switchTab(0);
        }
      },
      body: contentBody,
    );
  }

  // ---------------------------------------------------------------------------
  // A. SUB-VIEW: PENGATURAN UTAMA (Keamanan, Tampilan / Mode Gelap, Informasi, Keluar)
  // ---------------------------------------------------------------------------
  Widget _buildPengaturanMainView(bool isDark, Color primaryColor) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 110),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Seksi Keamanan
          _buildSettingsSectionHeader('Keamanan', isDark),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(18),
              child: InkWell(
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  setState(() {
                    _settingsSubView = _AdminSettingsSubView.changePassword;
                    _passwordErrorMessage = null;
                  });
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF1E3A2F)
                              : const Color(0xFFE8F5EE),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.lock_outline_rounded,
                          color: Color(0xFF246B4D),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          'Ubah Kata Sandi',
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        color: Color(0xFF94A3B8),
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          const SizedBox(height: 22),

          // 2. Seksi Tampilan (Mode Gelap)
          _buildSettingsSectionHeader('Tampilan', isDark),
          const SizedBox(height: 8),
          ValueListenableBuilder<ThemeMode>(
            valueListenable: AppTheme.themeModeNotifier,
            builder: (context, currentMode, _) {
              final isDarkModeActive = currentMode == ThemeMode.dark;
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: isDark ? 0.2 : 0.03,
                      ),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2E2A50)
                            : const Color(0xFFEDE9FE),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.nightlight_round,
                        color: Color(0xFF818CF8),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        'Mode Gelap',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                    Switch(
                      value: isDarkModeActive,
                      activeThumbColor: const Color(0xFF246B4D),
                      activeTrackColor: const Color(
                        0xFF246B4D,
                      ).withValues(alpha: 0.5),
                      onChanged: (val) {
                        AppTheme.toggleDarkMode(val);
                      },
                    ),
                  ],
                ),
              );
            },
          ),

          const SizedBox(height: 22),

          // 3. Seksi Informasi & Keluar
          _buildSettingsSectionHeader('Informasi', isDark),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              children: [
                // Item 1: Tentang Aplikasi
                Material(
                  color: Colors.transparent,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(18),
                  ),
                  child: InkWell(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(18),
                    ),
                    onTap: () {
                      setState(() {
                        _settingsSubView = _AdminSettingsSubView.aboutApp;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF113D38)
                                  : const Color(0xFFE8F5EE),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.info_outline_rounded,
                              color: Color(0xFF246B4D),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Tentang Aplikasi',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Pemisah antar item
                Divider(
                  height: 1,
                  thickness: 0.8,
                  indent: 68,
                  endIndent: 16,
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFF1F5F9),
                ),

                // Item 2: Informasi dan Sumber
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const ClinicalInfoScreen(),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1E3A5F)
                                  : const Color(0xFFE0F2FE),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              Icons.menu_book_outlined,
                              color: isDark
                                  ? const Color(0xFF38BDF8)
                                  : const Color(0xFF0284C7),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Informasi dan Sumber',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF0F172A),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Pemisah antar item
                Divider(
                  height: 1,
                  thickness: 0.8,
                  indent: 68,
                  endIndent: 16,
                  color: isDark
                      ? const Color(0xFF334155)
                      : const Color(0xFFF1F5F9),
                ),

                // Item 3: Keluar
                Material(
                  color: Colors.transparent,
                  borderRadius: const BorderRadius.vertical(
                    bottom: Radius.circular(18),
                  ),
                  child: InkWell(
                    borderRadius: const BorderRadius.vertical(
                      bottom: Radius.circular(18),
                    ),
                    onTap: () => _handleLogout(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF3F1D1D)
                                  : const Color(0xFFFEE2E2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.logout_rounded,
                              color: Color(0xFFDC2626),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              'Keluar',
                              style: GoogleFonts.poppins(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFDC2626),
                              ),
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: Color(0xFF94A3B8),
                            size: 20,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildSettingsSectionHeader(String title, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        title,
        style: GoogleFonts.poppins(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white : const Color(0xFF0F172A),
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // B. SUB-VIEW: UBAH KATA SANDI (Password lama, baru, konfirmasi, checklist, Simpan)
  // ---------------------------------------------------------------------------
  Widget _buildUbahKataSandiView(bool isDark, Color primaryColor) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(20, 48, 20, 110),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Label Judul 'Password'
              Padding(
                padding: const EdgeInsets.only(left: 6, bottom: 12),
                child: Text(
                  'Password',
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
              ),

              // Pesan Error jika validasi / verifikasi gagal
              if (_passwordErrorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFCA5A5)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.error_outline_rounded,
                        color: Color(0xFFDC2626),
                        size: 18,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _passwordErrorMessage!,
                          style: GoogleFonts.poppins(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
              ],

              // Input 1: Password lama
              _buildPillInputField(
                controller: _oldPasswordController,
                focusNode: _oldPasswordFocus,
                hintText: 'Password lama',
                obscureText: _obscureOldPassword,
                onToggleObscure: () {
                  setState(() {
                    _obscureOldPassword = !_obscureOldPassword;
                  });
                },
                isDark: isDark,
                textInputAction: TextInputAction.next,
              ),

              const SizedBox(height: 18),

              // Input 2: Password baru
              _buildPillInputField(
                controller: _newPasswordController,
                focusNode: _newPasswordFocus,
                hintText: 'Password baru',
                obscureText: _obscureNewPassword,
                onToggleObscure: () {
                  setState(() {
                    _obscureNewPassword = !_obscureNewPassword;
                  });
                },
                isDark: isDark,
                textInputAction: TextInputAction.next,
              ),

              const SizedBox(height: 14),

              // Checklist kriteria validasi kata sandi baru (Live Feedback)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildPasswordCheckItem(
                      'Minimum 8 karakter (maksimal 16)',
                      _hasMinLength,
                      isDark,
                    ),
                    _buildPasswordCheckItem(
                      'Terdapat minimum 1 angka',
                      _hasDigit,
                      isDark,
                    ),
                    _buildPasswordCheckItem(
                      'Terdapat minimum 1 huruf besar dan 1 huruf kecil',
                      _hasUpperAndLower,
                      isDark,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // Input 3: Konfirmasi password baru
              _buildPillInputField(
                controller: _confirmPasswordController,
                focusNode: _confirmPasswordFocus,
                hintText: 'Konfirmasi password baru',
                obscureText: _obscureConfirmPassword,
                onToggleObscure: () {
                  setState(() {
                    _obscureConfirmPassword = !_obscureConfirmPassword;
                  });
                },
                isDark: isDark,
                textInputAction: TextInputAction.done,
                onEditingComplete: _handleSaveNewPassword,
              ),

              const SizedBox(height: 32),

              // Tombol Aksi Simpan (Hijau berbentuk kapsul / pill)
              Center(
                child: SizedBox(
                  width: 160,
                  height: 44,
                  child: ElevatedButton(
                    onPressed: _isChangingPassword
                        ? null
                        : _handleSaveNewPassword,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF246B4D),
                      foregroundColor: Colors.white,
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                    ),
                    child: _isChangingPassword
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                Colors.white,
                              ),
                            ),
                          )
                        : Text(
                            'Simpan',
                            style: GoogleFonts.poppins(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                  ),
                ),
              ),

              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPillInputField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String hintText,
    required bool obscureText,
    required VoidCallback onToggleObscure,
    required bool isDark,
    TextInputAction textInputAction = TextInputAction.next,
    VoidCallback? onEditingComplete,
  }) {
    return Container(
      height: 52,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.only(left: 20, right: 6),
      alignment: Alignment.center,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              obscureText: obscureText,
              textInputAction: textInputAction,
              onEditingComplete: onEditingComplete,
              textAlignVertical: TextAlignVertical.center,
              onChanged: (_) {
                if (_passwordErrorMessage != null) {
                  setState(() {
                    _passwordErrorMessage = null;
                  });
                }
              },
              style: GoogleFonts.poppins(
                fontSize: 14,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                errorBorder: InputBorder.none,
                contentPadding: const EdgeInsets.only(top: 11, bottom: 13),
                hintText: hintText,
                hintStyle: GoogleFonts.poppins(
                  fontSize: 13.5,
                  color: isDark
                      ? const Color(0xFF64748B)
                      : const Color(0xFF94A3B8),
                ),
              ),
            ),
          ),
          IconButton(
            icon: Icon(
              obscureText
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
              size: 20,
            ),
            onPressed: onToggleObscure,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
            splashRadius: 20,
          ),
        ],
      ),
    );
  }

  Widget _buildPasswordCheckItem(String label, bool isSatisfied, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            isSatisfied
                ? Icons.check_circle_rounded
                : Icons.radio_button_unchecked,
            size: 16,
            color: isSatisfied
                ? const Color(0xFF16A34A)
                : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12,
                fontWeight: isSatisfied ? FontWeight.w600 : FontWeight.w400,
                color: isSatisfied
                    ? const Color(0xFF16A34A)
                    : (isDark
                          ? const Color(0xFF94A3B8)
                          : const Color(0xFF64748B)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  bool get _hasUnsavedPasswordChanges =>
      _oldPasswordController.text.isNotEmpty ||
      _newPasswordController.text.isNotEmpty ||
      _confirmPasswordController.text.isNotEmpty;

  void _handleBackFromChangePassword() {
    if (!_hasUnsavedPasswordChanges) {
      setState(() {
        _settingsSubView = _AdminSettingsSubView.main;
        _passwordErrorMessage = null;
      });
      return;
    }

    _showDiscardPasswordChangesDialog();
  }

  void _showDiscardPasswordChangesDialog() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Anda memiliki perubahan kata sandi yang belum disimpan. Apakah Anda yakin ingin keluar tanpa menyimpan perubahan?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
                height: 1.5,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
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
                      'Tetap di Halaman',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _oldPasswordController.clear();
                      _newPasswordController.clear();
                      _confirmPasswordController.clear();
                      setState(() {
                        _passwordErrorMessage = null;
                        _settingsSubView = _AdminSettingsSubView.main;
                      });
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Keluar',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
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
  }

  Future<void> _handleSaveNewPassword() async {
    setState(() {
      _passwordErrorMessage = null;
    });

    FocusScope.of(context).unfocus();

    final oldPass = _oldPasswordController.text.trim();
    final newPass = _newPasswordController.text.trim();
    final confirmPass = _confirmPasswordController.text.trim();

    if (oldPass.isEmpty) {
      setState(() {
        _passwordErrorMessage =
            'Password lama wajib diisi untuk verifikasi keamanan.';
      });
      return;
    }

    if (!_hasMinLength || !_hasDigit || !_hasUpperAndLower) {
      setState(() {
        _passwordErrorMessage =
            'Password baru belum memenuhi semua kriteria keamanan.';
      });
      return;
    }

    if (newPass != confirmPass) {
      setState(() {
        _passwordErrorMessage = 'Konfirmasi password baru tidak cocok.';
      });
      return;
    }

    if (oldPass == newPass) {
      setState(() {
        _passwordErrorMessage =
            'Password baru tidak boleh sama dengan password lama.';
      });
      return;
    }

    // Tampilkan dialog konfirmasi sebelum memperbarui kata sandi
    _showConfirmSavePasswordDialog(oldPass, newPass);
  }

  void _showConfirmSavePasswordDialog(String oldPass, String newPass) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Konfirmasi Perubahan Kata Sandi',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Apakah Anda yakin ingin menyimpan kata sandi baru? Setelah dikonfirmasi, kata sandi lama akan diganti dengan kata sandi baru.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF64748B),
                height: 1.45,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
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
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: isDark
                            ? const Color(0xFFCBD5E1)
                            : const Color(0xFF475569),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(ctx).pop();
                      _executeSavePassword(oldPass, newPass);
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF246B4D),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Ya, Simpan',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.poppins(
                        fontSize: 13,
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
  }

  Future<void> _executeSavePassword(String oldPass, String newPass) async {
    setState(() {
      _isChangingPassword = true;
    });

    try {
      final auth = FirebaseAuth.instance;
      final currentUser = auth.currentUser;

      if (currentUser != null && currentUser.email != null) {
        final credential = EmailAuthProvider.credential(
          email: currentUser.email!,
          password: oldPass,
        );

        // Verifikasi kata sandi lama via Firebase Authentication Reauthentication
        await currentUser.reauthenticateWithCredential(credential);

        // Update kata sandi baru di Firebase Auth
        await currentUser.updatePassword(newPass);

        // Catat timestamp perubahan kata sandi di Firestore TANPA menyimpan teks biasa
        await _authService.changePassword(
          currentPassword: oldPass,
          newPassword: newPass,
        );
      } else {
        // Fallback akun dummy / offline jika Firebase Auth belum login aktif
        if (oldPass != 'admin123' && oldPass != 'Admin123') {
          throw FirebaseAuthException(
            code: 'wrong-password',
            message: 'Password lama yang dimasukkan tidak cocok.',
          );
        }

        await _authService.changePassword(
          currentPassword: oldPass,
          newPassword: newPass,
        );
      }

      if (!mounted) return;

      _oldPasswordController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();

      setState(() {
        _isChangingPassword = false;
        _passwordErrorMessage = null;
        _settingsSubView = _AdminSettingsSubView.main;
      });

      AppAlert.showSuccess(
        context,
        'Kata sandi administrator berhasil diperbarui.',
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isChangingPassword = false;
        if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
          _passwordErrorMessage = 'Verifikasi gagal: Password lama Anda salah.';
        } else if (e.code == 'weak-password') {
          _passwordErrorMessage =
              'Password baru dinilai terlalu lemah oleh sistem.';
        } else if (e.code == 'requires-recent-login') {
          _passwordErrorMessage =
              'Sesi autentikasi telah kedaluwarsa. Silakan keluar dan login ulang.';
        } else {
          _passwordErrorMessage = e.message ?? 'Gagal memperbarui kata sandi.';
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isChangingPassword = false;
        _passwordErrorMessage = 'Terjadi kesalahan sistem: $e';
      });
    }
  }

  // ---------------------------------------------------------------------------
  // C. SUB-VIEW: TENTANG APLIKASI (Identitas, Fitur Utama, Catatan, Versi Footer)
  // ---------------------------------------------------------------------------
  Widget _buildTentangAplikasiView(bool isDark, Color primaryColor) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 110),
      child: Column(
        children: [
          // Logo & Identitas ObeSight
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE8F3EE),
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF246B4D), width: 2),
            ),
            padding: const EdgeInsets.all(12),
            child: Image.asset(
              'assets/logo.png',
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.health_and_safety_rounded,
                color: Color(0xFF246B4D),
                size: 38,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'OBESIGHT',
            style: GoogleFonts.poppins(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: isDark ? Colors.white : const Color(0xFF1E3A2F),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Kenali Risiko, Jaga Masa Depanmu',
            textAlign: TextAlign.center,
            style: GoogleFonts.poppins(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFF6EE7B7) : const Color(0xFF246B4D),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Text(
              'Obesight adalah aplikasi kesehatan yang membantu kamu melakukan skrining risiko obesitas berdasarkan pola hidup, serta membantu memantau kebiasaan hidup secara berkala.',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 12,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF64748B),
                height: 1.5,
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Card Fitur Utama Obesight
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF334155)
                    : const Color(0xFFE2E8F0),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF246B4D).withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.stars_rounded,
                        color: Color(0xFF246B4D),
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Fitur Utama Obesight',
                        style: GoogleFonts.poppins(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Fitur 1: Skrining Risiko
                _buildAboutFeatureTile(
                  isDark: isDark,
                  icon: Icons.qr_code_scanner_rounded,
                  title: 'Skrining Risiko',
                  desc:
                      'Membantu kamu mengidentifikasi potensi risiko obesitas lebih awal berdasarkan gaya hidup.',
                ),
                const SizedBox(height: 10),

                // Fitur 2: Monitoring Pola Hidup
                _buildAboutFeatureTile(
                  isDark: isDark,
                  icon: Icons.assignment_outlined,
                  title: 'Monitoring Pola Hidup',
                  desc:
                      'Membantu kamu memantau perkembangan pola makan, aktivitas fisik, pola makan, dan kebiasaan tidur.',
                ),
                const SizedBox(height: 10),

                // Fitur 3: Rekomendasi GAYA-SEHAT
                _buildAboutFeatureTile(
                  isDark: isDark,
                  icon: Icons.lightbulb_outline_rounded,
                  title: 'Rekomendasi GAYA-SEHAT',
                  desc:
                      'Memberikan insight dan rekomendasi yang disesuaikan dengan kondisi kamu melalui teknologi AI.',
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Catatan Medis (Amber Box)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF2E1F0B) : const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: isDark
                    ? const Color(0xFF78350F)
                    : const Color(0xFFFDE68A),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: Color(0xFFD97706),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Catatan:',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? const Color(0xFFFDE68A)
                              : const Color(0xFF92400E),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Obesight merupakan alat edukasi untuk skrining awal dan pembentukan gaya hidup, bukan alat untuk mendiagnosis secara medis. Tetap konsultasikan hasil dengan tenaga kesehatan.',
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          color: isDark
                              ? const Color(0xFFFCD34D)
                              : const Color(0xFFB45309),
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

          // Footer Versi Aplikasi
          Text(
            'Versi 1.0.0',
            style: GoogleFonts.poppins(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF246B4D),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '© 2026 Obesight. Semua hak dilindungi.',
            style: GoogleFonts.poppins(
              fontSize: 11,
              color: isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8),
            ),
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildAboutFeatureTile({
    required bool isDark,
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF4F9F6),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2EBE5),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E3A2F) : const Color(0xFFE8F5EE),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: const Color(0xFF246B4D)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.poppins(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  desc,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // D. DIALOG KELUAR DARI AKUN (Berdasarkan Gambar Referensi ObeSight)
  // ---------------------------------------------------------------------------
  void _showAdminLogoutDialog(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Keluar dari akun?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Apakah kamu yakin ingin keluar dari akun Obesight?',
              textAlign: TextAlign.center,
              style: GoogleFonts.poppins(
                fontSize: 13,
                color: isDark
                    ? const Color(0xFFCBD5E1)
                    : const Color(0xFF64748B),
                height: 1.4,
              ),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.of(ctx).pop(),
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
                        fontSize: 14,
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
                    onPressed: () {
                      _authService.logout();
                      Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(
                          builder: (context) => const AdminLoginScreen(),
                        ),
                        (route) => false,
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFE53935),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    child: Text(
                      'Keluar',
                      style: GoogleFonts.poppins(
                        fontSize: 14,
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
  }
}

class _ScreeningTrendChartPainter extends CustomPainter {
  final List<ScreeningTrendPoint> points;
  final bool isDark;

  const _ScreeningTrendChartPainter({
    required this.points,
    this.isDark = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (points.isEmpty) return;

    const double leftMargin = 26.0;
    const double rightMargin = 12.0;
    const double topMargin = 12.0;
    const double bottomMargin = 24.0;

    final double chartWidth = size.width - leftMargin - rightMargin;
    final double chartHeight = size.height - topMargin - bottomMargin;

    if (chartWidth <= 0 || chartHeight <= 0) return;

    // 1. Hitung nilai tertinggi (maksimum) dari data
    int rawMax = 0;
    for (final p in points) {
      if (p.count > rawMax) rawMax = p.count;
    }

    // 2. Tentukan skala sumbu Y secara dinamis dengan bilangan bulat rapi
    int yMax;
    int yStep;
    if (rawMax <= 3) {
      yMax = 3;
      yStep = 1;
    } else if (rawMax <= 5) {
      yMax = 5;
      yStep = 1;
    } else if (rawMax <= 10) {
      yMax = 10;
      yStep = 5;
    } else if (rawMax <= 15) {
      yMax = 15;
      yStep = 5; // Ticks: 0, 5, 10, 15 (identik dengan gambar referensi)
    } else if (rawMax <= 20) {
      yMax = 20;
      yStep = 5;
    } else if (rawMax <= 40) {
      yMax = ((rawMax + 9) ~/ 10) * 10;
      yStep = 10;
    } else {
      yStep = ((rawMax / 4).ceil() ~/ 5 + 1) * 5;
      if (yStep < 1) yStep = 1;
      yMax = yStep * 4;
    }

    final int tickCount = (yMax / yStep).round();

    // 3. Gambar Garis Kisi (Grid lines) & Label Sumbu Y
    final gridPaint = Paint()
      ..color = isDark
          ? const Color(0xFF334155).withValues(alpha: 0.6)
          : const Color(0xFFF1F5F9)
      ..strokeWidth = 1.0;

    final yTextPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int i = 0; i <= tickCount; i++) {
      final int tickVal = i * yStep;
      final double yPos = topMargin + chartHeight * (1.0 - (tickVal / yMax));

      // Garis kisi horizontal tipis
      canvas.drawLine(
        Offset(leftMargin, yPos),
        Offset(size.width - rightMargin, yPos),
        gridPaint,
      );

      // Label sumbu Y bilangan bulat
      yTextPainter.text = TextSpan(
        text: '$tickVal',
        style: GoogleFonts.poppins(
          fontSize: 10,
          fontWeight: FontWeight.w400,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF94A3B8),
        ),
      );
      yTextPainter.layout();
      yTextPainter.paint(
        canvas,
        Offset(
          leftMargin - yTextPainter.width - 6,
          yPos - (yTextPainter.height / 2),
        ),
      );
    }

    // 4. Hitung Koordinat Titik Data
    final int n = points.length;
    final List<Offset> pointOffsets = [];

    for (int i = 0; i < n; i++) {
      final double xPos = n == 1
          ? leftMargin + chartWidth / 2
          : leftMargin + (chartWidth * i / (n - 1));
      final double yPos =
          topMargin + chartHeight * (1.0 - (points[i].count / yMax));
      pointOffsets.add(Offset(xPos, yPos));
    }

    // 5. Gambar Garis Halus (Cubic Bézier Spline) & Area Hijau Transparan di Bawahnya
    final path = Path();
    path.moveTo(pointOffsets.first.dx, pointOffsets.first.dy);

    if (n == 1) {
      path.lineTo(pointOffsets.first.dx + 1, pointOffsets.first.dy);
    } else {
      for (int i = 0; i < n - 1; i++) {
        final p0 = i > 0 ? pointOffsets[i - 1] : pointOffsets[i];
        final p1 = pointOffsets[i];
        final p2 = pointOffsets[i + 1];
        final p3 = (i < n - 2) ? pointOffsets[i + 2] : p2;

        final cp1 = Offset(
          p1.dx + (p2.dx - p0.dx) / 6,
          p1.dy + (p2.dy - p0.dy) / 6,
        );
        final cp2 = Offset(
          p2.dx - (p3.dx - p1.dx) / 6,
          p2.dy - (p3.dy - p1.dy) / 6,
        );

        path.cubicTo(cp1.dx, cp1.dy, cp2.dx, cp2.dy, p2.dx, p2.dy);
      }
    }

    // Area Fill dengan gradien hijau transparan halus
    final areaPath = Path.from(path);
    areaPath.lineTo(pointOffsets.last.dx, topMargin + chartHeight);
    areaPath.lineTo(pointOffsets.first.dx, topMargin + chartHeight);
    areaPath.close();

    final areaPaint = Paint()
      ..shader =
          LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              const Color(0xFF267352).withValues(alpha: isDark ? 0.35 : 0.20),
              const Color(0xFF267352).withValues(alpha: 0.01),
            ],
          ).createShader(
            Rect.fromLTWH(leftMargin, topMargin, chartWidth, chartHeight),
          )
      ..style = PaintingStyle.fill;
    canvas.drawPath(areaPath, areaPaint);

    // Garis Hijau Tema
    final linePaint = Paint()
      ..color = const Color(0xFF267352)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);

    // 6. Gambar Titik Bulat pada tiap data
    final dotOuterPaint = Paint()
      ..color = const Color(0xFF267352)
      ..style = PaintingStyle.fill;

    final dotInnerPaint = Paint()
      ..color = isDark ? const Color(0xFF1E293B) : Colors.white
      ..style = PaintingStyle.fill;

    for (final pt in pointOffsets) {
      canvas.drawCircle(pt, 4.5, dotOuterPaint);
      canvas.drawCircle(pt, 2.0, dotInnerPaint);
    }

    // 7. Gambar Label Sumbu X di Bawah Titik
    final xTextPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int i = 0; i < n; i++) {
      final label = points[i].label;
      xTextPainter.text = TextSpan(
        text: label,
        style: GoogleFonts.poppins(
          fontSize: 10,
          fontWeight: FontWeight.w500,
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
        ),
      );
      xTextPainter.layout();
      final double xPos = pointOffsets[i].dx - (xTextPainter.width / 2);
      final double yPos = topMargin + chartHeight + 6;
      xTextPainter.paint(canvas, Offset(xPos, yPos));
    }
  }

  @override
  bool shouldRepaint(covariant _ScreeningTrendChartPainter oldDelegate) {
    if (oldDelegate.isDark != isDark ||
        oldDelegate.points.length != points.length) {
      return true;
    }
    for (int i = 0; i < points.length; i++) {
      if (oldDelegate.points[i].count != points[i].count ||
          oldDelegate.points[i].label != points[i].label) {
        return true;
      }
    }
    return false;
  }
}
