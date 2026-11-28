import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import '../../models/user_model.dart';
import '../../services/admin_report_pdf_service.dart';
import '../../services/admin_report_service.dart';
import '../../widgets/app_alert.dart';
import '../../widgets/curved_header_scaffold.dart';
import '../../widgets/date_range_dialog.dart';

/// Layar Cetak Laporan Admin ObeSight (Tahap 1: Konfigurasi & Pratinjau Ekspor PDF)
class AdminPrintReportScreen extends StatefulWidget {
  final UserModel adminUser;

  const AdminPrintReportScreen({
    super.key,
    required this.adminUser,
  });

  @override
  State<AdminPrintReportScreen> createState() => _AdminPrintReportScreenState();
}

class _AdminPrintReportScreenState extends State<AdminPrintReportScreen> {
  ReportConfig _config = const ReportConfig();
  bool _isPrinting = false;

  // Pengaturan wilayah berdiri sendiri untuk Eksternal & Internal (Bagian A.7)
  bool _eksternalIncludeProvinsi = true;
  bool _eksternalIncludeKota = true;
  bool _eksternalIncludeKecamatan = false;
  String? _eksternalFilterProvinsi;
  String? _eksternalFilterKota;
  String? _eksternalFilterKecamatan;

  bool _internalIncludeProvinsi = true;
  bool _internalIncludeKota = true;
  bool _internalIncludeKecamatan = false;
  String? _internalFilterProvinsi;
  String? _internalFilterKota;
  String? _internalFilterKecamatan;

  bool get _currentIncludeProvinsi => _config.type == ReportType.eksternal
      ? _eksternalIncludeProvinsi
      : _internalIncludeProvinsi;
  bool get _currentIncludeKota => _config.type == ReportType.eksternal
      ? _eksternalIncludeKota
      : _internalIncludeKota;
  bool get _currentIncludeKecamatan => _config.type == ReportType.eksternal
      ? _eksternalIncludeKecamatan
      : _internalIncludeKecamatan;

  String? get _currentFilterProvinsi => _config.type == ReportType.eksternal
      ? _eksternalFilterProvinsi
      : _internalFilterProvinsi;
  String? get _currentFilterKota => _config.type == ReportType.eksternal
      ? _eksternalFilterKota
      : _internalFilterKota;
  String? get _currentFilterKecamatan => _config.type == ReportType.eksternal
      ? _eksternalFilterKecamatan
      : _internalFilterKecamatan;

  Future<void> _onPeriodSelected(ReportPeriod period) async {
    if (period == ReportPeriod.custom) {
      final now = DateTime.now();
      DateTime startInitial =
          _config.customStartDate ?? now.subtract(const Duration(days: 30));
      DateTime endInitial = _config.customEndDate ?? now;
      if (startInitial.isAfter(endInitial)) startInitial = endInitial;

      final picked = await showDateRangeDialog(
        context: context,
        initialRange: DateTimeRange(start: startInitial, end: endInitial),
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
        setState(() {
          _config = _config.copyWith(
            period: ReportPeriod.custom,
            customStartDate: () => start,
            customEndDate: () => end,
          );
        });
      }
      return;
    }

    if (_config.period == period) return;
    setState(() {
      _config = _config.copyWith(period: period);
    });
  }

  void _onTypeSelected(ReportType type) {
    if (_config.type == type) return;
    setState(() {
      final p = type == ReportType.eksternal ? _eksternalIncludeProvinsi : _internalIncludeProvinsi;
      final c = type == ReportType.eksternal ? _eksternalIncludeKota : _internalIncludeKota;
      final k = type == ReportType.eksternal ? _eksternalIncludeKecamatan : _internalIncludeKecamatan;
      final fp = type == ReportType.eksternal ? _eksternalFilterProvinsi : _internalFilterProvinsi;
      final fc = type == ReportType.eksternal ? _eksternalFilterKota : _internalFilterKota;
      final fk = type == ReportType.eksternal ? _eksternalFilterKecamatan : _internalFilterKecamatan;

      _config = _config.copyWith(
        type: type,
        includeProvinsi: p,
        includeKota: c,
        includeKecamatan: k,
        filterProvinsi: () => fp,
        filterKota: () => fc,
        filterKecamatan: () => fk,
      );
    });
  }

