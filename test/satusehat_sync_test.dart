import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obesight/models/user_model.dart';
import 'package:obesight/screens/profile/complete_profile_screen.dart';
import 'package:obesight/screens/profile/profile_screen.dart';
import 'package:obesight/services/auth_service.dart';
import 'package:obesight/services/satusehat_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SatuSehatService.instance.testTransportOverride = null;
  });

  tearDown(() {
    SatuSehatService.instance.testTransportOverride = null;
  });

  group('SatuSehatService & UserModel SATUSEHAT Sandbox Integration', () {
    test('Normalisasi tanggal lahir & gender FHIR R4 akurat', () {
      expect(SatuSehatService.normalizeBirthDate('12 Juli 2003'), '2003-07-12');
      expect(SatuSehatService.normalizeBirthDate('15 Agustus 2001'), '2001-08-15');
      expect(SatuSehatService.normalizeBirthDate('1998-04-09'), '1998-04-09');
      expect(SatuSehatService.normalizeBirthDate('05/11/1995'), '1995-11-05');

      expect(SatuSehatService.normalizeFhirGender('Laki-laki'), 'male');
      expect(SatuSehatService.normalizeFhirGender('Perempuan'), 'female');
      expect(SatuSehatService.normalizeFhirGender('female'), 'female');
    });

    test('UserModel menyerialisasi dan membaca satusehatIhsNumber serta statusnya', () {
      final parsed = UserModel.fromMap({
        'uid': 'u_ss_1',
        'name': 'Rina',
        'email': 'rina@mail.com',
        'nik': '3515123456789012',
        'satusehatIhsNumber': 'P10000009999',
        'satusehatStatus': 'created',
        'satusehatMessage': 'Berhasil terdaftar via POST Patient',
      }, 'u_ss_1');

      expect(parsed.hasValidNik, isTrue);
      expect(parsed.hasSatusehatLinked, isTrue);
      expect(parsed.satusehatIhsNumber, 'P10000009999');
      expect(parsed.satusehatStatus, 'created');

      final serialized = parsed.toMap();
      expect(serialized['satusehatIhsNumber'], 'P10000009999');
      expect(serialized['satusehatStatus'], 'created');
    });

    test('syncPatientByNik mengirim payload FHIR ke backend & memetakan respons POST /Patient', () async {
      Map<String, dynamic>? capturedPayload;
      Uri? capturedUri;

      SatuSehatService.instance.testTransportOverride = (uri, payload) async {
        capturedUri = uri;
        capturedPayload = payload;
        return const SatuSehatSyncResult(
          success: true,
          status: 'created',
          action: 'created',
          ihsNumber: 'P9988776655',
          message: 'Pasien didaftarkan ke SATUSEHAT Sandbox',
        );
      };

      final res = await SatuSehatService.instance.syncPatientByNik(
        nik: '3515123456789012',
        name: 'Dewi Lestari',
        gender: 'Perempuan',
        dob: '10 Oktober 2000',
        phone: '081234567890',
        email: 'dewi@mail.com',
      );

      expect(capturedUri?.path, '/api/satusehat/patient');
      expect(capturedPayload?['nik'], '3515123456789012');
      expect(capturedPayload?['gender'], 'female');
      expect(capturedPayload?['birthDate'], '2000-10-10');
      expect(res.success, isTrue);
      expect(res.action, 'created');
      expect(res.ihsNumber, 'P9988776655');
    });

    testWidgets('Alur B: CompleteProfileScreen menyinkronkan NIK via backend dan tampil IHS di ProfileScreen', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      bool backendCalled = false;
      SatuSehatService.instance.testTransportOverride = (uri, payload) async {
        backendCalled = true;
        expect(payload['nik'], '3515123456789012');
        return const SatuSehatSyncResult(
          success: true,
          status: 'created',
          action: 'created',
          ihsNumber: 'P12345678901',
          message: 'Pasien terdaftar di SATUSEHAT Sandbox',
        );
      };

      const user = UserModel(
        id: 'ss_alur_b_01',
        name: 'Dewi Lestari',
        email: 'dewi@mail.com',
        username: 'dewi',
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

      // Isi wilayah wajib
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

      // Isi NIK
      final nikField = find.widgetWithText(TextFormField, 'Contoh: 3515123456789012');
      await tester.ensureVisible(nikField);
      await tester.enterText(nikField, '3515123456789012');
      await tester.pump();

      final saveBtn = find.text('Simpan Perubahan');
      await tester.ensureVisible(saveBtn);
      await tester.tap(saveBtn);
      await tester.pumpAndSettle();

      expect(backendCalled, isTrue);
      final cachedProfile = AuthService().getUserProfile('ss_alur_b_01');
      expect(cachedProfile['nik'], '3515123456789012');
      expect(cachedProfile['satusehatIhsNumber'], 'P12345678901');
      expect(cachedProfile['satusehatStatus'], 'created');

      // Buka ProfileScreen -> IHS Number tampil langsung
      await tester.pumpWidget(
        const MaterialApp(
          key: ValueKey('satusehat_profile_screen_test'),
          home: ProfileScreen(user: user),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('SATUSEHAT'), findsOneWidget);
      expect(find.text('IHS: P12345678901'), findsOneWidget);
    });
  });
}
