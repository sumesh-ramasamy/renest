import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/design.dart';
import '../../services/credits_service.dart';
import '../../services/generation_service.dart';
import '../../widgets/before_after_slider.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  /// One-time photo tips before the first capture: bad input photos are
  /// the #1 avoidable cause of disappointing results.
  Future<bool> _maybeShowPhotoTips(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('photo_tips_shown') ?? false) return true;
    if (!context.mounted) return true;

    final proceed = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        final scheme = Theme.of(context).colorScheme;
        Widget tip(IconData icon, String title, String sub) => ListTile(
              leading: Icon(icon, color: scheme.primary),
              title: Text(title),
              subtitle: Text(sub, style: const TextStyle(fontSize: 13)),
            );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Three tips for a great design',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              tip(Icons.open_in_full, 'Step back',
                  'Capture the whole room from a corner, not one wall.'),
              tip(Icons.wb_sunny_outlined, 'Light it up',
                  'Daylight or lights on: dark photos make dark designs.'),
              tip(Icons.stay_current_portrait, 'Hold it level',
                  'Straight and steady keeps walls and windows true.'),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Got it'),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
    await prefs.setBool('photo_tips_shown', true);
    return proceed ?? false;
  }

  Future<void> _pickPhoto(BuildContext context, ImageSource source) async {
    if (!await _maybeShowPhotoTips(context)) return;
    if (!context.mounted) return;
    // Wide limits so panorama shots keep their sweep.
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 4096,
      maxHeight: 4096,
      imageQuality: 90,
    );
    if (picked != null && context.mounted) {
      context.push('/style', extra: picked.path);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final credits = ref.watch(creditBalanceProvider);
    final history = ref.watch(galleryDesignsProvider).valueOrNull ?? [];
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Renest',
                    style: Theme.of(context).textTheme.headlineMedium),
                ActionChip(
                  avatar: Icon(Icons.auto_awesome,
                      size: 16, color: scheme.primary),
                  label: Text('${credits.valueOrNull ?? "·"} designs'),
                  onPressed: () => context.push('/paywall'),
                ),
              ],
            ),
            const SizedBox(height: 20),

            // Hero: the product IS the demo. Draggable.
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: AspectRatio(
                aspectRatio: 4 / 3,
                child: history.isEmpty
                    ? const BeforeAfterSlider(
                        beforePath: 'assets/demo/before.jpg',
                        afterPath: 'assets/demo/after.jpg',
                      )
                    : BeforeAfterSlider(
                        beforePath: history.first.beforeUrl,
                        afterPath: history.first.afterUrl,
                      ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                history.isEmpty
                    ? 'Drag the handle: this is a real redesign'
                    : 'Your latest design: drag to compare',
                style:
                    TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
              ),
            ),
            const SizedBox(height: 24),

            Text(
              'Redesign your room.\nKeep your room.',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => _pickPhoto(context, ImageSource.camera),
              icon: const Icon(Icons.photo_camera_outlined),
              label: const Text('Photograph my room'),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _pickPhoto(context, ImageSource.gallery),
              icon: const Icon(Icons.photo_library_outlined),
              label: const Text('Choose from gallery'),
            ),
            const SizedBox(height: 24),

            // Style teaser: sets expectations + seeds the choice.
            Text('Styles', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            SizedBox(
              height: 110,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: DesignStyle.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final style = DesignStyle.values[i];
                  return GestureDetector(
                    onTap: () => _pickPhoto(context, ImageSource.gallery),
                    child: SizedBox(
                      width: 130,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              'assets/styles/${style.name}.jpg',
                              height: 84,
                              width: 130,
                              fit: BoxFit.cover,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(style.label,
                              style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class DesignThumb extends StatelessWidget {
  const DesignThumb({super.key, required this.pathOrUrl});
  final String pathOrUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (pathOrUrl.startsWith('http')) {
      // Disk-cached + decoded at thumbnail size: grids stay fast even
      // though the stored designs are full-resolution.
      return CachedNetworkImage(
        imageUrl: pathOrUrl,
        fit: BoxFit.cover,
        memCacheWidth: 600,
        fadeInDuration: const Duration(milliseconds: 150),
        placeholder: (context, _) => ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: Icon(
            Icons.image_outlined,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.4),
          ),
        ),
        errorWidget: (context, _, _) => ColoredBox(
          color: scheme.surfaceContainerHighest,
          child: const Icon(Icons.broken_image_outlined),
        ),
      );
    }
    if (pathOrUrl.startsWith('assets/')) {
      return Image.asset(pathOrUrl, fit: BoxFit.cover, cacheWidth: 600);
    }
    if (isLocalPath(pathOrUrl)) {
      return Image.file(File(pathOrUrl), fit: BoxFit.cover, cacheWidth: 600);
    }
    return ColoredBox(
      color: scheme.surfaceContainerHighest,
      child: const Icon(Icons.image_outlined),
    );
  }
}
