import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifedrop/src/core/api_client.dart';
import 'package:lifedrop/src/core/models.dart';
import 'package:lifedrop/src/features/donations/donations_screen.dart';
import 'package:lifedrop/src/features/moderation/moderation_screen.dart';

class FakeApi extends ApiClient {
  FakeApi() : super(dio: Dio(), storage: const FlutterSecureStorage());

  @override
  Future<List<Donation>> listDonations() async => const [
        Donation(id: 'd1', donatedOn: '2025-11-20', kind: 'platelets'),
        Donation(id: 'd2', donatedOn: '2025-09-01', kind: 'whole_blood', note: 'مستشفى الملك فهد'),
      ];

  @override
  Future<BadgesInfo> badges() async => const BadgesInfo(
        donationCount: 2,
        earnedKeys: {'first_drop'},
        nextMilestoneKey: 'regular',
        nextThreshold: 5,
        nextRemaining: 3,
        catalog: [
          DonorBadge(key: 'first_drop', name: 'القطرة الأولى', description: 'سجّل أول تبرع لك', threshold: 1),
          DonorBadge(key: 'regular', name: 'متبرع منتظم', description: 'سجّل ٥ تبرعات', threshold: 5),
        ],
      );

  @override
  Future<ReminderInfo> reminder() async => const ReminderInfo(
        enabled: true,
        intervalDays: 90,
        lastDonationOn: '2025-11-20',
        nextOn: '2026-02-18',
        daysLeft: 80,
      );

  @override
  Future<List<ReportItem>> listReports({String status = 'open'}) async => const [
        ReportItem(
          id: 'r1',
          reason: 'إساءة استخدام التطبيق',
          status: 'open',
          reporterFirstName: 'مبلغ',
          reportedFirstName: 'مبلغ عنه',
          reportedCity: 'الرياض',
        ),
      ];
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
  testWidgets('donations screen shows reminder, badges and history with the personal-record note', (tester) async {
    await tester.pumpWidget(wrap(const DonationsScreen()));
    await tester.pumpAndSettle();
    expect(find.text('التذكير القادم'), findsOneWidget);
    expect(find.textContaining('تذكير شخصي'), findsNothing); // not due
    expect(find.text('القطرة الأولى'), findsOneWidget);
    expect(find.text('متبرع منتظم'), findsOneWidget);
    expect(find.text('صفائح دموية'), findsOneWidget);
    expect(find.textContaining('مستشفى الملك فهد'), findsOneWidget);
    expect(find.textContaining('لا يُستخدم لحساب أهلية طبية'), findsOneWidget);
  });

  testWidgets('moderation inbox lists open reports with actions', (tester) async {
    await tester.pumpWidget(wrap(const ModerationScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('بلاغ على مبلغ عنه'), findsOneWidget);
    expect(find.text('إساءة استخدام التطبيق'), findsOneWidget);
    expect(find.text('حل البلاغ'), findsOneWidget);
    expect(find.text('رفض'), findsOneWidget);
  });
}
