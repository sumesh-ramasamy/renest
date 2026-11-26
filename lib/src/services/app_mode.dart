import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app is running against real Firebase or the local mock stack.
enum AppMode { demo, live }

final appModeProvider = Provider<AppMode>(
  (ref) => AppMode.demo, // overridden in main()
);
