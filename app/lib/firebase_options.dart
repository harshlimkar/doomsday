// lib/firebase_options.dart
// ─────────────────────────────────────────────────────────────────────────────
// PLACEHOLDER – replace this file by running:
//   flutterfire configure
// in the app/ directory after creating your Firebase project.
// See: https://firebase.google.com/docs/flutter/setup
// ─────────────────────────────────────────────────────────────────────────────

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are not configured for this platform.',
        );
    }
  }

  // ── Fill these values from your Firebase project ──────────────────────────
  // Run `flutterfire configure` to auto-generate them.

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyD72xy7sR0Xp_M9X023iloD21oNHWbsyKM',
    appId: '1:113820854343:android:1ff26ab0c88b7226f8a962',
    messagingSenderId: '113820854343',
    projectId: 'avengers-doomsday-mcu',
    storageBucket: 'avengers-doomsday-mcu.firebasestorage.app',
  );
}
