import 'package:flutter/foundation.dart';
import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

class FirebaseServices {
  FirebaseServices._();

  static final FirebaseAnalytics analytics = FirebaseAnalytics.instance;
  static final FirebaseMessaging messaging = FirebaseMessaging.instance;

  static Future<void> initialize() async {
    // App Check (bot & abuse protection)
    try {
      await FirebaseAppCheck.instance.activate(
        providerAndroid: kDebugMode
            ? const AndroidDebugProvider()
            : const AndroidPlayIntegrityProvider(),
        providerApple: kDebugMode
            ? const AppleDebugProvider()
            : const AppleAppAttestProvider(),
      );
    } catch (e) {
      debugPrint('FirebaseAppCheck.activate failed: $e');
    }

    // Crashlytics collection (disabled in debug by default)
    try {
      await FirebaseCrashlytics.instance
          .setCrashlyticsCollectionEnabled(!kDebugMode);
    } catch (e) {
      debugPrint('FirebaseCrashlytics setup failed: $e');
    }

    // Push notifications permission (non-blocking)
    try {
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (e) {
      debugPrint('FirebaseMessaging.requestPermission failed: $e');
    }
  }

  static void recordError(
    Object error,
    StackTrace? stack, {
    bool fatal = false,
  }) {
    try {
      FirebaseCrashlytics.instance.recordError(
        error,
        stack ?? StackTrace.current,
        fatal: fatal,
      );
    } catch (e) {
      debugPrint('FirebaseCrashlytics.recordError failed: $e');
    }
  }

  static Future<String?> getFcmToken() async {
    try {
      final fidFuture = messaging.onRegistered.first;
      await messaging.register();
      return await fidFuture;
    } catch (e) {
      debugPrint('FirebaseMessaging.register failed: $e');
      return null;
    }
  }
}
