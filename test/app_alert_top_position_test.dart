import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obesight/widgets/app_alert.dart';

void main() {
  testWidgets('AppAlert tampil tepat di bagian atas layar dan tidak menutupi area tengah', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(432, 960),
            padding: EdgeInsets.only(top: 32),
          ),
          child: Scaffold(
            body: Center(
              child: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () {
                    AppAlert.showSuccess(context, 'Profil berhasil diperbarui!');
                  },
                  child: const Text('Tampilkan Alert'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Tampilkan Alert'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final alertFinder = find.text('Profil berhasil diperbarui!');
    expect(alertFinder, findsOneWidget);

    final alertRect = tester.getRect(alertFinder);
    final buttonRect = tester.getRect(find.text('Tampilkan Alert'));

    // Harus tepat di area atas (dekat status bar topPadding=32 + 8), bukan di tengah layar
    expect(alertRect.top, lessThan(100));
    // Tidak menutupi konten tengah layar
    expect(alertRect.bottom, lessThan(buttonRect.top));

    // Selesaikan animasi/timer auto-dismiss (duration 3s + reverse 220ms)
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(alertFinder, findsNothing);
  });
}
