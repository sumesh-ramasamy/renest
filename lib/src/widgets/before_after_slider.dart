import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Draggable before/after comparison: the money shot of the whole app.
/// Also the unit of shareable content for TikTok/Reels.
class BeforeAfterSlider extends StatefulWidget {
  const BeforeAfterSlider({
    super.key,
    required this.beforePath,
    required this.afterPath,
    this.hint = false,
    this.sizeToImage = false,
  });

  final String beforePath;
  final String afterPath;

  /// Plays a one-time handle wiggle so users discover the drag.
  final bool hint;

  /// Sizes the widget to the AFTER image's natural aspect ratio so the
  /// full design is always visible (no cover-cropping). Extreme aspect
  /// ratios are gently clamped so panoramas don't become hairlines.
  final bool sizeToImage;

  @override
  State<BeforeAfterSlider> createState() => _BeforeAfterSliderState();
}

class _BeforeAfterSliderState extends State<BeforeAfterSlider>
    with SingleTickerProviderStateMixin {
  double _position = 0.5;
  AnimationController? _hintController;
  double? _imageAspect;

  ImageProvider _providerFor(String path) {
    if (path.startsWith('http')) return CachedNetworkImageProvider(path);
    if (path.startsWith('assets/')) return AssetImage(path);
    return FileImage(File(path));
  }

  void _resolveAspect() {
    final stream =
        _providerFor(widget.afterPath).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      if (mounted) {
        setState(() {
          _imageAspect =
              (info.image.width / info.image.height).clamp(0.55, 2.4);
        });
      }
      stream.removeListener(listener);
      info.dispose();
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  @override
  void initState() {
    super.initState();
    if (widget.sizeToImage) _resolveAspect();
    if (widget.hint) {
      final controller = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 1400),
      );
      final curve =
          CurvedAnimation(parent: controller, curve: Curves.easeInOut);
      final tween = TweenSequence<double>([
        TweenSequenceItem(tween: Tween(begin: 0.5, end: 0.28), weight: 1),
        TweenSequenceItem(tween: Tween(begin: 0.28, end: 0.72), weight: 2),
        TweenSequenceItem(tween: Tween(begin: 0.72, end: 0.5), weight: 1),
      ]).animate(curve);
      tween.addListener(() => setState(() => _position = tween.value));
      controller.forward();
      _hintController = controller;
    }
  }

  @override
  void dispose() {
    _hintController?.dispose();
    super.dispose();
  }

  Widget _image(String path) {
    final Widget img;
    if (path.startsWith('http')) {
      img = CachedNetworkImage(imageUrl: path, fit: BoxFit.cover);
    } else if (path.startsWith('assets/')) {
      img = Image.asset(path, fit: BoxFit.cover);
    } else {
      img = Image.file(File(path), fit: BoxFit.cover);
    }
    return SizedBox.expand(child: img);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.sizeToImage) {
      return AspectRatio(
        aspectRatio: _imageAspect ?? 4 / 3,
        child: _slider(scheme),
      );
    }
    return _slider(scheme);
  }

  Widget _slider(ColorScheme scheme) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          return GestureDetector(
            onHorizontalDragStart: (_) => _hintController?.stop(),
            onHorizontalDragUpdate: (details) => setState(() {
              _hintController?.stop();
              _position = (details.localPosition.dx / width).clamp(0.05, 0.95);
            }),
            child: Stack(
              fit: StackFit.expand,
              children: [
                _image(widget.afterPath),
                ClipRect(
                  clipper: _LeftClipper(_position),
                  child: _image(widget.beforePath),
                ),
                Positioned(
                  left: width * _position - 1,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2, color: Colors.white),
                ),
                Positioned(
                  left: width * _position - 18,
                  top: constraints.maxHeight / 2 - 18,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(blurRadius: 8, color: Colors.black38),
                      ],
                    ),
                    child: const Icon(
                      Icons.unfold_more,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  top: 12,
                  child: _label(context, 'Before'),
                ),
                Positioned(
                  right: 12,
                  top: 12,
                  child: _label(context, 'After'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _label(BuildContext context, String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.black54,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      );
}

class _LeftClipper extends CustomClipper<Rect> {
  _LeftClipper(this.fraction);
  final double fraction;

  @override
  Rect getClip(Size size) =>
      Rect.fromLTRB(0, 0, size.width * fraction, size.height);

  @override
  bool shouldReclip(_LeftClipper oldClipper) =>
      oldClipper.fraction != fraction;
}