  void _onSectionToggled(ReportSection section, bool isChecked) {
    final updated = Set<ReportSection>.from(_config.selectedSections);
    if (isChecked) {
      updated.add(section);
    } else {
      updated.remove(section);
    }
    setState(() {
      _config = _config.copyWith(selectedSections: updated);
    });
  }

  void _onEksternalSectionToggled(ReportEksternalSection section, bool isChecked) {
    final updated = Set<ReportEksternalSection>.from(_config.selectedEksternalSections);
    if (isChecked) {
      updated.add(section);
    } else {
      updated.remove(section);
    }
    setState(() {
      _config = _config.copyWith(selectedEksternalSections: updated);
    });
  }

  void _onRegionLevelToggled(ReportRegionUnit unit, bool isChecked) {
    final int checkedCount = (_currentIncludeProvinsi ? 1 : 0) +
        (_currentIncludeKota ? 1 : 0) +
        (_currentIncludeKecamatan ? 1 : 0);
    if (!isChecked && checkedCount <= 1) {
      // Minimal 1 tingkat wilayah harus dicentang. Checkbox terakhir tidak bisa di-uncheck.
      return;
    }

    setState(() {
      if (_config.type == ReportType.eksternal) {
        if (unit == ReportRegionUnit.provinsi) _eksternalIncludeProvinsi = isChecked;
        if (unit == ReportRegionUnit.kota) _eksternalIncludeKota = isChecked;
        if (unit == ReportRegionUnit.kecamatan) _eksternalIncludeKecamatan = isChecked;
      } else {
        if (unit == ReportRegionUnit.provinsi) _internalIncludeProvinsi = isChecked;
        if (unit == ReportRegionUnit.kota) _internalIncludeKota = isChecked;
        if (unit == ReportRegionUnit.kecamatan) _internalIncludeKecamatan = isChecked;
      }

      _config = _config.copyWith(
        includeProvinsi: _currentIncludeProvinsi,
        includeKota: _currentIncludeKota,
        includeKecamatan: _currentIncludeKecamatan,
        filterProvinsi: () => _currentFilterProvinsi,
        filterKota: () => _currentFilterKota,
        filterKecamatan: () => _currentFilterKecamatan,
      );
    });
  }

  void _onFilterProvinsiChanged(String? val) {
    final clean = (val == null || val.toLowerCase().contains('semua')) ? null : val;
    setState(() {
      if (_config.type == ReportType.eksternal) {
        _eksternalFilterProvinsi = clean;
        _eksternalFilterKota = null;
        _eksternalFilterKecamatan = null;
      } else {
        _internalFilterProvinsi = clean;
        _internalFilterKota = null;
        _internalFilterKecamatan = null;
      }
      _config = _config.copyWith(
        filterProvinsi: () => clean,
        filterKota: () => null,
        filterKecamatan: () => null,
      );
    });
  }

  void _onFilterKotaChanged(String? val) {
    final clean = (val == null || val.toLowerCase().contains('semua')) ? null : val;
    setState(() {
      if (_config.type == ReportType.eksternal) {
        _eksternalFilterKota = clean;
        _eksternalFilterKecamatan = null;
      } else {
        _internalFilterKota = clean;
        _internalFilterKecamatan = null;
      }
      _config = _config.copyWith(
        filterKota: () => clean,
        filterKecamatan: () => null,
      );
    });
  }

  void _onFilterKecamatanChanged(String? val) {
    final clean = (val == null || val.toLowerCase().contains('semua')) ? null : val;
    setState(() {
      if (_config.type == ReportType.eksternal) {
        _eksternalFilterKecamatan = clean;
      } else {
        _internalFilterKecamatan = clean;
      }
      _config = _config.copyWith(
        filterKecamatan: () => clean,
      );
    });
  }

