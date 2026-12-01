import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifedrop/src/core/api_client.dart';
import 'package:lifedrop/src/core/models.dart';
import 'package:lifedrop/src/features/search/search_screen.dart';
import 'package:lifedrop/src/features/cases/cases_screen.dart';

class FakeApi extends ApiClient {
  FakeApi() : super(dio: Dio(), storage: const FlutterSecureStorage());

  @override
  Future<List<DonorSummary>> searchDonors({String? bloodGroup, String? city, bool compatible = true}) async => [
        const DonorSummary(
          id: 'd1',
          firstName: 'متبرع',
          bloodGroup: 'O-',
          city: 'الرياض',
          availabilityNote: 'متاح عادة بعد المغرب',
        ),
      ];

  @override
  Future<List<CaseItem>> listCases({String? city}) async => [
        CaseItem(
          id: 'c1',
          bloodGroup: 'O+',
          city: 'الرياض',
          urgency: 'critical',
          note: 'حالة تجريبية',
          createdAt: DateTime(2026, 1, 1),
          expiresAt: DateTime(2026, 1, 3),
        ),
      ];

  @override
  Future<DonorProfile> myProfile() async => const DonorProfile(
        id: 'me',
        displayName: 'مستخدم تجريبي',
        bloodGroup: 'A+',
        city: 'جدة',
      );
}

Widget wrap(Widget child) => ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(FakeApi())],
      child: MaterialApp(
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: child,
      ),
    );

void main() {
  testWidgets('search shows donors without exposing phone numbers', (tester) async {
    await tester.pumpWidget(wrap(const SearchScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('بحث'));
    await tester.pumpAndSettle();
    expect(find.text('متبرع — الرياض'), findsOneWidget);
    expect(find.text('طلب تواصل'), findsOneWidget);
    expect(find.textContaining('05'), findsNothing);
  });

  testWidgets('cases feed lists open cases with the eligibility note', (tester) async {
    await tester.pumpWidget(wrap(const CasesScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('تحتاج فصيلة O+'), findsOneWidget);
    expect(find.text('قرار الأهلية النهائي للمستشفى وحده.'), findsOneWidget);
  });
}
