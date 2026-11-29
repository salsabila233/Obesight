import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Membuka kotak dialog kalender rentang tanggal melayang di tengah layar (custom widget).
/// Mengembalikan [DateTimeRange] yang dipilih atau `null` jika dibatalkan.
Future<DateTimeRange?> showDateRangeDialog({
  required BuildContext context,
  DateTimeRange? initialRange,
  DateTime? firstDate,
  DateTime? lastDate,
}) {
  final now = DateTime.now();
  final effectiveFirstDate = firstDate ?? DateTime(now.year - 5, 1, 1);
  final effectiveLastDate = lastDate ?? DateTime(now.year, now.month, now.day, 23, 59, 59, 999);

  return showDialog<DateTimeRange>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => _DateRangeDialog(
      initialRange: initialRange,
      firstDate: effectiveFirstDate,
      lastDate: effectiveLastDate,
    ),
  );
}

class _DateRangeDialog extends StatefulWidget {
  final DateTimeRange? initialRange;
  final DateTime firstDate;
  final DateTime lastDate;

  const _DateRangeDialog({
    this.initialRange,
    required this.firstDate,
    required this.lastDate,
  });

  @override
  State<_DateRangeDialog> createState() => _DateRangeDialogState();
}

class _DateRangeDialogState extends State<_DateRangeDialog> {
  DateTime? _startDate;
  DateTime? _endDate;
  late DateTime _currentMonth;

