import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:sj_app/firebase_options.dart';

/// Single place for Firebase + Firestore startup settings.
///
/// Must run before any repository touches Firestore.
class FirebaseBootstrap {
  const FirebaseBootstrap._();

  /// Max allowed by Firestore Settings (1MB–100MB inclusive).
  static const int cacheSizeBytes = 100 * 1024 * 1024;

  static Future<void> initialize() async {
    await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
    FirebaseFirestore.instance.settings = const Settings(
      persistenceEnabled: true,
      cacheSizeBytes: cacheSizeBytes,
    );
  }
}
