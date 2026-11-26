import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_mode.dart';
import 'auth_service.dart';

/// Free tier: 3 real designs (full quality, no watermark tricks).
/// Credits are the primary monetization: packs suit bursty redecoration
/// usage better than subscriptions.
const kFreeCredits = 3;

class CreditsService {
  CreditsService(this._mode, this._auth);
  final AppMode _mode;
  final AuthService _auth;

  int _demoCredits = kFreeCredits;

  Future<int> balance() async {
    if (_mode == AppMode.demo) return _demoCredits;
    final uid = await _auth.ensureSignedIn();
    final doc = await FirebaseFirestore.instance.doc('users/$uid').get();
    // No doc yet = brand-new user: the backend seeds kFreeCredits on
    // first generation, so show the same number here.
    if (!doc.exists) return kFreeCredits;
    return (doc.data()?['credits'] as num?)?.toInt() ?? 0;
  }

  /// Demo-mode only: live mode decrements server-side in the Cloud Function
  /// so a client can never mint credits.
  void consumeDemoCredit() {
    if (_mode == AppMode.demo && _demoCredits > 0) _demoCredits--;
  }
}

final creditsServiceProvider = Provider<CreditsService>(
  (ref) => CreditsService(
    ref.watch(appModeProvider),
    ref.watch(authServiceProvider),
  ),
);

final creditBalanceProvider = FutureProvider<int>(
  (ref) => ref.watch(creditsServiceProvider).balance(),
);
