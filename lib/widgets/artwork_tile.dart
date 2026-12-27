import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/audio_bridge.dart';

class ArtworkTile extends StatefulWidget {
  final AudioTrack track;
  final double size;
  final double borderRadius;

  const ArtworkTile({
    super.key,
    required this.track,
    this.size = 52,
    this.borderRadius = 14,
  });

  @override
  State<ArtworkTile> createState() => _ArtworkTileState();
}

class _ArtworkTileState extends State<ArtworkTile> {
  Future<Uint8List?>? _artFuture;

  @override
  void initState() {
    super.initState();
    _artFuture = AudioBridge.instance.getAlbumArt(widget.track);
  }

  @override
  void didUpdateWidget(covariant ArtworkTile oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.track.id != widget.track.id) {
      _artFuture = AudioBridge.instance.getAlbumArt(widget.track);
    }
  }

  List<Color> _paletteFor(String seed) {
    const palettes = [
      [Color(0xFFFF6B57), Color(0xFF4C2A6A)],
      [Color(0xFF38E8FF), Color(0xFF163A63)],
      [Color(0xFFFFB347), Color(0xFF6B2D3C)],
      [Color(0xFF7B61FF), Color(0xFF162447)],
      [Color(0xFF2EC4B6), Color(0xFF0E3B43)],
      [Color(0xFFFF5E8E), Color(0xFF2B1E4A)],
    ];
    final hash = seed.codeUnits.fold<int>(0, (a, b) => a * 31 + b).abs();
    return palettes[hash % palettes.length];
  }

  @override
  Widget build(BuildContext context) {
    final colors = _paletteFor(widget.track.album + widget.track.title);
    final decodePx = (widget.size * MediaQuery.devicePixelRatioOf(context))
        .round()
        .clamp(64, 320);

    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.borderRadius),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: FutureBuilder<Uint8List?>(
          future: _artFuture,
          builder: (context, snapshot) {
            final bytes = snapshot.data;
            if (bytes != null && bytes.isNotEmpty) {
              return Image.memory(
                bytes,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                cacheWidth: decodePx,
                cacheHeight: decodePx,
                errorBuilder: (_, __, ___) => _fallback(colors),
              );
            }
            return _fallback(colors);
          },
        ),
      ),
    );
  }

  Widget _fallback(List<Color> colors) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: colors,
        ),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: widget.size * 0.66,
            height: widget.size * 0.66,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withValues(alpha: 0.32),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
                width: 1,
              ),
            ),
          ),
          Icon(
            widget.track.isLossless ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
            color: Colors.white.withValues(alpha: 0.92),
            size: widget.size * 0.38,
          ),
        ],
      ),
    );
  }
}
