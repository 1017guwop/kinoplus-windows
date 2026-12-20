import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';

import '../models/models.dart';
import 'liquid_glass.dart';

/// Interaktivní obrazovka pro ořez, posun a přiblížení profilové fotky.
/// Vrací cestu k novému oříznutému PNG souboru (nebo null při zrušení).
class AvatarCropScreen extends StatefulWidget {
  final String sourcePath;

  const AvatarCropScreen({super.key, required this.sourcePath});

  static Future<String?> open(BuildContext context, String sourcePath) {
    return Navigator.of(context).push<String>(
      CupertinoPageRoute<String>(
        fullscreenDialog: true,
        builder: (_) => AvatarCropScreen(sourcePath: sourcePath),
      ),
    );
  }

  @override
  State<AvatarCropScreen> createState() => _AvatarCropScreenState();
}

class _AvatarCropScreenState extends State<AvatarCropScreen> {
  final GlobalKey _cropKey = GlobalKey();
  final TransformationController _transformCtrl = TransformationController();

  Size? _imageSize;
  bool _saving = false;
  static const double _cropBoxSize = 280.0;

  @override
  void initState() {
    super.initState();
    _loadImageDimensions();
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadImageDimensions() async {
    try {
      final bytes = await File(widget.sourcePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final img = frame.image;
      final size = Size(img.width.toDouble(), img.height.toDouble());
      img.dispose();
      codec.dispose();
      if (!mounted) return;
      setState(() => _imageSize = size);
      _resetTransform(size);
    } catch (_) {
      if (mounted) Navigator.of(context).pop(widget.sourcePath);
    }
  }

  void _resetTransform([Size? overrideSize]) {
    final s = overrideSize ?? _imageSize;
    if (s == null) return;
    final cover = _coverSize(s, _cropBoxSize);
    final dx = (_cropBoxSize - cover.width) * 0.5;
    final dy = (_cropBoxSize - cover.height) * 0.5;
    _transformCtrl.value = Matrix4.translationValues(dx, dy, 0.0);
  }

  Size _coverSize(Size src, double box) {
    if (src.width <= 0 || src.height <= 0) return Size(box, box);
    final srcRatio = src.width / src.height;
    if (srcRatio >= 1.0) {
      return Size(box * srcRatio, box);
    }
    return Size(box, box / srcRatio);
  }

  Future<void> _confirmCrop() async {
    if (_saving || _imageSize == null) return;
    AppHaptics.medium();
    setState(() => _saving = true);
    try {
      final boundary =
          _cropKey.currentContext?.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.of(context).pop(widget.sourcePath);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (byteData == null) {
        if (mounted) Navigator.of(context).pop(widget.sourcePath);
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final outPath =
          '${tempDir.path}/avatar_crop_${DateTime.now().millisecondsSinceEpoch}.png';
      await File(outPath).writeAsBytes(
        byteData.buffer.asUint8List(),
        flush: true,
      );
      if (mounted) Navigator.of(context).pop(outPath);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        Navigator.of(context).pop(widget.sourcePath);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final srcSize = _imageSize;
    final cover =
        srcSize != null ? _coverSize(srcSize, _cropBoxSize) : null;

    return CupertinoPageScaffold(
      backgroundColor: const Color(0xFF000000),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Center(
            child: srcSize == null || cover == null
                ? const CupertinoActivityIndicator(radius: 15)
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Posuňte a přibližte fotku',
                        style: TextStyle(
                          color: Color(0xFF9E9EA8),
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(height: 22),
                      Container(
                        width: _cropBoxSize + 6,
                        height: _cropBoxSize + 6,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          gradient: KinoLogoStyle.diagonalGradient,
                          borderRadius: BorderRadius.circular(56),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(53),
                          child: RepaintBoundary(
                            key: _cropKey,
                            child: Container(
                              width: _cropBoxSize,
                              height: _cropBoxSize,
                              color: const Color(0xFF0B0B0E),
                              child: InteractiveViewer(
                                transformationController: _transformCtrl,
                                constrained: false,
                                minScale: 1.0,
                                maxScale: 4.5,
                                boundaryMargin: const EdgeInsets.all(40),
                                child: SizedBox(
                                  width: cover.width,
                                  height: cover.height,
                                  child: Image.file(
                                    File(widget.sourcePath),
                                    fit: BoxFit.cover,
                                    filterQuality: FilterQuality.high,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 18),
                      GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          AppHaptics.selection();
                          _resetTransform();
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF16161C),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: const Color(0x22FFFFFF),
                              width: 0.7,
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                CupertinoIcons.refresh,
                                color: Colors.white70,
                                size: 15,
                              ),
                              SizedBox(width: 6),
                              Text(
                                'Resetovat výřez',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  decoration: TextDecoration.none,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
          // Horní lišta
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, mq.padding.top + 8, 16, 8),
              child: SizedBox(
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: () {
                          AppHaptics.light();
                          Navigator.of(context).pop();
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: const Color(0xFF1B1B22),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0x22FFFFFF),
                              width: 0.7,
                            ),
                          ),
                          alignment: Alignment.center,
                          child: const Icon(
                            CupertinoIcons.xmark,
                            color: Colors.white,
                            size: 17,
                          ),
                        ),
                      ),
                    ),
                    const Text(
                      'Upravit výřez',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        decoration: TextDecoration.none,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // Spodní tlačítko s gradientem KINO+
          Positioned(
            left: 16,
            right: 16,
            bottom: (mq.padding.bottom > 0 ? mq.padding.bottom : 16) + 10,
            child: LiquidGlassPressable(
              pressedScale: 0.97,
              onTap: _saving ? null : _confirmCrop,
              haptic: false,
              child: Container(
                height: 52,
                decoration: BoxDecoration(
                  gradient: KinoLogoStyle.gradient,
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: KinoLogoStyle.coral.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                alignment: Alignment.center,
                child: _saving
                    ? const CupertinoActivityIndicator(color: Colors.white)
                    : const Text(
                        'Použít fotku',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.2,
                          decoration: TextDecoration.none,
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}