import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:obesight/screens/admin/admin_print_report_screen.dart';
import 'package:obesight/screens/home/admin_home_screen.dart';
import 'package:obesight/services/auth_service.dart';
import 'package:obesight/theme/app_theme.dart';
import 'package:obesight/widgets/curved_header_scaffold.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AdminPrintReportScreen - Widget & Interaksi Layar Cetak Laporan', () {
    final adminUser = AuthService.defaultAdminAccount;

    testWidgets('1. Layar Cetak Laporan menampilkan header, kartu ringkasan, periode, tanpa jumlah pengguna dan tanggal cetak', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdminPrintReportScreen(adminUser: adminUser),
        ),
      );
      await tester.pumpAndSettle();

      // Header CurvedHeaderScaffold
      expect(find.byType(CurvedHeaderScaffold), findsOneWidget);
      expect(find.widgetWithText(CurvedHeaderScaffold, 'Cetak Laporan'), findsOneWidget);

      // Kartu hijau muda atas
      expect(find.text('Laporan ObeSight'), findsOneWidget);
      expect(find.text('Ringkasan data dan aktivitas pengguna'), findsOneWidget);

      // Baris Periode Laporan & Dropdown bawaan Satu bulan
      expect(find.text('Periode Laporan'), findsOneWidget);
      expect(find.text('Satu bulan'), findsOneWidget);

      // Baris Jumlah Data Pengguna dan Tanggal Cetak HARUS TIDAK ADA (dihapus sesuai Bagian B.2 & B.3)
      expect(find.text('Jumlah Data Pengguna'), findsNothing);
      expect(find.text('Semua pengguna'), findsNothing);
      expect(find.text('Tanggal Cetak'), findsNothing);
    });

    testWidgets('2. Pemilihan Jenis Laporan dan daftar Checkbox terpisah untuk Eksternal dan Internal (keduanya nonaktif saat awal)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdminPrintReportScreen(adminUser: adminUser),
        ),
      );
      await tester.pumpAndSettle();

      // Verifikasi dua kartu radio jenis laporan sama-sama belum terpilih saat awal
      expect(find.text('Pilih Jenis Laporan'), findsOneWidget);
      expect(find.text('Laporan Eksternal'), findsOneWidget);
      expect(find.text('Laporan Internal'), findsOneWidget);

      // Verifikasi instruksi pilih jenis laporan tampil ketika belum ada yang dipilih
      expect(
        find.text('Silakan pilih jenis laporan terlebih dahulu untuk menentukan bagian yang akan dicetak.'),
        findsOneWidget,
      );

      // Klik Laporan Eksternal
      await tester.tap(find.text('Laporan Eksternal'));
      await tester.pumpAndSettle();

      // Saat Eksternal dipilih: 6 bagian Eksternal tampil
      expect(find.text('Rekapitulasi Skrining'), findsOneWidget);
      expect(find.text('Distribusi IMT'), findsOneWidget);
      expect(find.text('Distribusi Tingkat Risiko'), findsOneWidget);
      expect(find.text('Distribusi Jenis Kelamin'), findsOneWidget);
      expect(find.text('Distribusi Usia'), findsOneWidget);
      expect(find.text('Distribusi Daerah'), findsOneWidget);

      // Klik Laporan Internal
      await tester.tap(find.text('Laporan Internal'));
      await tester.pumpAndSettle();

      // Saat Internal dipilih: 9 bagian Internal tampil
      expect(find.text('Data Pengguna'), findsOneWidget);
      expect(find.text('Data IMT'), findsOneWidget);
      expect(find.text('Hasil Skrining'), findsOneWidget);
      expect(find.text('Aktivitas Fisik'), findsOneWidget);
      expect(find.text('Makanan & Minuman'), findsOneWidget);
      expect(find.text('Pola Tidur'), findsOneWidget);
      expect(find.text('Tren Aktivitas'), findsOneWidget);
      expect(find.text('Analisis & Kesimpulan'), findsOneWidget);
      expect(find.text('Distribusi Daerah'), findsOneWidget);

      // Tombol Cetak tetap ada
      expect(find.text('Unduh / Cetak Laporan'), findsOneWidget);
    });

    testWidgets('3. Opsi Wilayah: Sub-grup bersarang di bawah Distribusi Daerah dengan Provinsi, Kota, Kecamatan', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdminPrintReportScreen(adminUser: adminUser),
        ),
      );
      await tester.pumpAndSettle();

      // Pilih Laporan Eksternal terlebih dahulu
      await tester.tap(find.text('Laporan Eksternal'));
      await tester.pumpAndSettle();

      // Blok Opsi Wilayah lama sudah dihapus
      expect(find.text('Opsi Wilayah'), findsNothing);
      expect(find.text('Tingkat Wilayah'), findsNothing);

      // Saat awal, seluruh checkbox termasuk Distribusi Daerah tidak tercentang, sehingga filter dropdown belum muncul
      expect(find.text('Filter Provinsi'), findsNothing);
      expect(find.text('Filter Kota'), findsNothing);
      expect(find.text('Filter Kecamatan'), findsNothing);

      // Centang Distribusi Daerah
      await tester.tap(find.text('Distribusi Daerah'));
      await tester.pumpAndSettle();

      // Sub-grup di bawah Distribusi Daerah memuat Provinsi, Kota, Kecamatan
      expect(find.text('Provinsi'), findsWidgets);
      expect(find.text('Kota'), findsWidgets);
      expect(find.text('Kecamatan'), findsWidgets);

      // Filter Provinsi, Filter Kota, dan Filter Kecamatan ada di sub-grup ketika Distribusi Daerah dicentang
      expect(find.text('Filter Provinsi'), findsOneWidget);
      expect(find.text('Filter Kota'), findsOneWidget);
      expect(find.text('Filter Kecamatan'), findsOneWidget);

      // Saat Distribusi Daerah di-uncheck (tidak dicentang), dropdown filter wilayah HARUS HILANG
      await tester.tap(find.text('Distribusi Daerah'));
      await tester.pumpAndSettle();

      expect(find.text('Filter Provinsi'), findsNothing);
      expect(find.text('Filter Kota'), findsNothing);
      expect(find.text('Filter Kecamatan'), findsNothing);

      // Saat dicentang kembali, dropdown filter wilayah muncul kembali
      await tester.tap(find.text('Distribusi Daerah'));
      await tester.pumpAndSettle();

      expect(find.text('Filter Provinsi'), findsOneWidget);
      expect(find.text('Filter Kota'), findsOneWidget);
      expect(find.text('Filter Kecamatan'), findsOneWidget);
    });

    testWidgets('4. Dropdown Periode Cetak memuat Satu bulan, Triwulan, Custom (tanpa Setahun)', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdminPrintReportScreen(adminUser: adminUser),
        ),
      );
      await tester.pumpAndSettle();

      // Buka dropdown periode laporan
      await tester.tap(find.text('Satu bulan'));
      await tester.pumpAndSettle();

      // Opsi yang tersedia
      expect(find.text('Satu bulan (30 hari)'), findsOneWidget);
      expect(find.text('Triwulan (90 hari)'), findsOneWidget);
      expect(find.text('Custom'), findsOneWidget);
      expect(find.text('Setahun (365 hari)'), findsNothing);
    });
  });

  group('AdminHomeScreen - Kartu Masuk Cetak Laporan & Integritas Halaman Laporan', () {
    final adminUser = AuthService.defaultAdminAccount;

    testWidgets('1. Tab Laporan menampilkan kartu Cetak Laporan di bagian paling bawah dan dapat diklik', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: AdminHomeScreen(user: adminUser),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Pindah ke tab Laporan via bottom nav
      await tester.tap(find.byIcon(Icons.bar_chart_outlined));
      await tester.pumpAndSettle();

      // Verifikasi elemen-elemen yang sudah ada tetap utuh
      expect(find.text('Total Skrining'), findsOneWidget);
      expect(find.text('Pengguna Baru'), findsOneWidget);
      expect(find.text('Skrining\nRata-rata/Hari'), findsOneWidget);
      expect(find.text('Tren Aktivitas Skrining'), findsOneWidget);

      // Scroll ke bawah untuk melihat kartu masuk Cetak Laporan
      final scrollFinder = find.byType(SingleChildScrollView);
      await tester.drag(scrollFinder.first, const Offset(0, -600));
      await tester.pumpAndSettle();

      // Verifikasi kartu Pengguna per Jenis Kelamin tetap utuh (ada Perempuan dan Laki-laki)
      expect(find.text('Pengguna per Jenis Kelamin'), findsOneWidget);
      expect(find.text('Perempuan'), findsWidgets);
      expect(find.text('Laki-laki'), findsWidgets);

      // Verifikasi kartu Kategori Hasil Skrining Terbaru tetap utuh
      expect(find.text('Kategori Hasil Skrining Terbaru'), findsOneWidget);

      // Verifikasi 2 kartu baru ada di halaman Laporan
      expect(find.text('Distribusi Usia'), findsOneWidget);
      expect(find.text('Distribusi Daerah'), findsOneWidget);

      // Scroll lagi ke paling bawah untuk melihat kartu Cetak Laporan
      await tester.drag(scrollFinder.first, const Offset(0, -1400));
      await tester.pumpAndSettle();

      // Verifikasi kartu Cetak Laporan ada di paling bawah
      final printCardTitle = find.text('Cetak Laporan');
      expect(printCardTitle, findsOneWidget);
      expect(
        find.text('Unduh atau cetak laporan lengkap dalam format PDF.'),
        findsOneWidget,
      );

      // Klik kartu Cetak Laporan
      await tester.tap(printCardTitle);
      await tester.pumpAndSettle();

      // Verifikasi navigasi berhasil ke layar AdminPrintReportScreen
      expect(find.byType(AdminPrintReportScreen), findsOneWidget);
      expect(find.text('Periode Laporan'), findsOneWidget);
      expect(find.text('Jumlah Data Pengguna'), findsNothing);
      expect(find.text('Unduh / Cetak Laporan'), findsOneWidget);
    });
  });
}
