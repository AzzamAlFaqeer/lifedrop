import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lifedrop/main.dart';

/// Paced demo walkthrough for the demo video (recorded with adb screenrecord). The API must already be
/// running in demo mode (api: npm run dev, synthetic seed data). Pass the
/// device profile with --dart-define=PROFILE=phone (or tablet) and the API
/// address with --dart-define=API_BASE=http://10.0.2.2:3111 on an emulator.
const profile = String.fromEnvironment('PROFILE', defaultValue: 'device');

/// SCREENCAP=adb: the Android emulator runs headless (-no-window), where
/// takeScreenshot crashes (PixelCopy has no backing surface). The test prints
/// a marker and waits; app/scripts/run_emulator_drive.sh takes the picture
/// with `adb exec-out screencap -p`.
const screencap = String.fromEnvironment('SCREENCAP');
const shotWaitMs = int.fromEnvironment('SHOT_WAIT_MS', defaultValue: 2500);

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  Future<void> settle(WidgetTester t, [int seconds = 1]) async {
    await t.pump(const Duration(milliseconds: 100));
    await t.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      Duration(seconds: seconds + 20),
    );
  }

  /// Print what is on screen so a failing run explains itself.
  void dump(String why) {
    final texts = find
        .byType(Text)
        .evaluate()
        .map((e) => (e.widget as Text).data ?? '')
        .where((x) => x.isNotEmpty)
        .take(25)
        .toList();
    // ignore: avoid_print
    print('DIAG $why: TextField='
        '${find.byType(TextField, skipOffstage: false).evaluate().length} '
        'texts=$texts');
  }

  /// Type into the field whose decoration label is [label], then READ BACK
  /// the text: on a real device the IME can silently clobber test-entered
  /// text (seen on the citation-assistant emulator runs), so fall back to
  /// setting the controller directly, which is deterministic.
  Future<bool> typeInto(WidgetTester t, String label, String text) async {
    final field = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.labelText == label,
    );
    for (var attempt = 0; attempt < 3; attempt++) {
      if (field.evaluate().isEmpty) {
        dump('field "$label" missing');
        return false;
      }
      await t.ensureVisible(field.first);
      await t.pump(const Duration(milliseconds: 200));
      await t.enterText(field.first, text);
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pump(const Duration(milliseconds: 200));
      var entered = t.widget<TextField>(field.first).controller?.text ?? '';
      if (entered != text) {
        t.widget<TextField>(field.first).controller?.value =
            TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        await t.pump(const Duration(milliseconds: 200));
        entered = t.widget<TextField>(field.first).controller?.text ?? '';
      }
      if (entered == text) return true;
      dump('entered text did not stick in "$label" (attempt ${attempt + 1})');
    }
    return false;
  }

  Future<bool> tapText(WidgetTester t, String label) async {
    final target = find.text(label);
    if (target.evaluate().isEmpty) {
      final partial = find.textContaining(label);
      if (partial.evaluate().isEmpty) {
        dump('tap target "$label" missing');
        return false;
      }
      await t.tap(partial.first);
    } else {
      await t.tap(target.first);
    }
    await settle(t);
    return true;
  }

  Future<void> beat(WidgetTester t, [int ms = 2200]) async {
    await t.pump(const Duration(milliseconds: 100));
    await Future<void>.delayed(Duration(milliseconds: ms));
    await t.pump(const Duration(milliseconds: 100));
  }

  testWidgets('demo walkthrough', (t) async {
    await t.pumpWidget(const ProviderScope(child: LifedropApp()));
    await settle(t, 5);
    await t.pump(const Duration(seconds: 2));
    // The recorder waits for this marker before it starts.
    // ignore: avoid_print
    print('DEMO_START');
    await beat(t, 3000);                       // onboarding
    await tapText(t, 'لدي حساب بالفعل');
    await beat(t);                             // login screen
    await typeInto(t, 'رقم الجوال', '+966500000001');
    await beat(t, 1200);
    await typeInto(t, 'كلمة المرور', 'password123');
    await beat(t, 1200);
    await tapText(t, 'دخول');
    for (var i = 0; i < 40 && find.text('البحث').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    await beat(t, 3500);                       // cases list
    final scroll = find.byType(Scrollable);
    if (scroll.evaluate().isNotEmpty) {
      await t.drag(scroll.first, const Offset(0, -250));
      await beat(t, 1500);
      await t.drag(scroll.first, const Offset(0, 250));
      await beat(t, 1500);
    }
    for (final tab in ['البحث', 'الطلبات', 'المحادثات', 'حسابي']) {
      await tapText(t, tab);
      await beat(t, 3000);
    }
    // Logout from the profile tab if the button exists.
    for (final label in ['تسجيل الخروج', 'خروج']) {
      if (find.textContaining(label).evaluate().isNotEmpty) {
        await tapText(t, label);
        await beat(t, 2500);
        // confirm dialog, if any
        if (find.text('تأكيد').evaluate().isNotEmpty) {
          await tapText(t, 'تأكيد');
          await beat(t, 2500);
        }
        break;
      }
    }
    // ignore: avoid_print
    print('DEMO_END');
    await beat(t, 1500);
  });
}
