import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:obesight/models/user_model.dart';
import 'package:obesight/screens/admin/admin_user_screening_detail_screen.dart';
import 'package:obesight/screens/profile/complete_profile_screen.dart';
import 'package:obesight/screens/profile/profile_screen.dart';
import 'package:obesight/services/admin_user_service.dart';
import 'package:obesight/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
  });

  void setPhoneViewport(WidgetTester tester, {double width = 1080, double height = 2400, double dpr = 2.75}) {
    tester.view.physicalSize = Size(width, height);
    tester.view.devicePixelRatio = dpr;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('1. UserModel & Gating Wajib NIK untuk Pengguna Baru & Lama', () {
    test('UserModel fromMap/toMap/copyWith handles nik and requires nik for legacy docs without nik', () {
      final legacyUser = UserModel.fromMap({
        'name': 'Pengguna Lama',
        'email': 'lama@example.com',
        'role': 'user',
        'dob': '10 Mei 2000',
        'gender': 'Laki-laki',
        'phone': '081234567890',
        'isBiodataComplete': true,
      }, 'legacy_01');

      expect(legacyUser.nik, '');
      expect(legacyUser.hasValidNik, isFalse);
      expect(legacyUser.hasCompletedRequiredProfile, isFalse);

      final updated = legacyUser.copyWith(nik: '3515123456789012');
      expect(updated.nik, '3515123456789012');
      expect(updated.hasValidNik, isTrue);
      expect(updated.hasCompletedRequiredProfile, isTrue);
      expect(updated.toMap()['nik'], '3515123456789012');

      final parsedNew = UserModel.fromMap(updated.toMap(), 'legacy_01');
      expect(parsedNew.nik, '3515123456789012');
      expect(parsedNew.hasCompletedRequiredProfile, isTrue);
    });

    test('UserModel.validateNik requires exact 16 digits', () {
      expect(UserModel.validateNik(''), 'NIK harus 16 digit angka');
      expect(UserModel.validateNik('35151234'), 'NIK harus 16 digit angka');
      expect(UserModel.validateNik('351512345678901a'), 'NIK harus 16 digit angka');
      expect(UserModel.validateNik('3515123456789012'), isNull);
    });

    test('AuthService gating requires valid 16-digit NIK even for legacy user', () async {
      final auth = AuthService();
      await auth.updateUserProfile(
        userId: 'legacy_gate_01',
        name: 'User Lama',
        dob: '12 Juli 2003',
        gender: 'Perempuan',
        phone: '081234567890',
        nik: '',
      );

      expect(auth.isProfileComplete('legacy_gate_01'), isFalse);
      expect(await auth.checkProfileGating('legacy_gate_01'), isFalse);

      await auth.updateUserProfile(
        userId: 'legacy_gate_01',
        nik: '3515123456789012',
      );

      expect(auth.isProfileComplete('legacy_gate_01'), isTrue);
      expect(await auth.checkProfileGating('legacy_gate_01'), isTrue);
    });
  });

  group('2. CompleteProfileScreen Field NIK', () {
    testWidgets('Validates 16-digit digits-only NIK, blocks invalid save, and saves valid NIK', (tester) async {
      setPhoneViewport(tester);

      const user = UserModel(
        id: 'nik_comp_01',
        name: 'Pengguna Baru',
        email: 'baru@gmail.com',
        username: 'penggunabaru',
        dob: '12 Juli 2003',
        gender: 'Perempuan',
        phone: '081234567890',
        role: UserRole.user,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: CompleteProfileScreen(
            user: user,
            redirectToHomeAfterSave: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NIK'), findsOneWidget);
      final nikField = find.widgetWithText(TextFormField, 'Contoh: 3515123456789012');
      expect(nikField, findsOneWidget);

      // Pilih wilayah dulu agar hanya NIK yang gagal saat invalid
      await tester.ensureVisible(find.byKey(const ValueKey('dropdown_provinsi')));
      await tester.tap(find.byKey(const ValueKey('dropdown_provinsi')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bali').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('dropdown_kabupaten_kota')));
      await tester.tap(find.byKey(const ValueKey('dropdown_kabupaten_kota')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kabupaten Badung').last);
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.byKey(const ValueKey('dropdown_kecamatan')));
      await tester.tap(find.byKey(const ValueKey('dropdown_kecamatan')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kuta').last);
      await tester.pumpAndSettle();

      // Masukkan karakter non-angka & kurang dari 16 digit (maks 16 digit, hanya angka)
      await tester.ensureVisible(nikField);
      await tester.enterText(nikField, '35ab15-123');
      await tester.pump();

      final nikEditable = tester.widget<EditableText>(
        find.descendant(of: nikField, matching: find.byType(EditableText)),
      );
      expect(nikEditable.controller.text, '3515123');

      final saveBtn = find.text('Simpan Perubahan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(find.text('NIK harus 16 digit angka'), findsOneWidget);

      // Masukkan 18 digit -> terpotong otomatis ke 16 digit angka
      await tester.ensureVisible(nikField);
      await tester.enterText(nikField, '351512345678901299');
      await tester.pump();
      expect(nikEditable.controller.text, '3515123456789012');

      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(AuthService().getUserProfile('nik_comp_01')['nik'], '3515123456789012');
    });
  });

  group('3. ProfileScreen & EditProfileScreen Sinkronisasi NIK', () {
    testWidgets('ProfileScreen displays NIK from AuthService and EditProfileScreen updates it', (tester) async {
      setPhoneViewport(tester);

      const user = UserModel(
        id: 'nik_prof_01',
        name: 'Zahra Fitriana',
        email: 'zahra@gmail.com',
        username: 'zahra',
        role: UserRole.user,
        nik: '3515123456789012',
      );

      await AuthService().updateUserProfile(
        userId: user.id,
        name: user.name,
        email: user.email,
        dob: '12 Juli 2003',
        gender: 'Perempuan',
        phone: '089334212098',
        nik: '3515123456789012',
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: ProfileScreen(user: user),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NIK'), findsOneWidget);
      expect(find.text('3515123456789012'), findsOneWidget);

      // Buka Edit Profil
      await tester.tap(find.text('Edit Profil'));
      await tester.pumpAndSettle();

      final nikEditField = find.widgetWithText(TextFormField, '3515123456789012');
      expect(nikEditField, findsOneWidget);

      // Validasi saat NIK kurang dari 16 digit
      await tester.enterText(nikEditField, '12345');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan Perubahan'));
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();
      expect(find.text('NIK harus 16 digit angka'), findsOneWidget);

      // Ubah ke NIK valid baru & simpan
      final nikInvalidField = find.widgetWithText(TextFormField, '12345');
      await tester.ensureVisible(nikInvalidField);
      await tester.enterText(nikInvalidField, '3509123456780001');
      await tester.pump();
      await tester.ensureVisible(find.text('Simpan Perubahan'));
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();

      // Kembali ke ProfileScreen dan langsung menampilkan NIK baru
      expect(find.text('3509123456780001'), findsOneWidget);
      expect(AuthService().getUserProfile(user.id)['nik'], '3509123456780001');
    });
  });

  group('4. AdminUserScreeningDetailScreen Tampilan NIK', () {
    testWidgets('Displays full 16-digit NIK without truncation or overflow on narrow screen', (tester) async {
      setPhoneViewport(tester, width: 640, height: 1400, dpr: 2.0); // 320dp narrow screen

      const userWithNik = UserModel(
        id: 'admin_nik_01',
        name: 'Aisyah Lailatul',
        email: 'aisyah@gmail.com',
        username: 'aisyah',
        phone: '085254123965',
        nik: '3515123456789012',
        gender: 'Perempuan',
        dob: '12 Juli 1990',
        role: UserRole.user,
      );

      AdminUserService.instance.setMockUsers([userWithNik]);
      AdminUserService.instance.setMockUserScreenings('admin_nik_01', []);

      await tester.pumpWidget(
        const MaterialApp(
          home: AdminUserScreeningDetailScreen(
            userId: 'admin_nik_01',
            initialUser: userWithNik,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NIK: 3515123456789012'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Displays fallback NIK: - for legacy user without NIK', (tester) async {
      setPhoneViewport(tester);

      const legacyUser = UserModel(
        id: 'admin_nik_legacy',
        name: 'Pengguna Lama',
        email: 'lama@gmail.com',
        username: 'lama',
        phone: '081234567890',
        gender: 'Laki-laki',
        dob: '10 Januari 1995',
        role: UserRole.user,
      );

      AdminUserService.instance.setMockUsers([legacyUser]);
      AdminUserService.instance.setMockUserScreenings('admin_nik_legacy', []);

      await tester.pumpWidget(
        const MaterialApp(
          home: AdminUserScreeningDetailScreen(
            userId: 'admin_nik_legacy',
            initialUser: legacyUser,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('NIK: -'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
