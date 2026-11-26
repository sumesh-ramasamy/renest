import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'router.dart';
import 'theme.dart';

class RenestApp extends ConsumerWidget {
  const RenestApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'Renest',
      debugShowCheckedModeBanner: false,
      theme: RenestTheme.light,
      darkTheme: RenestTheme.dark,
      routerConfig: router,
    );
  }
}
