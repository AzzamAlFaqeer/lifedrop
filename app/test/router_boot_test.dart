import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifedrop/main.dart';
import 'package:lifedrop/src/core/api_client.dart';
import 'package:lifedrop/src/core/models.dart';

/// Counts API calls and gates the session check so the test controls when
/// the stored session finishes restoring.
class GatedApi extends ApiClient {
  GatedApi() : super(dio: Dio(), storage: const FlutterSecureStorage());

  final sessionGate = Completer<bool>();
  int listCasesCalls = 0;

  @override
  Future<bool> get hasSession => sessionGate.future;

  @override
  Future<List<CaseItem>> listCases({String? city}) async {
    listCasesCalls++;
    return [
      CaseItem(
        id: 'c1',
        bloodGroup: 'A+',
        city: 'الرياض',
        urgency: 'critical',
        note: 'حالة تجريبية',
        createdAt: DateTime(2026, 1, 1),
        expiresAt: DateTime(2026, 1, 3),
      ),
    ];
  }

  @override
  Future<DonorProfile> myProfile() async => const DonorProfile(
        id: 'me',
        displayName: 'مستخدم تجريبي',
        bloodGroup: 'O-',
        city: 'الرياض',
      );
}

void main() {
  testWidgets('cold start holds on the boot screen and fires no API calls', (
    tester,
  ) async {
    final api = GatedApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(api)],
        child: const LifedropApp(),
      ),
    );
    await tester.pump();
    // Session still restoring: boot spinner, and crucially the shell never
    // mounted, so no unauthenticated /cases request went out.
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(api.listCasesCalls, 0);

    api.sessionGate.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('قطرة حياة'), findsOneWidget);
    expect(api.listCasesCalls, 0);
  });

  testWidgets('cold start with a session lands on cases and loads once', (
    tester,
  ) async {
    final api = GatedApi();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(api)],
        child: const LifedropApp(),
      ),
    );
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(api.listCasesCalls, 0);

    api.sessionGate.complete(true);
    await tester.pumpAndSettle();
    expect(find.text('الحالات المستعجلة'), findsOneWidget);
    expect(find.textContaining('تحتاج فصيلة A+'), findsOneWidget);
    expect(api.listCasesCalls, 1);
  });
}
