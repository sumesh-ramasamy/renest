import 'package:clarity_flutter/clarity_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'firebase_options.dart';
import 'src/app.dart';
import 'src/features/onboarding/onboarding_screen.dart';
import 'src/router.dart';
import 'src/services/app_mode.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Live against Firebase; falls back to demo mode (mock generation)
  // if initialization fails so the UI is never blocked.
  var mode = AppMode.demo;
  try {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
    mode = AppMode.live;
  } catch (e) {
    debugPrint('Firebase init failed, running in demo mode: $e');
  }

  final prefs = await SharedPreferences.getInstance();
  final onboarded = prefs.getBool(kOnboardedKey) ?? false;

  // Session analytics (Microsoft Clarity). Masking is configured in
  // the Clarity dashboard: keep it on Strict so user room photos are
  // not captured in replays.
  final clarityConfig = ClarityConfig(
    projectId: 'xq3fzotmtm',
    logLevel: LogLevel.None,
  );

  runApp(
    ClarityWidget(
      clarityConfig: clarityConfig,
      app: ProviderScope(
        overrides: [
          appModeProvider.overrideWithValue(mode),
          onboardedProvider.overrideWith((ref) => onboarded),
        ],
        child: const RenestApp(),
      ),
    ),
  );
}
