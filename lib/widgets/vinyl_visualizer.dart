import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/material.dart';

class VinylVisualizer extends StatefulWidget {
  final bool isPlaying;
  final bool isLossless;
  final Uint8List? albumArt;
  final double size;

  const VinylVisualizer({
    super.key,
    required this.isPlaying,
    required this.isLossless,
    this.albumArt,
    this.size = 280,
  });

  @override
  State<VinylVisualizer> createState() => _VinylVisualizerState();
}

class _VinylVisualizerState extends State<VinylVisualizer>
    with TickerProviderStateMixin {
  late final AnimationController _spinController;
  late final AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _spinController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    );
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    if (widget.isPlaying) {
      _spinController.repeat();
      _waveController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant VinylVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isPlaying && !oldWidget.isPlaying) {
      _spinController.repeat();
      _waveController.repeat();
    } else if (!widget.isPlaying && oldWidget.isPlaying) {
      _spinController.stop();
      _waveController.stop();
    }
  }

  @override
  void dispose() {
    _spinController.dispose();
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final discSize = widget.size * 0.62;
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          AnimatedBuilder(
            animation: _waveController,
            builder: (context, _) {
              return CustomPaint(
                size: Size(widget.size, widget.size),
                painter: _HarmonicRibbonPainter(
                  phase: _waveController.value * math.pi * 2,
                  active: widget.isPlaying,
                  lossless: widget.isLossless,
                ),
              );
            },
          ),
          RotationTransition(
            turns: _spinController,
            child: Container(
              width: discSize,
              height: discSize,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [
                    Color(0xFF282D42),
                    Color(0xFF0E1019),
                    Color(0xFF1D2235),
                    Color(0xFF0A0C14),
                  ],
                  stops: [0.0, 0.35, 0.68, 1.0],
                ),
                boxShadow: [
                  BoxShadow(
                    color: (widget.isLossless
                            ? const Color(0xFF38E8FF)
                            : const Color(0xFFFF6B57))
                        .withValues(alpha: widget.isPlaying ? 0.30 : 0.14),
                    blurRadius: 36,
                    spreadRadius: 4,
                  ),
                ],
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.14),
                  width: 1.5,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Grooves
                  for (final factor in [0.88, 0.78, 0.68, 0.58])
                    Container(
                      width: discSize * factor,
                      height: discSize * factor,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.055),
                          width: 1,
                        ),
                      ),
                    ),
                  // Center artwork label
                  ClipOval(
                    child: SizedBox(
                      width: discSize * 0.48,
                      height: discSize * 0.48,
                      child: widget.albumArt != null && widget.albumArt!.isNotEmpty
                          ? Image.memory(
                              widget.albumArt!,
                              fit: BoxFit.cover,
                              cacheWidth: 320,
                              cacheHeight: 320,
                            )
                          : Image.asset(
                              'assets/app_emblem.jpg',
                              fit: BoxFit.cover,
                              cacheWidth: 320,
                              cacheHeight: 320,
                            ),
                    ),
                  ),
                  // Spindle hole
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF0B0D17),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.35),
                        width: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HarmonicRibbonPainter extends CustomPainter {
  final double phase;
  final bool active;
  final bool lossless;

  _HarmonicRibbonPainter({
    required this.phase,
    required this.active,
    required this.lossless,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final baseRadius = size.width * 0.36;
    final colors = lossless
        ? [
            const Color(0xFF38E8FF),
            const Color(0xFF7B61FF),
            const Color(0xFF2EC4B6),
          ]
        : [
            const Color(0xFFFF6B57),
            const Color(0xFFFFB347),
            const Color(0xFF38E8FF),
          ];

    for (var ring = 0; ring < 3; ring++) {
      final path = Path();
      final amp = active ? (8.0 + ring * 3.5) : (3.0 + ring * 1.5);
      final radius = baseRadius + ring * 14.0;
      const steps = 96;
      final lobes = 6 + ring * 2;
      final dir = ring.isEven ? 1.0 : -1.0;

      for (var i = 0; i <= steps; i++) {
        final theta = (i / steps) * math.pi * 2;
        final wave = math.sin(theta * lobes + phase * dir + ring * 0.9) * amp;
        final r = radius + wave;
        final x = center.dx + r * math.cos(theta);
        final y = center.dy + r * math.sin(theta);
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
      }
      path.close();

      final paint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = active ? 2.1 : 1.2
        ..color = colors[ring].withValues(alpha: active ? 0.58 - ring * 0.14 : 0.24 - ring * 0.05);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HarmonicRibbonPainter oldDelegate) {
    return oldDelegate.phase != phase ||
        oldDelegate.active != active ||
        oldDelegate.lossless != lossless;
  }
}
