import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:obesight/models/user_model.dart';
import 'package:obesight/screens/admin/admin_user_list_screen.dart';
import 'package:obesight/screens/home/admin_home_screen.dart';
import 'package:obesight/services/admin_user_service.dart';
import 'package:obesight/services/article_service.dart';
import 'package:obesight/services/imt_calculator_service.dart';
import 'package:obesight/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('Admin POV User Management & Deletion Tests', () {
    test('1. AdminUserService.streamUsers includes all regular users and excludes admin accounts', () async {
      final service = AdminUserService.instance;

      final sampleUsers = [
        const UserModel(
          id: 'user_1',
          name: 'Viannafi',
          username: 'viannafi',
          email: 'viannafiis@gmail.com',
          role: UserRole.user,
        ),
        const UserModel(
          id: 'user_2',
          name: 'Ahmad Fauzi',
          username: 'ahmad',
          email: 'ahmad.fauzi@gmail.com',
          role: UserRole.user,
        ),
        const UserModel(
          id: 'admin_1',
          name: 'Admin Obesight',
          username: 'admin',
          email: 'adminobesight@gmail.com',
          role: UserRole.admin,
        ),
        const UserModel(
          id: 'admin_2',
          name: 'Super Admin',
          username: 'superadmin',
          email: 'admin@obesight.com',
          role: UserRole.admin,
        ),
      ];

      service.setMockUsers(sampleUsers);

      final streamList = await service.streamUsers().first;

      // Regular users must be included
      expect(streamList.any((u) => u.id == 'user_1'), isTrue);
      expect(streamList.any((u) => u.id == 'user_2'), isTrue);
      expect(streamList.length, 2);

      // Admin accounts must be excluded
      expect(streamList.any((u) => u.id == 'admin_1'), isFalse);
      expect(streamList.any((u) => u.id == 'admin_2'), isFalse);
      expect(streamList.any((u) => u.isAdmin || u.role == UserRole.admin), isFalse);
      expect(streamList.any((u) => u.email.toLowerCase().contains('adminobesight')), isFalse);
    });

    testWidgets('2. AdminUserListScreen displays all regular users and filters out admin accounts', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = AdminUserService.instance;

      final testUsers = [
        const UserModel(
          id: 'usr_viannafi',
          name: 'Viannafi',
          username: 'viannafi',
          email: 'viannafiis@gmail.com',
          phone: '08987654321',
          role: UserRole.user,
        ),
        const UserModel(
          id: 'usr_budi',
          name: 'Budi Santoso',
          username: 'budisantoso',
          email: 'budi@example.com',
          phone: '08123456789',
          role: UserRole.user,
        ),
        const UserModel(
          id: 'adm_official',
          name: 'Admin Utama Obesight',
          username: 'adminutama',
          email: 'adminobesight@gmail.com',
          role: UserRole.admin,
        ),
      ];

      service.setMockUsers(testUsers);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AdminUserListScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Regular users are shown
      expect(find.text('Viannafi'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsOneWidget);

      // Admin account is filtered out
      expect(find.text('Admin Utama Obesight'), findsNothing);
      expect(find.text('adminobesight@gmail.com'), findsNothing);
    });

    testWidgets('3. Trash icon button has onPressed, shows confirmation dialog, and deletes user in real-time', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final service = AdminUserService.instance;

      final testUsers = [
        const UserModel(
          id: 'usr_delete_target',
          name: 'User To Delete',
          username: 'usertodelete',
          email: 'delete_me@example.com',
          phone: '081122334455',
          role: UserRole.user,
        ),
        const UserModel(
          id: 'usr_keep',
          name: 'User To Keep',
          username: 'usertokeep',
          email: 'keep_me@example.com',
          phone: '089988776655',
          role: UserRole.user,
        ),
      ];

      service.setMockUsers(testUsers);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AdminUserListScreen(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Both users initially exist
      expect(find.text('User To Delete'), findsOneWidget);
      expect(find.text('User To Keep'), findsOneWidget);

      // Verify the trash icon exists and tap it for User To Delete
      final deleteButtons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteButtons, findsAtLeastNWidgets(2));

      await tester.tap(deleteButtons.first);
      await tester.pumpAndSettle();

      // Confirmation dialog must appear
      expect(find.text('Hapus Akun Pengguna?'), findsOneWidget);
      expect(find.textContaining('Apakah kamu yakin ingin menghapus akun "User To Delete"?'), findsOneWidget);
      expect(find.text('Hapus'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);

      // Tap 'Hapus'
      await tester.tap(find.text('Hapus'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Success alert must appear with expected text
      expect(find.text('Akun pengguna berhasil dihapus'), findsOneWidget);

      await tester.pumpAndSettle();

      // Immediately removed from UI without manual reload
      expect(find.text('User To Delete'), findsNothing);
      expect(find.text('User To Keep'), findsOneWidget);
    });

    testWidgets('4. AdminHomeScreen displays consistent patient count (excludes admin) on Total Pengguna card', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const adminUser = UserModel(
        id: 'admin_test',
        name: 'Admin Test',
        username: 'admintest',
        email: 'adminobesight@gmail.com',
        role: UserRole.admin,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: const AdminHomeScreen(user: adminUser),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Total Pengguna'), findsOneWidget);
      expect(find.text('Total Pasien'), findsOneWidget);
      // In mock environment with 4 mock users, patient count is 4
      expect(find.text('4 Pasien'), findsOneWidget);
    });

    testWidgets('5. Deleting article in AdminHomeScreen (Dark Mode) shows "Artikel berhasil dihapus" alert', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final articleService = ArticleService();
      final created = await articleService.createArticle(
        title: 'Artikel Uji Hapus Realtime',
        category: 'Gizi',
        content: 'Konten artikel untuk verifikasi notifikasi hapus.',
        isPublished: true,
      );

      const adminUser = UserModel(
        id: 'admin_test_art',
        name: 'Admin Artikel',
        username: 'adminartikel',
        email: 'adminobesight@gmail.com',
        role: UserRole.admin,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeMode.dark,
          home: const AdminHomeScreen(user: adminUser, initialIndex: 2),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Artikel Uji Hapus Realtime'), findsOneWidget);

      final deleteIcons = find.byIcon(Icons.delete_outline_rounded);
      expect(deleteIcons, findsAtLeastNWidgets(1));

      await tester.tap(deleteIcons.first);
      await tester.pumpAndSettle();

      expect(find.text('Hapus Artikel?'), findsOneWidget);
      await tester.tap(find.text('Hapus'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Artikel berhasil dihapus'), findsOneWidget);
      await tester.pumpAndSettle();

      expect(articleService.getArticleById(created.id), isNull);
    });

    test('6. ImtCalculatorService saves and streams IMT records per user', () async {
      await ImtCalculatorService.saveImtRecordToFirestore(
        userId: 'usr_imt_test',
        bmi: 22.4,
        category: 'Normal',
        risk: 'Rendah',
        weight: 60.0,
        height: 163.5,
        gender: 'Perempuan',
        age: 24,
      );

      final history = await ImtCalculatorService.streamUserImtHistory('usr_imt_test').first;
      expect(history.isNotEmpty, isTrue);
      expect(history.first.bmi, 22.4);
      expect(history.first.category, 'Normal');
    });
  });
}
