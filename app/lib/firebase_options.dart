// lib/firebase_options.dart
// ─────────────────────────────────────────────────────────────────────────────
// Production Firebase configuration loaded dynamically from .env or environment.
// Never hardcode API keys or credentials directly in source files.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, TargetPlatform;
import 'package:flutter_dotenv/flutter_dotenv.dart';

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

  static FirebaseOptions get android => FirebaseOptions(
    apiKey: dotenv.env['FIREBASE_API_KEY'] ??
        const String.fromEnvironment('FIREBASE_API_KEY', defaultValue: ''),
    appId: dotenv.env['FIREBASE_APP_ID'] ??
        const String.fromEnvironment('FIREBASE_APP_ID', defaultValue: ''),
    messagingSenderId: dotenv.env['FIREBASE_MESSAGING_SENDER_ID'] ??
        const String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID', defaultValue: ''),
    projectId: dotenv.env['FIREBASE_PROJECT_ID'] ??
        const String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: ''),
    storageBucket: dotenv.env['FIREBASE_STORAGE_BUCKET'] ??
        const String.fromEnvironment('FIREBASE_STORAGE_BUCKET', defaultValue: ''),
  );
}
