import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:lifedrop/src/core/api_client.dart';
import 'package:lifedrop/src/core/models.dart';
import 'package:lifedrop/src/features/search/search_screen.dart';
import 'package:lifedrop/src/features/cases/cases_screen.dart';
import 'package:lifedrop/src/features/profile/account_screen.dart';
import 'package:lifedrop/src/features/profile/blocked_screen.dart';

class FakeApi extends ApiClient {
  FakeApi() : super(dio: Dio(), storage: const FlutterSecureStorage());

  List<BlockedUser> blocked = [const BlockedUser(userId: 'u1', firstName: 'سالم'), const BlockedUser(userId: 'u2', firstName: 'ريم')];
  final unblocked = <String>[];

  @override
  Future<List<BlockedUser>> blockedUsers() async => List.of(blocked);

  @override
  Future<void> unblock(String userId) async {
    if (failWith != null) throw ApiException(500, failWith!);
    unblocked.add(userId);
    blocked = blocked.where((b) => b.userId != userId).toList();
  }

  String? changedTo;
  String? deletedWith;
  String? failWith;

  @override
  Future<void> changePassword({required String current, required String next}) async {
    if (failWith != null) throw ApiException(403, failWith!);
    changedTo = next;
  }

  @override
  Future<void> deleteAccount({required String password}) async {
    if (failWith != null) throw ApiException(403, failWith!);
    deletedWith = password;
  }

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

Widget wrap(Widget child, {FakeApi? api}) => ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api ?? FakeApi())],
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

  testWidgets('account: password form validates, then sends the change', (tester) async {
    final api = FakeApi();
    await tester.pumpWidget(wrap(const AccountScreen(), api: api));
    await tester.tap(find.text('تغيير كلمة المرور').last);
    await tester.pumpAndSettle();
    expect(find.text('أدخل كلمة المرور الحالية'), findsOneWidget);
    expect(api.changedTo, isNull);

    await tester.enterText(find.widgetWithText(TextFormField, 'كلمة المرور الحالية'), 'password123');
    await tester.enterText(find.widgetWithText(TextFormField, 'كلمة المرور الجديدة'), 'newpassword456');
    await tester.enterText(find.widgetWithText(TextFormField, 'تأكيد كلمة المرور الجديدة'), 'different999');
    await tester.tap(find.text('تغيير كلمة المرور').last);
    await tester.pumpAndSettle();
    expect(find.text('غير مطابقة'), findsOneWidget);
    expect(api.changedTo, isNull);

    await tester.enterText(find.widgetWithText(TextFormField, 'تأكيد كلمة المرور الجديدة'), 'newpassword456');
    await tester.tap(find.text('تغيير كلمة المرور').last);
    await tester.pumpAndSettle();
    expect(api.changedTo, 'newpassword456');
    expect(find.textContaining('تم تغيير كلمة المرور'), findsOneWidget);
  });

  testWidgets('account: wrong current password shows the server message', (tester) async {
    final api = FakeApi()..failWith = 'wrong_password';
    await tester.pumpWidget(wrap(const AccountScreen(), api: api));
    await tester.enterText(find.widgetWithText(TextFormField, 'كلمة المرور الحالية'), 'x');
    await tester.enterText(find.widgetWithText(TextFormField, 'كلمة المرور الجديدة'), 'newpassword456');
    await tester.enterText(find.widgetWithText(TextFormField, 'تأكيد كلمة المرور الجديدة'), 'newpassword456');
    await tester.tap(find.text('تغيير كلمة المرور').last);
    await tester.pumpAndSettle();
    expect(find.text('كلمة المرور الحالية غير صحيحة'), findsOneWidget);
  });

  testWidgets('account: delete needs the dialog and a password, cancel deletes nothing', (tester) async {
    final api = FakeApi();
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, __) => const AccountScreen()),
      GoRoute(path: '/onboarding', builder: (_, __) => const Scaffold(body: Text('شاشة البداية'))),
    ]);
    await tester.pumpWidget(ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(api)],
      child: MaterialApp.router(
        routerConfig: router,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف حسابي'));
    await tester.pumpAndSettle();
    expect(find.text('حذف الحساب نهائيًا؟'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(api.deletedWith, isNull);

    await tester.tap(find.text('حذف حسابي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف نهائي'));
    await tester.pumpAndSettle();
    expect(find.text('أدخل كلمة المرور للتأكيد'), findsOneWidget);
    expect(api.deletedWith, isNull);

    await tester.tap(find.text('حذف حسابي'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'كلمة المرور للتأكيد'), 'password123');
    await tester.tap(find.text('حذف نهائي'));
    await tester.pumpAndSettle();
    expect(api.deletedWith, 'password123');
    expect(find.text('شاشة البداية'), findsOneWidget);
  });

  testWidgets('blocked: lists first names, unblock asks first and removes the row', (tester) async {
    final api = FakeApi();
    await tester.pumpWidget(wrap(const BlockedScreen(), api: api));
    await tester.pumpAndSettle();
    expect(find.text('سالم'), findsOneWidget);
    expect(find.text('ريم'), findsOneWidget);

    await tester.tap(find.text('فك الحظر').first);
    await tester.pumpAndSettle();
    expect(find.text('فك الحظر عن سالم؟'), findsOneWidget);
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(api.unblocked, isEmpty);

    await tester.tap(find.text('فك الحظر').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('فك الحظر').last);
    await tester.pumpAndSettle();
    expect(api.unblocked, ['u1']);
    expect(find.text('سالم'), findsNothing);
    expect(find.text('ريم'), findsOneWidget);
  });

  testWidgets('blocked: empty state', (tester) async {
    final api = FakeApi()..blocked = [];
    await tester.pumpWidget(wrap(const BlockedScreen(), api: api));
    await tester.pumpAndSettle();
    expect(find.text('لم تحظر أحدًا'), findsOneWidget);
  });
}
