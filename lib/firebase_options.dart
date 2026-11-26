// Placeholder. This repository does not ship a Firebase configuration.
//
// Create your own Firebase project and run `flutterfire configure`; it
// replaces this file and writes android/app/google-services.json and
// ios/Runner/GoogleService-Info.plist.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    throw UnsupportedError(
      'Firebase is not configured. Run `flutterfire configure` with your '
      'own Firebase project.',
    );
  }
}
