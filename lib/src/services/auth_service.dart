import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_mode.dart';

/// Anonymous-first auth: no signup wall before value.
/// Account linking (Google/Apple) comes later for cross-device sync.
class AuthService {
  AuthService(this._mode);
  final AppMode _mode;

  static const _demoUid = 'demo-user';

  Future<String> ensureSignedIn() async {
    if (_mode == AppMode.demo) return _demoUid;
    final auth = FirebaseAuth.instance;
    final existing = auth.currentUser;
    if (existing != null) return existing.uid;
    final cred = await auth.signInAnonymously();
    return cred.user!.uid;
  }
}

final authServiceProvider = Provider<AuthService>(
  (ref) => AuthService(ref.watch(appModeProvider)),
);

final userIdProvider = FutureProvider<String>(
  (ref) => ref.watch(authServiceProvider).ensureSignedIn(),
);
