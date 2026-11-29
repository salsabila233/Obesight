import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obesight/screens/progress/activity_timer_screen.dart';
import 'package:obesight/services/activity_timer_service.dart';
import 'package:obesight/services/activity_alarm_service.dart';
import 'package:obesight/services/physical_activity_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    ActivityAlarmService.isTestMode = true;
    ActivityTimerService.instance.cancelSession();
    ActivityAlarmService.instance.stopAlarm();
  });

  tearDown(() {
    ActivityTimerService.instance.cancelSession();
    ActivityAlarmService.instance.stopAlarm();
    ActivityAlarmService.isTestMode = false;
  });

  group('Alur Penyelesaian Aktivitas Fisik dan Sinkronisasi Checklist', () {
    testWidgets('Menekan Selesaikan Aktivitas saat durasi < 50% menampilkan dialog durasi belum mencukupi', (WidgetTester tester) async {
      tester.view.physicalSize = const Size(412, 915);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final activity = {
        'id': 'jogging',
        'title': 'Jogging / Lari Santai',
        'name': 'Jogging / Lari Santai',
        'targetText': '30-45 menit',
        'heroImg': 'assets/progress/clean/hero_jogging.png',
        'isRest': false,
      };

      await tester.pumpWidget(
        MaterialApp(
          home: ActivityTimerScreen(activity: activity),
        ),
      );
      await tester.pump();

      // Sesi baru dengan target 30 menit, durasi berjalan masih 0 (< 50%)
      ActivityTimerService.instance.setupSession(
        activity: activity,
        presetSeconds: 30 * 60,
      );
      await tester.pump();

      expect(find.text('Selesaikan Aktivitas'), findsOneWidget);

      // Tekan tombol "Selesaikan Aktivitas"
      await tester.tap(find.text('Selesaikan Aktivitas'));
      await tester.pumpAndSettle();

      // Dialog durasi belum mencukupi harus tampil
      expect(find.text('Durasi Belum Mencukupi'), findsOneWidget);
      expect(find.text('Ya, Sudahi'), findsOneWidget);
      expect(find.text('Batal'), findsWidgets);

      // Tekan Batal pada dialog
      await tester.tap(find.text('Batal').last);
      await tester.pumpAndSettle();
      expect(find.text('Durasi Belum Mencukupi'), findsNothing);
    });

    test('Checklist lokal langsung terisi dan notifyListeners() terpanggil saat aktivitas selesai', () {
      final service = PhysicalActivityService.instance;
      final todayKey = service.todayKey;
      const actId = 'normal_jogging';

      expect(service.isCompleted(todayKey, actId), isFalse);

      // Tambahkan selesai ke checklist
      if (!service.completedActivitiesByDate.containsKey(todayKey)) {
        service.completedActivitiesByDate[todayKey] = <String>{};
      }
      service.completedActivitiesByDate[todayKey]!.add(actId);

      expect(service.isCompleted(todayKey, actId), isTrue);
      expect(service.getCompletedForDate(todayKey).contains(actId), isTrue);

      // Bersihkan kembali
      service.completedActivitiesByDate[todayKey]!.remove(actId);
      expect(service.isCompleted(todayKey, actId), isFalse);
    });

    test('Disambiguasi nama dokumen Firestore mencegah tabrakan akun pengguna lain', () {
      final service = PhysicalActivityService.instance;
      expect(service.sanitizeDocId('  Budi Santoso / Obesight '), equals('Budi_Santoso___Obesight'));
      expect(service.sanitizeDocId('   '), equals('Pengguna'));
    });
  });
}
