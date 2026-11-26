import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../models/design.dart';
import '../../services/app_mode.dart';
import '../../services/auth_service.dart';
import '../../services/credits_service.dart';
import '../../services/generation_service.dart';
import '../../services/media_service.dart';
import '../../widgets/before_after_slider.dart';
import '../../widgets/design_notes_section.dart';

class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({super.key, required this.request});
  final DesignRequest request;

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  late Future<Design> _future;
  Design? _lastDesign;
  bool _saving = false;
  bool _saved = false;
  bool _retriedOnce = false;

  static const _refinementChips = [
    'Brighter',
    'Cozier',
    'More minimal',
    'Different colors',
    'Keep my furniture',
    'More plants',
    'Less clutter',
    'More luxurious',
  ];

  @override
  void initState() {
    super.initState();
    _future = _run(widget.request);
  }

  late DesignRequest _currentRequest = widget.request;

  Future<Design> _run(DesignRequest request) async {
    _currentRequest = request;
    setState(() => _saved = false);
    final design =
        await ref.read(generationServiceProvider).generate(request);
    ref.read(creditsServiceProvider).consumeDemoCredit();
    ref.read(designHistoryProvider.notifier).add(design);
    ref.invalidate(creditBalanceProvider);
    _lastDesign = design;
    // The reveal is the payoff moment: mark it.
    HapticFeedback.mediumImpact();
    _autoSave(design);
    return design;
  }

  /// Auto-save (default on): a design you made should never be lost.
  /// Silent on success: the UI just flips the Save button to "Saved".
  Future<void> _autoSave(Design design) async {
    if (!await MediaService.autoSaveEnabled()) return;
    try {
      await ref.read(mediaServiceProvider).saveToPhotos(design.afterUrl);
      if (mounted) setState(() => _saved = true);
    } catch (_) {
      // Permission denied or transient failure: manual Save still works.
    }
  }

  /// Ask what should change instead of blindly re-rolling: the user
  /// knows exactly what was wrong, so let the model know too.
  Future<void> _regenerate() async {
    final refinement = await _askRefinement();
    if (refinement == null) return; // sheet dismissed
    final retryId = _lastDesign?.id;
    final request = retryId == null
        ? widget.request
        : widget.request.asRetryOf(
            retryId,
            refinement: refinement.isEmpty ? null : refinement,
          );
    _retriedOnce = true;
    setState(() => _future = _run(request));
  }

  /// Returns the refinement text ('' = plain retry), or null if
  /// cancelled.
  Future<String?> _askRefinement() {
    final selected = <String>{};
    final controller = TextEditingController();
    return showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'What should change?',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final chip in _refinementChips)
                    FilterChip(
                      label: Text(chip),
                      selected: selected.contains(chip),
                      onSelected: (on) => setSheetState(() {
                        on ? selected.add(chip) : selected.remove(chip);
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  labelText: 'Anything else? (optional)',
                  hintText: 'e.g. warmer wood, no wall art',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.auto_awesome),
                  label: Text(
                    _retriedOnce
                        ? 'Regenerate · 1 credit'
                        : 'Regenerate · free',
                  ),
                  onPressed: () {
                    final parts = [
                      ...selected,
                      if (controller.text.trim().isNotEmpty)
                        controller.text.trim(),
                    ];
                    Navigator.pop(context, parts.join(', '));
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save(Design design) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final media = ref.read(mediaServiceProvider);
      await media.saveToPhotos(design.afterUrl);
      if (mounted) setState(() => _saved = true);
      messenger.showSnackBar(
        const SnackBar(content: Text('Saved to Photos (album "Renest")')),
      );
      await media.maybeRequestReview();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not save: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _share(Design design) async {
    final media = ref.read(mediaServiceProvider);
    final path = await media.localCopy(design.afterUrl);
    await SharePlus.instance.share(
      ShareParams(files: [XFile(path)], text: shareText(design)),
    );
  }

  Future<void> _report(Design design) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Report this result'),
        children: [
          for (final r in [
            'Offensive or inappropriate',
            'Changed my room too much',
            'Poor quality',
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, r),
              child: Text(r),
            ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    final uid = await ref.read(authServiceProvider).ensureSignedIn();
    await submitReport(
      mode: ref.read(appModeProvider),
      uid: uid,
      designId: design.id,
      reason: reason,
    );
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Thanks. We review every report.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Your design')),
      body: FutureBuilder<Design>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const _GeneratingView();
          }
          if (snapshot.hasError) {
            // Failure retry reruns as-is: the user's choices were fine,
            // the generation wasn't. No refinement sheet.
            return _ErrorView(
              error: snapshot.error!,
              onRetry: () =>
                  setState(() => _future = _run(_currentRequest)),
            );
          }
          final design = snapshot.data!;
          final scheme = Theme.of(context).colorScheme;
          return Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  children: [
                    // Tap for fullscreen: the expand chip says so.
                    GestureDetector(
                      onTap: () => context.push('/viewer', extra: design),
                      child: Stack(
                        children: [
                          BeforeAfterSlider(
                            beforePath: design.beforeUrl,
                            afterPath: design.afterUrl,
                            hint: true,
                            sizeToImage: true,
                          ),
                          Positioned(
                            right: 10,
                            bottom: 10,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: const BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.fullscreen,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Center(
                      child: Text(
                        _saved
                            ? '${design.style.label} · '
                                '${design.roomType.label} · ✓ Saved'
                            : '${design.style.label} · '
                                '${design.roomType.label}',
                        style: TextStyle(
                          color: scheme.onSurfaceVariant,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    if (design.notes != null) ...[
                      const SizedBox(height: 20),
                      DesignNotesSection(notes: design.notes!),
                    ],
                    const SizedBox(height: 12),
                    Center(
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.onSurfaceVariant,
                        ),
                        onPressed: () => _report(design),
                        icon: const Icon(Icons.flag_outlined, size: 15),
                        label: const Text(
                          'Report this result',
                          style: TextStyle(fontSize: 13),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Pinned action bar: one primary, two labeled companions.
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ActionChip(
                        icon: Icons.tune,
                        label: _retriedOnce ? 'Adjust' : 'Adjust · free',
                        onTap: _regenerate,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            SizedBox(
                              height: 54,
                              child: FilledButton.icon(
                                onPressed: () => _share(design),
                                icon: const Icon(Icons.ios_share),
                                label: const Text('Share'),
                              ),
                            ),
                            if (!_saved)
                              Padding(
                                padding: const EdgeInsets.only(top: 6),
                                child: GestureDetector(
                                  onTap:
                                      _saving ? null : () => _save(design),
                                  child: Text(
                                    _saving ? 'Saving…' : 'Save to Photos',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _ActionChip(
                        icon: Icons.add_photo_alternate_outlined,
                        label: 'New room',
                        onTap: () => context.go('/'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Circular tonal icon with a small label: compact companion action.
class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        SizedBox(
          width: 54,
          height: 54,
          child: IconButton.filledTonal(
            style: IconButton.styleFrom(
              backgroundColor: scheme.surfaceContainerHighest,
              foregroundColor: scheme.primary,
            ),
            icon: Icon(icon, size: 22),
            onPressed: onTap,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _GeneratingView extends StatefulWidget {
  const _GeneratingView();

  @override
  State<_GeneratingView> createState() => _GeneratingViewState();
}

class _GeneratingViewState extends State<_GeneratingView> {
  static const _stages = [
    'Reading your room\'s layout…',
    'Mapping walls, windows and light…',
    'Choosing furniture and materials…',
    'Rendering your design…',
    'Almost there…',
  ];
  int _stage = 0;

  @override
  void initState() {
    super.initState();
    _tick();
  }

  Future<void> _tick() async {
    while (mounted && _stage < _stages.length - 1) {
      await Future<void>.delayed(const Duration(seconds: 4));
      if (mounted) setState(() => _stage++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: 72,
              height: 72,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const SizedBox(
                    width: 72,
                    height: 72,
                    child: CircularProgressIndicator(strokeWidth: 3),
                  ),
                  Icon(Icons.chair_outlined,
                      size: 30, color: scheme.primary),
                ],
              ),
            ),
            const SizedBox(height: 28),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: Text(
                _stages[_stage],
                key: ValueKey(_stage),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Your walls, windows and layout stay in place.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final outOfCredits = error is OutOfCreditsException;
    final message = switch (error) {
      OutOfCreditsException() => 'You\'re out of designs',
      GenerationFailedException(:final message) => message,
      _ => 'Generation failed. You were not charged a credit.',
    };
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              outOfCredits ? Icons.auto_awesome : Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            if (outOfCredits)
              FilledButton(
                onPressed: () => context.push('/paywall'),
                child: const Text('Get more designs'),
              )
            else
              OutlinedButton(
                onPressed: onRetry,
                child: const Text('Try again'),
              ),
          ],
        ),
      ),
    );
  }
}
