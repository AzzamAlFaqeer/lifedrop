// Firebase project configuration for lifedrop-bd8d9.
// Public client values only (same data google-services.json carries); safe to
// commit. The web vapid key pairs with web/firebase-messaging-sw.js.
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        return web; // other platforms fall back to web config; init is guarded
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDjBXR2CqRFfvay9rjzTye66Ys24qVRpFY',
    appId: '1:1036709658269:web:fff68a827b911bdbd99e74',
    messagingSenderId: '1036709658269',
    projectId: 'lifedrop-bd8d9',
    authDomain: 'lifedrop-bd8d9.firebaseapp.com',
    storageBucket: 'lifedrop-bd8d9.firebasestorage.app',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyDjBXR2CqRFfvay9rjzTye66Ys24qVRpFY',
    appId: '1:1036709658269:android:6dc09a44a79be224d99e74',
    messagingSenderId: '1036709658269',
    projectId: 'lifedrop-bd8d9',
    storageBucket: 'lifedrop-bd8d9.firebasestorage.app',
  );
}

const firebaseVapidKey = 'BOxmiCeaolDIjDudqyPWrJLvHXzoSnilsWKjnXNYz1Q7dewsMD5mxQV9Cy2C2BtFrrtBQUAu8n9blWcZgIDwU4A';
