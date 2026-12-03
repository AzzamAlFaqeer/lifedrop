import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:lifedrop/main.dart';

/// Real-app screenshots on a device or emulator. The API must already be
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
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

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

  Future<void> shot(WidgetTester t, String name, {String? waitForText}) async {
    // Some shots must show specific content (e.g. the seeded cases) before
    // the capture; wait for it so the marker cannot race the data build.
    if (waitForText != null) {
      var found = false;
      for (var i = 0; i < 40 && !found; i++) {
        await t.pump(const Duration(milliseconds: 250));
        found = find.textContaining(waitForText).evaluate().isNotEmpty;
      }
      if (!found) dump('shot $name: expected text "$waitForText" missing');
    }
    await settle(t);
    if (screencap == 'adb') {
      // The drive script captures the moment the marker appears. On
      // swiftshader (software GPU) the final frame can still be rasterizing
      // then, which produced a torn tablet capture (a card clipped
      // mid-frame). Force a last frame, let it finish, and give the slow
      // compositor a beat before marking.
      await t.pump(const Duration(milliseconds: 300));
      await Future<void>.delayed(const Duration(milliseconds: 800));
      // ignore: avoid_print
      print('SHOTMARK:$profile-$name');
      await t.pump(const Duration(milliseconds: 100));
      await Future<void>.delayed(const Duration(milliseconds: shotWaitMs));
    } else {
      await binding.takeScreenshot('$profile-$name');
    }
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

  testWidgets('main screens on the demo data', (t) async {
    if (screencap != 'adb') await binding.convertFlutterSurfaceToImage();
    await t.pumpWidget(const ProviderScope(child: LifedropApp()));
    await settle(t, 5);
    await t.pump(const Duration(seconds: 2));

    final missing = <String>[];

    // 01 onboarding (first run on a fresh emulator)
    if (find.textContaining('لدي حساب بالفعل').evaluate().isEmpty) {
      dump('onboarding missing');
      missing.add('01-onboarding');
    }
    await shot(t, '01-onboarding');

    // 02 login
    if (!await tapText(t, 'لدي حساب بالفعل')) missing.add('02-login');
    await shot(t, '02-login');

    // 03 cases (post-login home)
    final typedPhone = await typeInto(t, 'رقم الجوال', '+966500000001');
    final typedPass = await typeInto(t, 'كلمة المرور', 'password123');
    if (!typedPhone || !typedPass) missing.add('03-cases');
    await tapText(t, 'دخول');
    // wait for the home shell: the bottom navigation labels appear
    var home = false;
    for (var i = 0; i < 40 && !home; i++) {
      await t.pump(const Duration(milliseconds: 500));
      home = find.text('البحث').evaluate().isNotEmpty;
    }
    if (!home) {
      dump('home shell after login missing');
      missing.add('03-cases');
    }
    // The third seeded case (A+ critical, Riyadh) is the last card; waiting
    // for it guarantees the whole list built before the capture.
    await shot(t, '03-cases', waitForText: 'تحتاج فصيلة A+');

    // 04-07 tabs
    for (final (tab, name) in [
      ('البحث', '04-search'),
      ('الطلبات', '05-requests'),
      ('المحادثات', '06-chat'),
      ('حسابي', '07-profile'),
    ]) {
      if (!await tapText(t, tab)) missing.add(name);
      await shot(t, name);
    }

    expect(missing, isEmpty, reason: 'screens not captured: $missing');
  });
}
