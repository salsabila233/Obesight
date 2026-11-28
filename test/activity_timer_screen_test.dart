import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:obesight/screens/progress/activity_timer_screen.dart';

void main() {
  testWidgets('ActivityTimerScreen displays single centered timer and presets', (WidgetTester tester) async {
    // Set standard mobile screen size for test
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final activity = {
      'id': 'jogging',
      'title': 'Jogging',
      'targetText': '30-60 menit',
      'heroImg': 'assets/progress/clean/hero_jogging.png',
      'specs': {'calories': '300 kkal'},
    };

    await tester.pumpWidget(
      MaterialApp(
        home: ActivityTimerScreen(activity: activity),
      ),
    );
    await tester.pump();

    // Verify Target header
    expect(find.text('Target'), findsOneWidget);
    expect(find.text('30-60 menit'), findsOneWidget);

    // Verify initial single centered timer text is '00 : 00 : 00'
    expect(find.text('00 : 00 : 00'), findsOneWidget);

    // Verify no stacked '59:59' exists
    expect(find.text('59:59'), findsNothing);

    // Verify preset options are present
    expect(find.text('30:00'), findsOneWidget);
    expect(find.text('45:00'), findsOneWidget);
    expect(find.text('60:00'), findsOneWidget);

    // Verify action buttons
    expect(find.text('Selesaikan Aktivitas'), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);

    // Tap on preset '30:00'
    await tester.tap(find.text('30:00'));
    await tester.pump();

    // Now '00 : 30 : 00' should be displayed in the main timer circle
    expect(find.text('00 : 30 : 00'), findsOneWidget);
    expect(find.text('30:00'), findsOneWidget);

    // Tap on preset '45:00'
    await tester.tap(find.text('45:00'));
    await tester.pump();

    // Now '00 : 45 : 00' should be in the main circle as well
    expect(find.text('00 : 45 : 00'), findsOneWidget);
    expect(find.text('45:00'), findsOneWidget);
  });

  testWidgets('ActivityTimerScreen scaffold and bottom fill background is white (not green) for all activity types', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final testActivities = [
      {
        'id': 'normal_jogging',
        'title': 'Jogging / Lari Santai',
        'heroImg': 'assets/progress/clean/hero_jogging.png',
      },
      {
        'id': 'underweight_strength',
        'title': 'Latihan Beban & Kekuatan',
        'heroImg': 'assets/progress/clean/hero_jogging.png',
      },
      {
        'id': 'underweight_calisthenics',
        'title': 'Kalistenik Kompon (Bodyweight)',
        'heroImg': 'assets/progress/clean/hero_jogging.png',
      },
      {
        'id': 'underweight_core',
        'title': 'Latihan Otot Inti & Stabilitas Postur',
        'heroImg': 'assets/progress/clean/hero_jogging.png',
      },
      {
        'id': 'underweight_recovery',
        'title': 'Peregangan, Pemulihan & Mobilitas',
        'heroImg': 'assets/progress/clean/hero_jogging.png',
      },
    ];

    for (final act in testActivities) {
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.light(),
          home: ActivityTimerScreen(activity: act),
        ),
      );
      await tester.pump();

      // 1. Scaffold background must be pure white (not green headerColor)
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, equals(Colors.white));
      expect(scaffold.backgroundColor, isNot(equals(const Color(0xFF246B4D))));

      // 2. CustomScrollView contains SliverFillRemaining with white background at end of slivers
      final customScrollView = tester.widget<CustomScrollView>(
        find.byType(CustomScrollView),
      );
      final lastSliver = customScrollView.slivers.last;
      expect(lastSliver, isA<SliverFillRemaining>());
      final fillRemaining = lastSliver as SliverFillRemaining;
      expect(fillRemaining.hasScrollBody, isFalse);
      expect(fillRemaining.child, isA<Container>());
      final container = fillRemaining.child as Container;
      expect(container.color, equals(Colors.white));
    }
  });

  testWidgets('ActivityTimerScreen dark mode uses dark sheet color for scaffold background', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final activity = {
      'id': 'normal_jogging',
      'title': 'Jogging / Lari Santai',
      'heroImg': 'assets/progress/clean/hero_jogging.png',
    };

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(),
        home: ActivityTimerScreen(activity: activity),
      ),
    );
    await tester.pump();

    final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
    expect(scaffold.backgroundColor, equals(const Color(0xFF0F172A)));
    expect(scaffold.backgroundColor, isNot(equals(const Color(0xFF246B4D))));
  });
}
