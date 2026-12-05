import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

enum AlertType {
  success,
  error,
  warning,
  info,
}

/// Komponen bersama untuk menampilkan notifikasi/alert tepat di bagian atas layar
/// (top floating banner) dengan latar putih/slate, aksen ikon sesuai tipe,
/// dukungan swipe-up/tap untuk menutup, dan aman di semua halaman.
class AppAlert {
  static OverlayEntry? _activeEntry;

  static void showSuccess(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message: message, type: AlertType.success, duration: duration);
  }

  static void showError(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 4),
  }) {
    show(context, message: message, type: AlertType.error, duration: duration);
  }

  static void showWarning(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message: message, type: AlertType.warning, duration: duration);
  }

  static void showInfo(
    BuildContext context,
    String message, {
    Duration duration = const Duration(seconds: 3),
  }) {
    show(context, message: message, type: AlertType.info, duration: duration);
  }

  static void dismissCurrent() {
    final existing = _activeEntry;
    _activeEntry = null;
    if (existing != null && existing.mounted) {
      existing.remove();
    }
  }

  static void show(
    BuildContext context, {
    required String message,
    AlertType type = AlertType.info,
    Duration duration = const Duration(seconds: 3),
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final topPadding = MediaQuery.of(context).padding.top;

    Color accentColor;
    IconData icon;
    switch (type) {
      case AlertType.success:
        accentColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF2D6A4F);
        icon = Icons.check_circle_rounded;
        break;
      case AlertType.error:
        accentColor = isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626);
        icon = Icons.error_rounded;
        break;
      case AlertType.warning:
        accentColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
        icon = Icons.warning_amber_rounded;
        break;
      case AlertType.info:
        accentColor = isDark ? const Color(0xFF60A5FA) : const Color(0xFF2563EB);
        icon = Icons.info_rounded;
        break;
    }

    final overlay = Overlay.maybeOf(context, rootOverlay: true) ??
        Overlay.maybeOf(context);

    if (overlay == null) {
      // Fallback jika context uji belum memiliki Overlay
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: Colors.transparent,
          elevation: 0,
          duration: duration,
          content: _AlertCard(
            message: message,
            icon: icon,
            accentColor: accentColor,
            isDark: isDark,
          ),
        ),
      );
      return;
    }

    dismissCurrent();

    late OverlayEntry entry;
    entry = OverlayEntry(
      builder: (overlayContext) {
        final safeTop = MediaQuery.of(overlayContext).padding.top;
        final effectiveTop = (safeTop > 0 ? safeTop : topPadding) + 8.0;
        return Positioned(
          top: effectiveTop,
          left: 16,
          right: 16,
          child: Material(
            type: MaterialType.transparency,
            child: _TopAlertBanner(
              message: message,
              icon: icon,
              accentColor: accentColor,
              isDark: isDark,
              duration: duration,
              onDismissed: () {
                if (_activeEntry == entry) {
                  _activeEntry = null;
                }
                if (entry.mounted) {
                  entry.remove();
                }
              },
            ),
          ),
        );
      },
    );

    _activeEntry = entry;
    overlay.insert(entry);
  }
}

class _TopAlertBanner extends StatefulWidget {
  final String message;
  final IconData icon;
  final Color accentColor;
  final bool isDark;
  final Duration duration;
  final VoidCallback onDismissed;

  const _TopAlertBanner({
    required this.message,
    required this.icon,
    required this.accentColor,
    required this.isDark,
    required this.duration,
    required this.onDismissed,
  });

  @override
  State<_TopAlertBanner> createState() => _TopAlertBannerState();
}

class _TopAlertBannerState extends State<_TopAlertBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slideAnimation;
  late final Animation<double> _fadeAnimation;
  Timer? _autoHideTimer;
  bool _isClosing = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, -0.35),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeOut,
    );

    _controller.forward();
    _autoHideTimer = Timer(widget.duration, _close);
  }

  Future<void> _close() async {
    if (_isClosing || !mounted) return;
    _isClosing = true;
    _autoHideTimer?.cancel();
    try {
      await _controller.reverse();
    } catch (_) {}
    if (mounted) {
      widget.onDismissed();
    }
  }

  @override
  void dispose() {
    _autoHideTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SlideTransition(
      position: _slideAnimation,
      child: FadeTransition(
        opacity: _fadeAnimation,
        child: Dismissible(
          key: UniqueKey(),
          direction: DismissDirection.up,
          onDismissed: (_) {
            _autoHideTimer?.cancel();
            if (!_isClosing) {
              _isClosing = true;
              widget.onDismissed();
            }
          },
          child: GestureDetector(
            onTap: _close,
            behavior: HitTestBehavior.opaque,
            child: _AlertCard(
              message: widget.message,
              icon: widget.icon,
              accentColor: widget.accentColor,
              isDark: widget.isDark,
            ),
          ),
        ),
      ),
    );
  }
}

class _AlertCard extends StatelessWidget {
  final String message;
  final IconData icon;
  final Color accentColor;
  final bool isDark;

  const _AlertCard({
    required this.message,
    required this.icon,
    required this.accentColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.12),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, color: accentColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.poppins(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: isDark ? const Color(0xFFF1F5F9) : const Color(0xFF1E293B),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
