import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:obesight/models/user_model.dart';
import 'package:obesight/screens/profile/complete_profile_screen.dart';
import 'package:obesight/services/auth_service.dart';

void main() {
  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  void setPhoneViewport(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('Pilihan Jenis Kelamin pada Lengkapi Profil', () {
    testWidgets('1. Laki-laki dan Perempuan tidak terpilih secara default (null) dan menggunakan ikon kalkulator', (tester) async {
      setPhoneViewport(tester);
      const userWithoutGender = UserModel(
        id: 'user_gender_test_01',
        name: 'User Baru',
        email: 'userbaru@gmail.com',
        username: 'userbaru',
        dob: '01 Januari 2000',
        phone: '081234567890',
        gender: null, // Jenis kelamin kosong dari profil awal
        role: UserRole.user,
        isBiodataComplete: false,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CompleteProfileScreen(
            user: userWithoutGender,
            redirectToHomeAfterSave: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Memastikan ikon yang digunakan sesuai dengan kalkulator IMT: Icons.male_rounded dan Icons.female_rounded
      expect(find.byIcon(Icons.male_rounded), findsOneWidget);
      expect(find.byIcon(Icons.female_rounded), findsOneWidget);

      // Memastikan label Laki-laki dan Perempuan ada di layar
      expect(find.text('Laki-laki'), findsOneWidget);
      expect(find.text('Perempuan'), findsOneWidget);

      // Memastikan keduanya tidak terpilih secara default.
      // Warna background aktif adalah 0xFFEFF8F3 (light) atau 0xFF1E3A2F (dark).
      // Ketika tidak terpilih, keduanya berwarna putih (0xFFFFFFFF) atau 0xFF1E293B (dark).
      final containers = tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer));
      final genderContainers = containers.where((c) {
        final box = c.decoration as BoxDecoration?;
        return box?.borderRadius == BorderRadius.circular(14) && c.constraints?.maxHeight == 48;
      }).toList();

      expect(genderContainers.length, 2);
      for (final container in genderContainers) {
        final box = container.decoration as BoxDecoration;
        // Tidak ada yang memiliki warna active (0xFFEFF8F3)
        expect(box.color, isNot(const Color(0xFFEFF8F3)));
        expect(box.color, Colors.white);
      }
    });

    testWidgets('2. Validasi error jika pengguna belum memilih jenis kelamin saat menyimpan', (tester) async {
      setPhoneViewport(tester);
      const userWithoutGender = UserModel(
        id: 'user_gender_test_02',
        name: 'Budi Tanpa Gender',
        email: 'budi_nogender@gmail.com',
        username: 'budinogender',
        dob: '01 Januari 2000',
        phone: '081234567890',
        nik: '3515123456789012',
        gender: null,
        role: UserRole.user,
        isBiodataComplete: false,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CompleteProfileScreen(
            user: userWithoutGender,
            redirectToHomeAfterSave: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pilih wilayah agar validasi wilayah terpenuhi
      final provFinder = find.byKey(const ValueKey('dropdown_provinsi'));
      await tester.ensureVisible(provFinder);
      await tester.tap(provFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bali').last);
      await tester.pumpAndSettle();

      final regFinder = find.byKey(const ValueKey('dropdown_kabupaten_kota'));
      await tester.ensureVisible(regFinder);
      await tester.tap(regFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kabupaten Badung').last);
      await tester.pumpAndSettle();

      final distFinder = find.byKey(const ValueKey('dropdown_kecamatan'));
      await tester.ensureVisible(distFinder);
      await tester.tap(distFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kuta').last);
      await tester.pumpAndSettle();

      // Langsung klik tombol Simpan tanpa memilih jenis kelamin
      final saveBtn = find.text('Simpan Perubahan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Harus muncul snackbar error validasi jenis kelamin
      expect(find.text('Silakan pilih Jenis Kelamin terlebih dahulu'), findsOneWidget);
    });

    testWidgets('3. Pengguna memilih Laki-laki atau Perempuan dan tersimpan dengan benar', (tester) async {
      setPhoneViewport(tester);
      const userWithoutGender = UserModel(
        id: 'user_gender_test_03',
        name: 'Siti Baru',
        email: 'siti_baru@gmail.com',
        username: 'sitibaru',
        dob: '15 Mei 2002',
        phone: '08987654321',
        nik: '3515123456789012',
        gender: null,
        role: UserRole.user,
        isBiodataComplete: false,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CompleteProfileScreen(
            user: userWithoutGender,
            redirectToHomeAfterSave: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Pilih wilayah
      final provFinder = find.byKey(const ValueKey('dropdown_provinsi'));
      await tester.ensureVisible(provFinder);
      await tester.tap(provFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bali').last);
      await tester.pumpAndSettle();

      final regFinder = find.byKey(const ValueKey('dropdown_kabupaten_kota'));
      await tester.ensureVisible(regFinder);
      await tester.tap(regFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kabupaten Badung').last);
      await tester.pumpAndSettle();

      final distFinder = find.byKey(const ValueKey('dropdown_kecamatan'));
      await tester.ensureVisible(distFinder);
      await tester.tap(distFinder);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kuta').last);
      await tester.pumpAndSettle();

      // Klik opsi Perempuan
      final perempuanOption = find.text('Perempuan');
      await tester.ensureVisible(perempuanOption);
      await tester.tap(perempuanOption);
      await tester.pumpAndSettle();

      // Verifikasi bahwa pilihan sekarang aktif
      final containers = tester.widgetList<AnimatedContainer>(find.byType(AnimatedContainer));
      final genderContainers = containers.where((c) {
        final box = c.decoration as BoxDecoration?;
        return box?.borderRadius == BorderRadius.circular(14) && c.constraints?.maxHeight == 48;
      }).toList();

      final perempuanBox = genderContainers[1].decoration as BoxDecoration;
      expect(perempuanBox.color, const Color(0xFFEFF8F3));

      // Simpan perubahan
      final saveBtn = find.text('Simpan Perubahan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      // Verifikasi nilai tersimpan di AuthService
      final savedProfile = AuthService().getUserProfile('user_gender_test_03');
      expect(savedProfile['gender'], 'Perempuan');
      expect(savedProfile['provinsi'], 'Bali');
      expect(savedProfile['kabupatenKota'], 'Kabupaten Badung');
      expect(savedProfile['kecamatan'], 'Kuta');
    });
  });
}