  Future<void> _handleDownloadOrPrint() async {
    if (_config.type == ReportType.eksternal && _config.selectedEksternalSections.isEmpty) {
      AppAlert.showError(
        context,
        'Pilih minimal satu bagian laporan untuk mencetak Laporan Eksternal.',
      );
      return;
    }
    if (_config.type == ReportType.internal && _config.selectedSections.isEmpty) {
      AppAlert.showError(
        context,
        'Pilih minimal satu bagian laporan untuk mencetak Laporan Internal.',
      );
      return;
    }

    setState(() => _isPrinting = true);
    try {
      final reportData = await AdminReportService.instance.fetchPrintReportData(_config);
      final pdfBytes = await AdminReportPdfService.generateReportPdf(
        reportData,
        _config,
        adminName: widget.adminUser.name,
      );

      final dateStr = DateTime.now().toIso8601String().split('T').first;
      final fileName = _config.type == ReportType.eksternal
          ? 'Laporan_Eksternal_ObeSight_$dateStr.pdf'
          : 'Laporan_Internal_ObeSight_$dateStr.pdf';

      await Printing.layoutPdf(
        name: fileName,
        onLayout: (format) async => pdfBytes,
      );
    } catch (e) {
      if (mounted) {
        AppAlert.showError(context, 'Gagal mencetak dokumen laporan: $e');
      }
    } finally {
      if (mounted) {
        setState(() => _isPrinting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final periodDates = AdminReportService.resolveReportPeriodDates(
      _config.period,
      null,
      _config.customStartDate,
      _config.customEndDate,
    );
    final periodRangeStr = AdminReportService.formatReportPeriodRange(
      periodDates.start,
      periodDates.end,
    );

    final isInternal = _config.type == ReportType.internal;
    final isPrintDisabled = isInternal
        ? _config.selectedSections.isEmpty
        : _config.selectedEksternalSections.isEmpty;

    return CurvedHeaderScaffold(
      title: 'Cetak Laporan',
      centerTitle: true,
      onBack: () => Navigator.of(context).pop(),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
        physics: const BouncingScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. KARTU HIJAU MUDA: Ringkasan data & aktivitas
            _buildHeaderSummaryCard(isDark),
            const SizedBox(height: 20),

            // 2. BARIS: Periode Laporan (Dropdown + Teks Rentang Nyata)
            _buildPeriodRow(isDark, periodRangeStr),
            const SizedBox(height: 24),

            // 4. BAGIAN: Pilih Jenis Laporan (2 Kartu Radio)
            Text(
              'Pilih Jenis Laporan',
              style: GoogleFonts.poppins(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F1E36),
              ),
            ),
            const SizedBox(height: 12),
            _buildReportTypeCard(
              isDark: isDark,
              type: ReportType.eksternal,
              title: 'Laporan Eksternal',
              shortTitle: 'Cetak Laporan Ringkas',
              description:
                  'Ringkas untuk pihak luar: distribusi IMT, rekapitulasi skrining, tingkat risiko, dan perbedaan jenis kelamin.',
              icon: Icons.bolt_rounded,
            ),
            const SizedBox(height: 12),
            _buildReportTypeCard(
              isDark: isDark,
              type: ReportType.internal,
              title: 'Laporan Internal',
              shortTitle: 'Cetak Laporan Lengkap',
              description:
                  'Lengkap untuk pengelola: 15 bagian mulai dari pengguna, IMT, skrining, aktivitas, makanan, tidur, hingga analisis.',
              icon: Icons.description_rounded,
            ),
            const SizedBox(height: 24),

            // 5. BAGIAN: Pilih Bagian Laporan (opsional)
            Text(
              'Pilih Bagian Laporan (opsional)',
              style: GoogleFonts.poppins(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : const Color(0xFF0F1E36),
              ),
            ),
            const SizedBox(height: 12),
            _buildSectionsCheckboxesGrid(isDark),
            const SizedBox(height: 32),

            // 6. TOMBOL BESAR: Unduh / Cetak Laporan PDF
            _buildPrintButton(isDark, isPrintDisabled),
          ],
        ),
      ),
    );
  }

  Widget _buildHeaderSummaryCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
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
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFF267352),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.description_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Laporan ObeSight',
                  style: GoogleFonts.poppins(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F1E36),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Ringkasan data dan aktivitas pengguna',
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPeriodRow(bool isDark, String periodRangeStr) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 2),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5EE),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(
            Icons.calendar_today_rounded,
            color: Color(0xFF267352),
            size: 18,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Periode Laporan',
                style: GoogleFonts.poppins(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 4),
              PopupMenuButton<ReportPeriod>(
                tooltip: 'Pilih periode laporan',
                initialValue: _config.period,
                offset: const Offset(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(
                    color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                  ),
                ),
                onSelected: _onPeriodSelected,
                itemBuilder: (ctx) => [
                  _buildPeriodMenuItem(ReportPeriod.satuBulan, 'Satu bulan (30 hari)', isDark),
                  _buildPeriodMenuItem(ReportPeriod.triwulan, 'Triwulan (90 hari)', isDark),
                  _buildPeriodMenuItem(ReportPeriod.custom, 'Custom', isDark),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _config.period.label,
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : const Color(0xFF0F1E36),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(
                        Icons.keyboard_arrow_down_rounded,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                periodRangeStr,
                style: GoogleFonts.poppins(
                  fontSize: 11,
                  fontWeight: FontWeight.w400,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  PopupMenuItem<ReportPeriod> _buildPeriodMenuItem(
    ReportPeriod period,
    String label,
    bool isDark,
  ) {
    final isSelected = _config.period == period;
    return PopupMenuItem<ReportPeriod>(
      value: period,
      child: Row(
        children: [
          Icon(
            isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
            size: 16,
            color: const Color(0xFF267352),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isDark ? Colors.white : const Color(0xFF0F1E36),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportTypeCard({
    required bool isDark,
    required ReportType type,
    required String title,
    required String shortTitle,
    required String description,
    required IconData icon,
  }) {
    final isSelected = _config.type == type;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _onTypeSelected(type),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isSelected
                ? (isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5EE))
                : (isDark ? const Color(0xFF1E293B) : Colors.white),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF267352)
                  : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              width: isSelected ? 1.6 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isSelected
                      ? const Color(0xFF267352).withValues(alpha: 0.15)
                      : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  color: isSelected
                      ? const Color(0xFF267352)
                      : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            title,
                            style: GoogleFonts.poppins(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0F1E36),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: isSelected
                                ? const Color(0xFF267352).withValues(alpha: 0.15)
                                : (isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9)),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            type == ReportType.eksternal ? 'Ringkas' : 'Lengkap',
                            style: GoogleFonts.poppins(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isSelected
                                  ? const Color(0xFF267352)
                                  : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      description,
                      style: GoogleFonts.poppins(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w400,
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        height: 1.35,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                isSelected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                color: isSelected ? const Color(0xFF267352) : const Color(0xFF94A3B8),
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionsCheckboxesGrid(bool isDark) {
    if (_config.type == ReportType.eksternal) {
      const col1 = [
        ReportEksternalSection.rekapitulasiSkrining,
        ReportEksternalSection.distribusiImt,
      ];
      const col2 = [
        ReportEksternalSection.distribusiTingkatRisiko,
        ReportEksternalSection.distribusiJenisKelamin,
      ];
      const col3 = [
        ReportEksternalSection.distribusiUsia,
        ReportEksternalSection.distribusiDaerah,
      ];

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildEksternalCheckboxColumn(col1, isDark)),
          const SizedBox(width: 8),
          Expanded(child: _buildEksternalCheckboxColumn(col2, isDark)),
          const SizedBox(width: 8),
          Expanded(child: _buildEksternalCheckboxColumn(col3, isDark)),
        ],
      );
    } else {
      const col1 = [
        ReportSection.dataPengguna,
        ReportSection.dataImt,
        ReportSection.hasilSkrining,
      ];
      const col2 = [
        ReportSection.aktivitasFisik,
        ReportSection.makananMinuman,
        ReportSection.polaTidur,
      ];
      const col3 = [
        ReportSection.trenAktivitas,
        ReportSection.analisisKesimpulan,
        ReportSection.distribusiDaerah,
      ];

      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: _buildCheckboxColumn(col1, isDark)),
          const SizedBox(width: 8),
          Expanded(child: _buildCheckboxColumn(col2, isDark)),
          const SizedBox(width: 8),
          Expanded(child: _buildCheckboxColumn(col3, isDark)),
        ],
      );
    }
  }

  Widget _buildEksternalCheckboxColumn(List<ReportEksternalSection> sections, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final sec in sections) ...[
          _buildEksternalCheckboxItem(sec, isDark),
          if (sec == ReportEksternalSection.distribusiDaerah)
            _buildRegionSubGroup(isDark),
        ],
      ],
    );
  }

  Widget _buildEksternalCheckboxItem(ReportEksternalSection sec, bool isDark) {
    final isChecked = _config.selectedEksternalSections.contains(sec);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => _onEksternalSectionToggled(sec, !isChecked),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: isChecked ? const Color(0xFF267352) : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: isChecked
                        ? const Color(0xFF267352)
                        : (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
                    width: 1.5,
                  ),
                ),
                child: isChecked
                    ? const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sec.label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: isChecked ? FontWeight.w600 : FontWeight.w400,
                    color: isDark ? Colors.white : const Color(0xFF0F1E36),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCheckboxColumn(List<ReportSection> sections, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final sec in sections) ...[
          _buildCheckboxItem(sec, isDark),
          if (sec == ReportSection.distribusiDaerah)
            _buildRegionSubGroup(isDark),
        ],
      ],
    );
  }

  Widget _buildCheckboxItem(ReportSection sec, bool isDark) {
    final isChecked = _config.selectedSections.contains(sec);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => _onSectionToggled(sec, !isChecked),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: isChecked ? const Color(0xFF267352) : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: isChecked
                        ? const Color(0xFF267352)
                        : (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
                    width: 1.5,
                  ),
                ),
                child: isChecked
                    ? const Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  sec.label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: isChecked ? FontWeight.w600 : FontWeight.w400,
                    color: isDark ? Colors.white : const Color(0xFF0F1E36),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Sub-grup bersarang di bawah Distribusi Daerah (Bagian A)
  Widget _buildRegionSubGroup(bool isDark) {
    final isDaerahChecked = _config.type == ReportType.eksternal
        ? _config.selectedEksternalSections.contains(ReportEksternalSection.distribusiDaerah)
        : _config.selectedSections.contains(ReportSection.distribusiDaerah);

    final regionOptions = AdminReportService.instance.getAvailableRegionOptions(
      period: _config.period,
      customStartDate: _config.customStartDate,
      customEndDate: _config.customEndDate,
      selectedProvince: _currentFilterProvinsi,
      selectedCity: _currentFilterKota,
    );

    final provOptions = ['Semua Provinsi', ...regionOptions.provinces];
    final cityOptions = ['Semua Kota', ...regionOptions.cities];
    final distOptions = ['Semua Kecamatan', ...regionOptions.districts];

    final provValue = (_currentFilterProvinsi != null && provOptions.contains(_currentFilterProvinsi))
        ? _currentFilterProvinsi!
        : 'Semua Provinsi';
    final cityValue = (_currentFilterKota != null && cityOptions.contains(_currentFilterKota))
        ? _currentFilterKota!
        : 'Semua Kota';
    final distValue = (_currentFilterKecamatan != null && distOptions.contains(_currentFilterKecamatan))
        ? _currentFilterKecamatan!
        : 'Semua Kecamatan';

    return Opacity(
      opacity: isDaerahChecked ? 1.0 : 0.45,
      child: IgnorePointer(
        ignoring: !isDaerahChecked,
        child: Container(
          margin: const EdgeInsets.only(top: 4),
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5EE),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isDark ? const Color(0xFF1B4D36) : const Color(0xFFCCE8D9),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Provinsi
              _buildSubLevelCheckbox(
                unit: ReportRegionUnit.provinsi,
                label: 'Provinsi',
                isChecked: _currentIncludeProvinsi,
                isDark: isDark,
              ),
              const SizedBox(height: 3),
              Text(
                'Filter Provinsi',
                style: GoogleFonts.poppins(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w400,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 3),
              Opacity(
                opacity: _currentIncludeProvinsi ? 1.0 : 0.45,
                child: _buildCompactDropdown(
                  isDark: isDark,
                  isEnabled: isDaerahChecked && _currentIncludeProvinsi,
                  value: provValue,
                  items: provOptions,
                  onChanged: _onFilterProvinsiChanged,
                ),
              ),
              const SizedBox(height: 8),

              // 2. Kota
              _buildSubLevelCheckbox(
                unit: ReportRegionUnit.kota,
                label: 'Kota',
                isChecked: _currentIncludeKota,
                isDark: isDark,
              ),
              const SizedBox(height: 3),
              Text(
                'Filter Kota',
                style: GoogleFonts.poppins(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w400,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 3),
              Opacity(
                opacity: _currentIncludeKota ? 1.0 : 0.45,
                child: _buildCompactDropdown(
                  isDark: isDark,
                  isEnabled: isDaerahChecked && _currentIncludeKota,
                  value: cityValue,
                  items: cityOptions,
                  onChanged: _onFilterKotaChanged,
                ),
              ),
              const SizedBox(height: 8),

              // 3. Kecamatan
              _buildSubLevelCheckbox(
                unit: ReportRegionUnit.kecamatan,
                label: 'Kecamatan',
                isChecked: _currentIncludeKecamatan,
                isDark: isDark,
              ),
              const SizedBox(height: 3),
              Text(
                'Filter Kecamatan',
                style: GoogleFonts.poppins(
                  fontSize: 9.5,
                  fontWeight: FontWeight.w400,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 3),
              Opacity(
                opacity: _currentIncludeKecamatan ? 1.0 : 0.45,
                child: _buildCompactDropdown(
                  isDark: isDark,
                  isEnabled: isDaerahChecked && _currentIncludeKecamatan,
                  value: distValue,
                  items: distOptions,
                  onChanged: _onFilterKecamatanChanged,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSubLevelCheckbox({
    required ReportRegionUnit unit,
    required String label,
    required bool isChecked,
    required bool isDark,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: () => _onRegionLevelToggled(unit, !isChecked),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: isChecked ? const Color(0xFF267352) : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: isChecked
                        ? const Color(0xFF267352)
                        : (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1)),
                    width: 1.5,
                  ),
                ),
                child: isChecked
                    ? const Icon(
                        Icons.check_rounded,
                        size: 11,
                        color: Colors.white,
                      )
                    : null,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    fontWeight: isChecked ? FontWeight.w600 : FontWeight.w400,
                    color: isDark ? Colors.white : const Color(0xFF0F1E36),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactDropdown({
    required bool isDark,
    required bool isEnabled,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(8),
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
            size: 16,
            color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          ),
          style: GoogleFonts.poppins(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: isDark ? Colors.white : const Color(0xFF0F1E36),
          ),
          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(8),
          onChanged: isEnabled ? onChanged : null,
          items: items.map((opt) {
            return DropdownMenuItem<String>(
              value: opt,
              child: Text(
                opt,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.poppins(
                  fontSize: 10.5,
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

  Widget _buildPrintButton(bool isDark, bool isDisabled) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: isDisabled
            ? (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0))
            : const Color(0xFF267352),
        borderRadius: BorderRadius.circular(16),
        boxShadow: isDisabled
            ? []
            : [
                BoxShadow(
                  color: const Color(0xFF267352).withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: (isDisabled || _isPrinting) ? null : _handleDownloadOrPrint,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (_isPrinting)
                  const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                else
                  Icon(
                    Icons.print_rounded,
                    color: isDisabled
                        ? (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
                        : Colors.white,
                    size: 26,
                  ),
                const SizedBox(width: 12),
                Flexible(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Unduh / Cetak Laporan',
                        style: GoogleFonts.poppins(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: isDisabled
                              ? (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8))
                              : Colors.white,
                        ),
                      ),
                      Text(
                        'Laporan akan diunduh dalam format PDF',
                        style: GoogleFonts.poppins(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w400,
                          color: isDisabled
                              ? (isDark ? const Color(0xFF475569) : const Color(0xFFCBD5E1))
                              : Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
