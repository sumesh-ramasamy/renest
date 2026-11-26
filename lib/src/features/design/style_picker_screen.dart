import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../models/design.dart';

class StylePickerScreen extends StatefulWidget {
  const StylePickerScreen({super.key, required this.photoPath});
  final String photoPath;

  @override
  State<StylePickerScreen> createState() => _StylePickerScreenState();
}

class _StylePickerScreenState extends State<StylePickerScreen> {
  RoomType _roomType = RoomType.livingRoom;
  DesignStyle _style = DesignStyle.scandinavian;
  LayoutFidelity _fidelity = LayoutFidelity.redesign;
  final _promptController = TextEditingController();

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  void _generate() {
    HapticFeedback.lightImpact();
    context.push(
      '/result',
      extra: DesignRequest(
        photo: File(widget.photoPath),
        roomType: _roomType,
        style: _style,
        fidelity: _fidelity,
        customPrompt: _promptController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Design your space')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 120),
        children: [
          // The user's photo stays visible: this flow is about THEIR room.
          ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Image.file(
              File(widget.photoPath),
              height: 160,
              width: double.infinity,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 20),

          Text('Which room is this?',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final room in RoomType.values)
                ChoiceChip(
                  label: Text(room.label),
                  selected: _roomType == room,
                  onSelected: (_) => setState(() => _roomType = room),
                ),
            ],
          ),
          const SizedBox(height: 24),

          Text('Pick a style', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 10),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              for (final style in DesignStyle.values)
                _StyleCard(
                  style: style,
                  selected: _style == style,
                  onTap: () => setState(() => _style = style),
                ),
            ],
          ),
          const SizedBox(height: 24),

          Text('How much should change?',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Walls, windows and camera angle are always preserved.',
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 10),
          SegmentedButton<LayoutFidelity>(
            segments: [
              for (final f in LayoutFidelity.values)
                ButtonSegment(value: f, label: Text(f.label)),
            ],
            selected: {_fidelity},
            onSelectionChanged: (s) => setState(() => _fidelity = s.first),
          ),
          const SizedBox(height: 8),
          Text(
            _fidelity.blurb,
            style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
          ),
          const SizedBox(height: 20),

          TextField(
            controller: _promptController,
            // Keeps the field visible above the keyboard AND the sticky
            // generate button when focused.
            scrollPadding: const EdgeInsets.only(bottom: 180),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              labelText: 'Anything specific? (optional)',
              hintText: 'e.g. add plants, keep my blue sofa',
            ),
          ),
        ],
      ),
      bottomSheet: Container(
        color: scheme.surface,
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _generate,
            icon: const Icon(Icons.auto_awesome),
            label: Text('Generate ${_style.label} design'),
          ),
        ),
      ),
    );
  }
}

class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.style,
    required this.selected,
    required this.onTap,
  });

  final DesignStyle style;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? scheme.primary : scheme.outlineVariant,
            width: selected ? 2.5 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset('assets/styles/${style.name}.jpg',
                  fit: BoxFit.cover),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(10, 16, 10, 8),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                  child: Text(
                    style.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
              if (selected)
                Positioned(
                  top: 8,
                  right: 8,
                  child: Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.check,
                        size: 14, color: scheme.onPrimary),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