  static const List<String> _weekdays = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];
  static const List<String> _monthNames = [
    'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
    'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
  ];
  static const List<String> _shortMonthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
    'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialRange != null) {
      _startDate = DateTime(
        widget.initialRange!.start.year,
        widget.initialRange!.start.month,
        widget.initialRange!.start.day,
      );
      _endDate = DateTime(
        widget.initialRange!.end.year,
        widget.initialRange!.end.month,
        widget.initialRange!.end.day,
      );
      _currentMonth = DateTime(_startDate!.year, _startDate!.month, 1);
    } else {
      final now = DateTime.now();
      _currentMonth = DateTime(now.year, now.month, 1);
    }
  }

  String _formatDateShort(DateTime? dt) {
    if (dt == null) return 'Pilih tanggal';
    return '${dt.day} ${_shortMonthNames[dt.month - 1]} ${dt.year}';
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  void _onDayTapped(DateTime day) {
    setState(() {
      if (_startDate == null || (_startDate != null && _endDate != null)) {
        _startDate = day;
        _endDate = null;
      } else if (_startDate != null && _endDate == null) {
        if (day.isBefore(_startDate!)) {
          _startDate = day;
        } else {
          _endDate = day;
        }
      }
    });
  }

  Future<void> _pickStartDate() async {
    final now = DateTime.now();
    final initialDate = _startDate ?? now;
    final effectiveInitial = initialDate.isBefore(widget.firstDate)
        ? widget.firstDate
        : (initialDate.isAfter(widget.lastDate) ? widget.lastDate : initialDate);

    final picked = await showDatePicker(
      context: context,
      initialDate: effectiveInitial,
      firstDate: widget.firstDate,
      lastDate: widget.lastDate,
      helpText: 'Pilih Tanggal Mulai',
      cancelText: 'BATAL',
      confirmText: 'PILIH',
    );

    if (picked != null) {
      setState(() {
        _startDate = DateTime(picked.year, picked.month, picked.day);
        if (_endDate != null && _endDate!.isBefore(_startDate!)) {
          _endDate = null;
        }
        _currentMonth = DateTime(picked.year, picked.month, 1);
      });
    }
  }

  Future<void> _pickEndDate() async {
    final now = DateTime.now();
    final effectiveFirst = _startDate ?? widget.firstDate;
    final initialDate = _endDate ?? (_startDate ?? now);
    final effectiveInitial = initialDate.isBefore(effectiveFirst)
        ? effectiveFirst
        : (initialDate.isAfter(widget.lastDate) ? widget.lastDate : initialDate);

    final picked = await showDatePicker(
      context: context,
      initialDate: effectiveInitial,
      firstDate: effectiveFirst,
      lastDate: widget.lastDate,
      helpText: 'Pilih Tanggal Selesai',
      cancelText: 'BATAL',
      confirmText: 'PILIH',
    );

    if (picked != null) {
      setState(() {
        _endDate = DateTime(picked.year, picked.month, picked.day);
        _currentMonth = DateTime(picked.year, picked.month, 1);
      });
    }
  }

  void _prevMonth() {
    final prev = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
    if (!prev.isBefore(DateTime(widget.firstDate.year, widget.firstDate.month, 1))) {
      setState(() {
        _currentMonth = prev;
      });
    }
  }

  void _nextMonth() {
    final next = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    if (!next.isAfter(DateTime(widget.lastDate.year, widget.lastDate.month, 1))) {
      setState(() {
        _currentMonth = next;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = const Color(0xFF267352);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final textDark = isDark ? Colors.white : const Color(0xFF0F1E36);
    final textMuted = isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);

    final canPrev = !_currentMonth.isBefore(DateTime(widget.firstDate.year, widget.firstDate.month + 1, 1));
    final canNext = !_currentMonth.isAfter(DateTime(widget.lastDate.year, widget.lastDate.month - 1, 1));
    final canApply = _startDate != null && _endDate != null;

    return Dialog(
      backgroundColor: cardBg,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 380),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Judul Dialog
              Text(
                'Pilih Rentang Tanggal',
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: textDark,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),

              // 2. Dua Kotak Ringkas: Mulai & Selesai (Bisa diklik untuk memilih tanggal)
              Row(
                children: [
                  Expanded(
                    child: _buildDateSummaryBox(
                      label: 'Mulai',
                      dateText: _formatDateShort(_startDate),
                      isSelected: _startDate != null,
                      isDark: isDark,
                      primaryColor: primaryColor,
                      textMuted: textMuted,
                      textDark: textDark,
                      onTap: _pickStartDate,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(
                      Icons.arrow_forward_rounded,
                      size: 16,
                      color: textMuted,
                    ),
                  ),
                  Expanded(
                    child: _buildDateSummaryBox(
                      label: 'Selesai',
                      dateText: _formatDateShort(_endDate),
                      isSelected: _endDate != null,
                      isDark: isDark,
                      primaryColor: primaryColor,
                      textMuted: textMuted,
                      textDark: textDark,
                      onTap: _pickEndDate,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // 3. Header Navigasi Bulan
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded),
                    color: canPrev ? textDark : textMuted.withValues(alpha: 0.3),
                    onPressed: canPrev ? _prevMonth : null,
                    tooltip: 'Bulan sebelumnya',
                  ),
                  Text(
                    '${_monthNames[_currentMonth.month - 1]} ${_currentMonth.year}',
                    style: GoogleFonts.poppins(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: textDark,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded),
                    color: canNext ? textDark : textMuted.withValues(alpha: 0.3),
                    onPressed: canNext ? _nextMonth : null,
                    tooltip: 'Bulan berikutnya',
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // 4. Header Hari (Senin s.d. Minggu)
              Row(
                children: _weekdays.map((wd) {
                  return Expanded(
                    child: Center(
                      child: Text(
                        wd,
                        style: GoogleFonts.poppins(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: textMuted,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 6),

              // 5. Grid Tanggal Kalender
              _buildDaysGrid(isDark, primaryColor, textDark, textMuted),
              const SizedBox(height: 20),

              // 6. Tombol Aksi: Batal & Terapkan
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(null),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(
                          color: isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1),
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Batal',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: textMuted,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: canApply
                          ? () {
                              final start = DateTime(
                                _startDate!.year,
                                _startDate!.month,
                                _startDate!.day,
                                0, 0, 0,
                              );
                              final end = DateTime(
                                _endDate!.year,
                                _endDate!.month,
                                _endDate!.day,
                                23, 59, 59, 999,
                              );
                              Navigator.of(context).pop(
                                DateTimeRange(start: start, end: end),
                              );
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        disabledBackgroundColor: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(
                        'Terapkan',
                        style: GoogleFonts.poppins(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: canApply ? Colors.white : (isDark ? const Color(0xFF64748B) : const Color(0xFF94A3B8)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDateSummaryBox({
    required String label,
    required String dateText,
    required bool isSelected,
    required bool isDark,
    required Color primaryColor,
    required Color textMuted,
    required Color textDark,
    VoidCallback? onTap,
  }) {
    return Tooltip(
      message: 'Klik untuk memilih tanggal ${label.toLowerCase()}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected
                  ? (isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5EE))
                  : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC)),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isSelected
                    ? primaryColor
                    : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: GoogleFonts.poppins(
                          fontSize: 10,
                          fontWeight: FontWeight.w500,
                          color: textMuted,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        dateText,
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? (isDark ? Colors.white : primaryColor) : textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.edit_calendar_rounded,
                  size: 16,
                  color: isSelected ? primaryColor : textMuted.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDaysGrid(bool isDark, Color primaryColor, Color textDark, Color textMuted) {
    final firstDayOfMonth = _currentMonth;
    // firstDayOfMonth.weekday: 1 (Mon) .. 7 (Sun)
    final leadingEmpty = firstDayOfMonth.weekday - 1;
    final daysInMonth = DateTime(firstDayOfMonth.year, firstDayOfMonth.month + 1, 0).day;

    final totalSlots = leadingEmpty + daysInMonth;
    final rowCount = (totalSlots / 7.0).ceil();

    return Column(
      children: List.generate(rowCount, (rowIndex) {
        return Row(
          children: List.generate(7, (colIndex) {
            final slotIndex = rowIndex * 7 + colIndex;
            final dayNumber = slotIndex - leadingEmpty + 1;

            if (dayNumber < 1 || dayNumber > daysInMonth) {
              return const Expanded(child: SizedBox(height: 36));
            }

            final dayDate = DateTime(firstDayOfMonth.year, firstDayOfMonth.month, dayNumber);
            final isBeforeFirst = dayDate.isBefore(DateTime(widget.firstDate.year, widget.firstDate.month, widget.firstDate.day));
            final isAfterLast = dayDate.isAfter(DateTime(widget.lastDate.year, widget.lastDate.month, widget.lastDate.day));
            final isDisabled = isBeforeFirst || isAfterLast;

            final isStart = _startDate != null && _isSameDay(dayDate, _startDate!);
            final isEnd = _endDate != null && _isSameDay(dayDate, _endDate!);
            final isInRange = _startDate != null &&
                _endDate != null &&
                dayDate.isAfter(_startDate!) &&
                dayDate.isBefore(_endDate!);

            final rangeHighlightBg = isDark ? const Color(0xFF0F2D1F) : const Color(0xFFE8F5EE);

            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: GestureDetector(
                  onTap: isDisabled ? null : () => _onDayTapped(dayDate),
                  child: Container(
                    height: 34,
                    decoration: BoxDecoration(
                      color: (isStart || isEnd)
                          ? primaryColor
                          : (isInRange ? rangeHighlightBg : Colors.transparent),
                      borderRadius: (isStart && _endDate != null)
                          ? const BorderRadius.horizontal(left: Radius.circular(17))
                          : ((isEnd && _startDate != null)
                              ? const BorderRadius.horizontal(right: Radius.circular(17))
                              : BorderRadius.circular(17)),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$dayNumber',
                      style: GoogleFonts.poppins(
                        fontSize: 12,
                        fontWeight: (isStart || isEnd)
                            ? FontWeight.w700
                            : (isInRange ? FontWeight.w600 : FontWeight.w400),
                        color: isDisabled
                            ? textMuted.withValues(alpha: 0.3)
                            : ((isStart || isEnd)
                                ? Colors.white
                                : (isInRange
                                    ? (isDark ? Colors.white : primaryColor)
                                    : textDark)),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),
        );
      }),
    );
  }
}
