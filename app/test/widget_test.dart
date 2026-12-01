import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifedrop/main.dart';
import 'package:lifedrop/src/core/blood_groups.dart';
import 'package:lifedrop/src/core/router.dart';
import 'package:lifedrop/src/features/auth/onboarding_screen.dart';

void main() {
  testWidgets('onboarding shows the consent principles', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ar'),
        supportedLocales: [Locale('ar')],
        localizationsDelegates: [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: OnboardingScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('قطرة حياة'), findsOneWidget);
    expect(find.textContaining('رقمك لا يظهر لأحد'), findsOneWidget);
    expect(find.text('إنشاء حساب'), findsOneWidget);
    expect(find.text('لدي حساب بالفعل'), findsOneWidget);
  });

  test('blood compatibility table matches the standard', () {
    expect(canDonateTo('O-', 'AB+'), isTrue);
    expect(canDonateTo('AB+', 'O-'), isFalse);
    expect(canDonateTo('A-', 'A+'), isTrue);
    expect(canDonateTo('B+', 'A-'), isFalse);
    expect(kCompatibleDonors['AB+']!.length, 8);
  });

  testWidgets('app builds with the Arabic RTL shell and lands on onboarding', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [sessionProvider.overrideWith((ref) async => false)],
        child: const LifedropApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('قطرة حياة'), findsOneWidget);
  });
}
