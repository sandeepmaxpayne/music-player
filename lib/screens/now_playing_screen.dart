import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/audio_bridge.dart';
import '../widgets/artwork_tile.dart';
import '../widgets/vinyl_visualizer.dart';

class NowPlayingScreen extends StatefulWidget {
  final AudioTrack initialTrack;
  final List<AudioTrack> queue;
  final Set<String> favorites;
  final ValueChanged<String> onToggleFavorite;
  final PlayerSnapshot initialSnapshot;
  final Stream<PlayerSnapshot> stateStream;

  const NowPlayingScreen({
    super.key,
    required this.initialTrack,
    required this.queue,
    required this.favorites,
    required this.onToggleFavorite,
    required this.initialSnapshot,
    required this.stateStream,
  });

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  late PlayerSnapshot _snap;
  late StreamSubscription<PlayerSnapshot> _sub;
  Uint8List? _albumArt;
  String? _loadedArtTrackId;
  bool _isDragging = false;
  double _dragMs = 0;
  Timer? _sleepTimer;
  int? _sleepMinutes;

  @override
  void initState() {
    super.initState();
    _snap = widget.initialSnapshot;
    _loadArt(_currentTrack);
    _sub = widget.stateStream.listen((s) {
      if (!mounted) return;
      final prevId = _currentTrack.id;
      setState(() => _snap = s);
      if (_currentTrack.id != prevId) {
        _loadArt(_currentTrack);
      }
    });
  }

  AudioTrack get _currentTrack {
    if (_snap.currentId.isNotEmpty) {
      for (final t in widget.queue) {
        if (t.id == _snap.currentId) return t;
      }
    }
    if (_snap.currentIndex >= 0 && _snap.currentIndex < widget.queue.length) {
      return widget.queue[_snap.currentIndex];
    }
    return widget.initialTrack;
  }

