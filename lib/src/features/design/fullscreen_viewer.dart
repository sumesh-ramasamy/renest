import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/design.dart';
import '../../widgets/before_after_slider.dart';

enum _ViewMode { before, compare, after }

/// Immersive viewer: black canvas, the design at maximum size.
/// Compare mode keeps the live drag; Before/After show each image
/// completely clean: no divider, no handle.
class FullscreenViewerScreen extends StatefulWidget {
  const FullscreenViewerScreen({super.key, required this.design});
  final Design design;

  @override
  State<FullscreenViewerScreen> createState() =>
      _FullscreenViewerScreenState();
}

class _FullscreenViewerScreenState extends State<FullscreenViewerScreen> {
  _ViewMode _mode = _ViewMode.compare;

  @override
  void initState() {
    super.initState();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  Widget _cleanImage(String path) {
    final Widget image;
    if (path.startsWith('http')) {
      image = CachedNetworkImage(imageUrl: path, fit: BoxFit.contain);
    } else if (path.startsWith('assets/')) {
      image = Image.asset(path, fit: BoxFit.contain);
    } else {
      image = Image.file(File(path), fit: BoxFit.contain);
    }
    // Pinch-zoom works in the clean single-image modes, where it
    // doesn't fight the compare drag gesture.
    return InteractiveViewer(maxScale: 5, child: image);
  }

  @override
  Widget build(BuildContext context) {
    final design = widget.design;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Center(
            child: switch (_mode) {
              _ViewMode.before => _cleanImage(design.beforeUrl),
              _ViewMode.after => _cleanImage(design.afterUrl),
              _ViewMode.compare => Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: BeforeAfterSlider(
                    beforePath: design.beforeUrl,
                    afterPath: design.afterUrl,
                    sizeToImage: true,
                  ),
                ),
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: IconButton.filledTonal(
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white24,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _modeButton('Before', _ViewMode.before),
                      _modeButton('Compare', _ViewMode.compare),
                      _modeButton('After', _ViewMode.after),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modeButton(String label, _ViewMode mode) {
    final selected = _mode == mode;
    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        setState(() => _mode = mode);
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? Colors.black : Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
