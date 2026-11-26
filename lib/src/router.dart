import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'features/design/fullscreen_viewer.dart';
import 'features/design/result_screen.dart';
import 'features/design/style_picker_screen.dart';
import 'features/gallery/design_detail_screen.dart';
import 'features/gallery/gallery_screen.dart';
import 'features/home/home_screen.dart';
import 'features/onboarding/onboarding_screen.dart';
import 'features/paywall/paywall_screen.dart';
import 'features/settings/settings_screen.dart';
import 'models/design.dart';

/// Seeded from SharedPreferences in main(); flipped by onboarding.
final onboardedProvider = StateProvider<bool>((ref) => false);

final routerProvider = Provider<GoRouter>((ref) {
  final onboarded = ref.watch(onboardedProvider);
  return GoRouter(
    redirect: (context, state) {
      if (!onboarded && state.matchedLocation != '/welcome') {
        return '/welcome';
      }
      if (onboarded && state.matchedLocation == '/welcome') return '/';
      return null;
    },
    routes: [
      GoRoute(path: '/welcome', builder: (_, _) => const OnboardingScreen()),
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _Shell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(path: '/', builder: (_, _) => const HomeScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/gallery', builder: (_, _) => const GalleryScreen()),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
                path: '/settings', builder: (_, _) => const SettingsScreen()),
          ]),
        ],
      ),
      GoRoute(
        path: '/style',
        builder: (_, state) =>
            StylePickerScreen(photoPath: state.extra! as String),
      ),
      GoRoute(
        path: '/result',
        builder: (_, state) =>
            ResultScreen(request: state.extra! as DesignRequest),
      ),
      GoRoute(
        path: '/design',
        builder: (_, state) =>
            DesignDetailScreen(design: state.extra! as Design),
      ),
      GoRoute(
        path: '/viewer',
        pageBuilder: (_, state) => CustomTransitionPage(
          fullscreenDialog: true,
          child: FullscreenViewerScreen(design: state.extra! as Design),
          transitionsBuilder: (_, animation, _, child) =>
              FadeTransition(opacity: animation, child: child),
        ),
      ),
      GoRoute(path: '/paywall', builder: (_, _) => const PaywallScreen()),
    ],
  );
});

class _Shell extends StatelessWidget {
  const _Shell({required this.shell});
  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: (i) => shell.goBranch(
          i,
          initialLocation: i == shell.currentIndex,
        ),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.auto_awesome_outlined),
            selectedIcon: Icon(Icons.auto_awesome),
            label: 'Create',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'My designs',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