  Future<void> _loadArt(AudioTrack track) async {
    if (_loadedArtTrackId == track.id) return;
    _loadedArtTrackId = track.id;
    final bytes = await AudioBridge.instance.getAlbumArt(track);
    if (mounted && _loadedArtTrackId == track.id) {
      setState(() => _albumArt = bytes);
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    _sleepTimer?.cancel();
    super.dispose();
  }

  String _fmt(int ms) {
    if (ms <= 0) return '0:00';
    final s = ms ~/ 1000;
    final m = s ~/ 60;
    final r = s % 60;
    return '$m:${r.toString().padLeft(2, '0')}';
  }

  void _cycleRepeat() {
    final next = (_snap.repeatMode + 1) % 3;
    AudioBridge.instance.setRepeatMode(next);
  }

  void _openSpeedSheet() {
    const speeds = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141828),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Playback Speed',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: speeds.map((sp) {
                final selected = (_snap.speed - sp).abs() < 0.05;
                return ChoiceChip(
                  label: Text('${sp}x'),
                  selected: selected,
                  onSelected: (_) {
                    AudioBridge.instance.setSpeed(sp);
                    Navigator.pop(ctx);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _openSleepSheet() {
    const options = [null, 15, 30, 45, 60];
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141828),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sleep Timer',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
            ),
            const SizedBox(height: 12),
            ...options.map((mins) {
              final label = mins == null ? 'Off' : 'Stop playback after $mins minutes';
              final selected = _sleepMinutes == mins;
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  selected ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                  color: selected ? const Color(0xFF38E8FF) : Colors.white54,
                ),
                title: Text(label, style: const TextStyle(color: Colors.white, fontSize: 16)),
                trailing: selected ? const Icon(Icons.check_rounded, color: Color(0xFF38E8FF)) : null,
                onTap: () {
                  _sleepTimer?.cancel();
                  setState(() => _sleepMinutes = mins);
                  if (mins != null) {
                    _sleepTimer = Timer(Duration(minutes: mins), () {
                      AudioBridge.instance.pause();
                      if (mounted) setState(() => _sleepMinutes = null);
                    });
                  }
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  void _openQueueSheet() {
    final activeId = _currentTrack.id;
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF141828),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        maxChildSize: 0.9,
        minChildSize: 0.35,
        builder: (_, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 10),
              child: Row(
                children: [
                  const Text(
                    'Up Next Queue',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                  const Spacer(),
                  Text(
                    '${widget.queue.length} tracks',
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount: widget.queue.length,
                itemBuilder: (_, idx) {
                  final t = widget.queue[idx];
                  final isCurrent = t.id == activeId;
                  return ListTile(
                    leading: ArtworkTile(track: t, size: 42, borderRadius: 10),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: isCurrent ? const Color(0xFFFF6B57) : Colors.white,
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                      ),
                    ),
                    subtitle: Text(
                      '${t.artist} • ${t.format}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.55)),
                    ),
                    trailing: isCurrent
                        ? const Icon(Icons.graphic_eq_rounded, color: Color(0xFFFF6B57))
                        : Text(
                            t.formattedDuration,
                            style: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
                          ),
                    onTap: () {
                      AudioBridge.instance.setQueueAndPlay(
                        queue: widget.queue,
                        startIndex: idx,
                      );
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = _currentTrack;
    final accent = track.isLossless ? const Color(0xFF38E8FF) : const Color(0xFFFF6B57);
    final totalMs = (_snap.durationMs > 0 ? _snap.durationMs : track.durationMs).toDouble();
    final posMs = _isDragging ? _dragMs : _snap.positionMs.toDouble().clamp(0.0, totalMs > 0 ? totalMs : 1.0);
    final isFav = widget.favorites.contains(track.id);

    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              accent.withValues(alpha: 0.22),
              const Color(0xFF0E1220),
              const Color(0xFF0B0D17),
            ],
            stops: const [0.0, 0.42, 1.0],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 22),
            child: Column(
              children: [
                // Top bar
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32, color: Colors.white),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          Text(
                            'NOW PLAYING',
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 2.0,
                              fontWeight: FontWeight.w700,
                              color: Colors.white.withValues(alpha: 0.6),
                            ),
                          ),
                          Text(
                            track.folder,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5, color: Colors.white70),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: _openQueueSheet,
                      icon: const Icon(Icons.queue_music_rounded, color: Colors.white),
                    ),
                  ],
                ),
                const Spacer(flex: 1),
                // Signature Vinyl Visualizer
                VinylVisualizer(
                  isPlaying: _snap.isPlaying,
                  isLossless: track.isLossless,
                  albumArt: _albumArt,
                  size: (MediaQuery.of(context).size.width * 0.76).clamp(220.0, 310.0),
                ),
                const SizedBox(height: 18),
                // Audiophile Format Badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: accent.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    track.isLossless
                        ? 'WAV • LOSSLESS${track.formattedSize.isNotEmpty ? ' • ${track.formattedSize}' : ''}'
                        : 'MP3 • LOCAL AUDIO${track.formattedSize.isNotEmpty ? ' • ${track.formattedSize}' : ''}',
                    style: TextStyle(
                      color: accent,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                    ),
                  ),
                ),
                const Spacer(flex: 1),
                // Track Title + Favorite
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 25,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            '${track.artist}  •  ${track.album}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              color: Colors.white.withValues(alpha: 0.68),
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () {
                        widget.onToggleFavorite(track.id);
                        setState(() {});
                      },
                      icon: Icon(
                        isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: isFav ? const Color(0xFFFF6B57) : Colors.white60,
                        size: 28,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                // Seek bar
                SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 4,
                    activeTrackColor: accent,
                    inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
                    thumbColor: accent,
                    thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                    overlayColor: accent.withValues(alpha: 0.2),
                  ),
                  child: Slider(
                    value: posMs,
                    min: 0,
                    max: totalMs > 0 ? totalMs : 1,
                    onChangeStart: (v) => setState(() {
                      _isDragging = true;
                      _dragMs = v;
                    }),
                    onChanged: (v) => setState(() => _dragMs = v),
                    onChangeEnd: (v) {
                      setState(() => _isDragging = false);
                      AudioBridge.instance.seekTo(v.round());
                    },
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(_fmt(posMs.round()), style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12.5)),
                      Text(_fmt(totalMs.round()), style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 12.5)),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                // Main Transport Controls
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      onPressed: () => AudioBridge.instance.setShuffle(!_snap.shuffle),
                      icon: Icon(
                        Icons.shuffle_rounded,
                        color: _snap.shuffle ? accent : Colors.white54,
                        size: 24,
                      ),
                    ),
                    IconButton(
                      onPressed: () => AudioBridge.instance.previous(),
                      icon: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 38),
                    ),
                    Container(
                      width: 74,
                      height: 74,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: track.isLossless
                              ? [const Color(0xFF38E8FF), const Color(0xFF2EC4B6)]
                              : [const Color(0xFFFF6B57), const Color(0xFFFFB347)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.42),
                            blurRadius: 24,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: IconButton(
                        onPressed: () => AudioBridge.instance.togglePlayPause(),
                        icon: Icon(
                          _snap.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: const Color(0xFF0B0D17),
                          size: 42,
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: () => AudioBridge.instance.next(),
                      icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 38),
                    ),
                    IconButton(
                      onPressed: _cycleRepeat,
                      icon: Icon(
                        _snap.repeatMode == 2 ? Icons.repeat_one_rounded : Icons.repeat_rounded,
                        color: _snap.repeatMode > 0 ? accent : Colors.white54,
                        size: 24,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Quick tools row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _QuickPill(
                      icon: Icons.speed_rounded,
                      label: '${_snap.speed}x',
                      active: (_snap.speed - 1.0).abs() > 0.05,
                      accent: accent,
                      onTap: _openSpeedSheet,
                    ),
                    _QuickPill(
                      icon: Icons.bedtime_outlined,
                      label: _sleepMinutes != null ? '${_sleepMinutes}m' : 'Timer',
                      active: _sleepMinutes != null,
                      accent: accent,
                      onTap: _openSleepSheet,
                    ),
                    _QuickPill(
                      icon: Icons.info_outline_rounded,
                      label: 'Details',
                      active: false,
                      accent: accent,
                      onTap: () => _showTrackInfo(track),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTrackInfo(AudioTrack track) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141828),
        title: const Text('Track Info', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _infoRow('Title', track.title),
            _infoRow('Artist', track.artist),
            _infoRow('Album', track.album),
            _infoRow('Format', track.isLossless ? 'WAV (Lossless)' : 'MP3'),
            _infoRow('Duration', track.formattedDuration),
            if (track.formattedSize.isNotEmpty) _infoRow('File Size', track.formattedSize),
            _infoRow('Folder', track.folder),
            _infoRow('Source', track.isImported ? 'Imported via File Picker' : 'Device MediaStore'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _infoRow(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 82,
              child: Text(k, style: TextStyle(color: Colors.white.withValues(alpha: 0.55), fontSize: 13.5)),
            ),
            Expanded(
              child: Text(v, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

class _QuickPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final Color accent;
  final VoidCallback onTap;

  const _QuickPill({
    required this.icon,
    required this.label,
    required this.active,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? accent.withValues(alpha: 0.16) : Colors.white.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? accent.withValues(alpha: 0.5) : Colors.white.withValues(alpha: 0.10),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: active ? accent : Colors.white70),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: active ? accent : Colors.white70,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
