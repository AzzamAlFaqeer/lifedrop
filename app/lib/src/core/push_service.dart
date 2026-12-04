import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import 'api_client.dart';

/// Push notifications via Firebase Cloud Messaging. Fully optional: if
/// Firebase cannot initialize (missing config, unsupported platform, no
/// network) the app keeps working and skips registration silently.
class PushService {
  PushService._();

  static bool _initialized = false;
  static bool _registered = false;

  static Future<void> setup(ApiClient api) async {
    // Web build: no push, the app polls (no browser permission prompt).
    if (kIsWeb) return;
    try {
      if (!_initialized) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
        _initialized = true;
      }
      if (_registered) return;
      if (!await api.hasSession) return;
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      final platform = kIsWeb ? 'web' : 'android';
      final token = await messaging.getToken(vapidKey: kIsWeb ? firebaseVapidKey : null);
      if (token != null) {
        await api.registerDevice(token: token, platform: platform);
      }
      FirebaseMessaging.instance.onTokenRefresh.listen((t) async {
        try {
          await api.registerDevice(token: t, platform: platform);
        } catch (_) {/* retried on next launch */}
      });
      // Foreground messages: the app already refreshes conversations on open;
      // payloads stay generic so there is nothing sensitive to surface here.
      FirebaseMessaging.onMessage.listen((_) {});
      if (!kIsWeb) FirebaseMessaging.onBackgroundMessage(_backgroundHandler);
      _registered = true;
    } catch (_) {
      // Push unavailable: leave the app fully functional without it.
    }
  }
}

@pragma('vm:entry-point')
Future<void> _backgroundHandler(RemoteMessage message) async {}
