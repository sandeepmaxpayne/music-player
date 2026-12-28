import 'dart:async';
import 'package:flutter/material.dart';
import '../models/track.dart';
import '../services/audio_bridge.dart';
import '../widgets/artwork_tile.dart';
import '../widgets/mini_player.dart';
import 'now_playing_screen.dart';
import 'privacy_policy_screen.dart';

enum _SortOption { title, recent, duration, format }

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _searchCtrl = TextEditingController();
  bool _loading = true;
  bool _hasPermission = false;
  List<AudioTrack> _allTracks = [];
  List<AudioTrack> _activeQueue = [];
  Set<String> _favorites = {};
  PlayerSnapshot _snapshot = const PlayerSnapshot();
  StreamSubscription<PlayerSnapshot>? _stateSub;

  int _selectedTab = 0; // 0: Tracks, 1: Folders, 2: Artists, 3: Favorites
  String _formatFilter = 'ALL'; // ALL, MP3, WAV
  _SortOption _sort = _SortOption.title;
  String? _selectedGroup; // active folder/artist drill-down

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    _stateSub = AudioBridge.instance.stateStream.listen((snap) {
      if (mounted) setState(() => _snapshot = snap);
    });
    final favs = await AudioBridge.instance.getFavorites();
    final perm = await AudioBridge.instance.checkPermission();
    final imported = await AudioBridge.instance.getImportedTracks();
    List<AudioTrack> scanned = [];
    if (perm) {
      scanned = await AudioBridge.instance.scanAudio();
    }
    if (!mounted) return;
    setState(() {
      _favorites = favs;
      _hasPermission = perm;
      _allTracks = _mergeTracks(scanned, imported);
      _activeQueue = List.from(_allTracks);
      _loading = false;
    });
  }

  List<AudioTrack> _mergeTracks(List<AudioTrack> scanned, List<AudioTrack> imported) {
    final map = <String, AudioTrack>{};
    for (final t in scanned) {
      map[t.uri] = t;
    }
    for (final t in imported) {
      map.putIfAbsent(t.uri, () => t);
    }
    return map.values.toList();
  }

  Future<void> _requestAndScan() async {
    setState(() => _loading = true);
    final granted = await AudioBridge.instance.requestPermission();
    final scanned = granted ? await AudioBridge.instance.scanAudio() : <AudioTrack>[];
    final imported = await AudioBridge.instance.getImportedTracks();
    if (!mounted) return;
    setState(() {
      _hasPermission = granted;
      _allTracks = _mergeTracks(scanned, imported);
      if (_activeQueue.isEmpty) _activeQueue = List.from(_allTracks);
      _loading = false;
    });
  }

  Future<void> _addFiles() async {
    final picked = await AudioBridge.instance.pickAudioFiles();
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _allTracks = _mergeTracks(_allTracks, picked);
      if (_activeQueue.isEmpty) _activeQueue = List.from(_allTracks);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Added ${picked.length} track(s) to your library')),
    );
  }

  Future<void> _addFolder() async {
    final picked = await AudioBridge.instance.pickFolder();
    if (picked.isEmpty || !mounted) return;
    setState(() {
      _allTracks = _mergeTracks(_allTracks, picked);
      if (_activeQueue.isEmpty) _activeQueue = List.from(_allTracks);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Imported ${picked.length} MP3/WAV track(s)')),
    );
  }

  void _toggleFavorite(String id) {
    final updated = Set<String>.from(_favorites);
    if (updated.contains(id)) {
      updated.remove(id);
    } else {
      updated.add(id);
    }
    setState(() => _favorites = updated);
    AudioBridge.instance.setFavorites(updated);
  }

  List<AudioTrack> get _filteredTracks {
    final q = _searchCtrl.text.trim().toLowerCase();
    var list = _allTracks.where((t) {
      if (_formatFilter != 'ALL' && t.format != _formatFilter) return false;
      if (_selectedTab == 3 && !_favorites.contains(t.id)) return false;
      if (_selectedTab == 1 && _selectedGroup != null && t.folder != _selectedGroup) return false;
      if (_selectedTab == 2 && _selectedGroup != null && t.artist != _selectedGroup) return false;
      if (q.isNotEmpty) {
        return t.title.toLowerCase().contains(q) ||
            t.artist.toLowerCase().contains(q) ||
            t.album.toLowerCase().contains(q) ||
            t.folder.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    switch (_sort) {
      case _SortOption.title:
        list.sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        break;
      case _SortOption.recent:
        list.sort((a, b) => b.dateAdded.compareTo(a.dateAdded));
        break;
      case _SortOption.duration:
        list.sort((a, b) => b.durationMs.compareTo(a.durationMs));
        break;
      case _SortOption.format:
        list.sort((a, b) => b.format.compareTo(a.format));
        break;
    }
    return list;
  }

  AudioTrack? get _currentTrack {
    if (_snapshot.currentId.isNotEmpty) {
      for (final t in _activeQueue) {
        if (t.id == _snapshot.currentId) return t;
      }
      for (final t in _allTracks) {
        if (t.id == _snapshot.currentId) return t;
      }
    }
    if (_snapshot.currentIndex >= 0 && _snapshot.currentIndex < _activeQueue.length) {
      return _activeQueue[_snapshot.currentIndex];
    }
    return null;
  }

  Future<void> _playList(List<AudioTrack> list, int index, {bool shuffle = false}) async {
    if (list.isEmpty) return;
    setState(() => _activeQueue = List.from(list));
    await AudioBridge.instance.setShuffle(shuffle);
    await AudioBridge.instance.setQueueAndPlay(queue: list, startIndex: index);
  }

  void _openNowPlaying(AudioTrack track) {
    final queue = _activeQueue.isNotEmpty ? _activeQueue : _allTracks;
    Navigator.of(context).push(
      PageRouteBuilder(
        pageBuilder: (_, __, ___) => NowPlayingScreen(
          initialTrack: track,
          queue: queue,
          favorites: _favorites,
          onToggleFavorite: _toggleFavorite,
          initialSnapshot: _snapshot,
          stateStream: AudioBridge.instance.stateStream,
        ),
        transitionsBuilder: (_, anim, __, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(0, 1), end: Offset.zero)
              .animate(CurvedAnimation(parent: anim, curve: Curves.easeOutCubic)),
          child: child,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _stateSub?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = _currentTrack;
    final filtered = _filteredTracks;
    final mp3Count = _allTracks.where((t) => t.format == 'MP3').length;
    final wavCount = _allTracks.where((t) => t.format == 'WAV').length;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            CustomScrollView(
              slivers: [
                // Hero Studio Header
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Container(
                      height: 156,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            'assets/hero_banner.jpg',
                            fit: BoxFit.cover,
                            cacheWidth: 1024,
                            cacheHeight: 500,
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                                colors: [
                                  const Color(0xFF0B0D17).withValues(alpha: 0.92),
                                  const Color(0xFF0B0D17).withValues(alpha: 0.48),
                                  Colors.transparent,
                                ],
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF38E8FF).withValues(alpha: 0.18),
                                        borderRadius: BorderRadius.circular(20),
                                        border: Border.all(color: const Color(0xFF38E8FF).withValues(alpha: 0.4)),
                                      ),
                                      child: const Text(
                                        'OFFLINE • AD-FREE',
                                        style: TextStyle(
                                          color: Color(0xFF38E8FF),
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    PopupMenuButton<String>(
                                      color: const Color(0xFF141828),
                                      icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
                                      onSelected: (v) {
                                        if (v == 'scan') _requestAndScan();
                                        if (v == 'files') _addFiles();
                                        if (v == 'folder') _addFolder();
                                        if (v == 'about') _showAboutDialog();
                                      },
                                      itemBuilder: (_) => const [
                                        PopupMenuItem(value: 'scan', child: Text('Scan Device Audio')),
                                        PopupMenuItem(value: 'files', child: Text('Add MP3 / WAV Files')),
                                        PopupMenuItem(value: 'folder', child: Text('Add Music Folder')),
                                        PopupMenuDivider(),
                                        PopupMenuItem(value: 'about', child: Text('About & Privacy')),
                                      ],
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'My Music Player',
                                      style: TextStyle(
                                        fontSize: 28,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                        letterSpacing: 0.3,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${_allTracks.length} local tracks  •  $mp3Count MP3  •  $wavCount WAV',
                                      style: TextStyle(
                                        color: Colors.white.withValues(alpha: 0.78),
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Search bar + Sort
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            style: const TextStyle(color: Colors.white),
                            decoration: InputDecoration(
                              hintText: 'Search title, artist, album, folder...',
                              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.45)),
                              prefixIcon: const Icon(Icons.search_rounded, color: Colors.white54),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.close_rounded, color: Colors.white54),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: const Color(0xFF141828),
                              contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(16),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        PopupMenuButton<_SortOption>(
                          color: const Color(0xFF141828),
                          onSelected: (opt) => setState(() => _sort = opt),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFF141828),
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
                            ),
                            child: const Icon(Icons.sort_rounded, color: Colors.white70),
                          ),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: _SortOption.title, child: Text('Sort: Title A–Z')),
                            PopupMenuItem(value: _SortOption.recent, child: Text('Sort: Recently Added')),
                            PopupMenuItem(value: _SortOption.duration, child: Text('Sort: Duration')),
                            PopupMenuItem(value: _SortOption.format, child: Text('Sort: WAV First')),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // Library Tabs + Format Filter Chips
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            _tabChip(0, 'Tracks', Icons.audiotrack_rounded),
                            _tabChip(1, 'Folders', Icons.folder_rounded),
                            _tabChip(2, 'Artists', Icons.person_rounded),
                            _tabChip(3, 'Favorites', Icons.favorite_rounded),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            _formatPill('ALL', 'All Audio'),
                            const SizedBox(width: 8),
                            _formatPill('MP3', 'MP3'),
                            const SizedBox(width: 8),
                            _formatPill('WAV', 'WAV Lossless'),
                            const Spacer(),
                            if (filtered.isNotEmpty)
                              TextButton.icon(
                                onPressed: () => _playList(filtered, 0, shuffle: true),
                                icon: const Icon(Icons.shuffle_rounded, size: 18, color: Color(0xFFFFB347)),
                                label: const Text(
                                  'Shuffle',
                                  style: TextStyle(color: Color(0xFFFFB347), fontWeight: FontWeight.w700),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (_selectedGroup != null && (_selectedTab == 1 || _selectedTab == 2))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                          child: Row(
                            children: [
                              ActionChip(
                                avatar: const Icon(Icons.arrow_back_rounded, size: 16),
                                label: Text(_selectedGroup!),
                                onPressed: () => setState(() => _selectedGroup = null),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // Main Content
                if (_loading)
                  const SliverFillRemaining(
                    child: Center(child: CircularProgressIndicator(color: Color(0xFFFF6B57))),
                  )
                else if (_allTracks.isEmpty)
                  SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState())
                else if ((_selectedTab == 1 || _selectedTab == 2) && _selectedGroup == null)
                  _buildGroupsSliver(_selectedTab == 1)
                else if (filtered.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Text(
                          _selectedTab == 3
                              ? 'No favorite tracks yet. Tap the heart icon on any song!'
                              : 'No matching MP3 or WAV tracks found.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.65), fontSize: 16),
                        ),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, current != null ? 110 : 32),
                    sliver: SliverList.builder(
                      itemCount: filtered.length,
                      itemBuilder: (context, idx) {
                        final track = filtered[idx];
                        final isActive = current?.id == track.id;
                        final accent = track.isLossless ? const Color(0xFF38E8FF) : const Color(0xFFFF6B57);
                        final isFav = _favorites.contains(track.id);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          decoration: BoxDecoration(
                            color: isActive ? accent.withValues(alpha: 0.14) : const Color(0xFF141828),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isActive ? accent.withValues(alpha: 0.45) : Colors.white.withValues(alpha: 0.05),
                            ),
                          ),
                          child: ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            leading: ArtworkTile(track: track, size: 52, borderRadius: 13),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isActive ? accent : Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 3),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    margin: const EdgeInsets.only(right: 6),
                                    decoration: BoxDecoration(
                                      color: accent.withValues(alpha: 0.16),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      track.format,
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      '${track.artist} • ${track.formattedDuration}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(color: Colors.white.withValues(alpha: 0.6), fontSize: 13),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            trailing: IconButton(
                              onPressed: () => _toggleFavorite(track.id),
                              icon: Icon(
                                isFav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                                color: isFav ? const Color(0xFFFF6B57) : Colors.white38,
                                size: 22,
                              ),
                            ),
                            onTap: () => _playList(filtered, idx),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),

            // Persistent Floating Mini-Player
            if (current != null)
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.of(context).padding.bottom,
                child: MiniPlayer(
                  track: current,
                  snapshot: _snapshot,
                  onTap: () => _openNowPlaying(current),
                  onPlayPause: () => AudioBridge.instance.togglePlayPause(),
                  onNext: () => AudioBridge.instance.next(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _tabChip(int idx, String label, IconData icon) {
    final active = _selectedTab == idx;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        selected: active,
        showCheckmark: false,
        avatar: Icon(icon, size: 16, color: active ? const Color(0xFF0B0D17) : Colors.white70),
        label: Text(
          label,
          style: TextStyle(
            color: active ? const Color(0xFF0B0D17) : Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        selectedColor: const Color(0xFFFF6B57),
        backgroundColor: const Color(0xFF141828),
        side: BorderSide(color: active ? const Color(0xFFFF6B57) : Colors.white.withValues(alpha: 0.08)),
        onSelected: (_) => setState(() {
          _selectedTab = idx;
          _selectedGroup = null;
        }),
      ),
    );
  }

  Widget _formatPill(String fmt, String label) {
    final active = _formatFilter == fmt;
    final color = fmt == 'WAV' ? const Color(0xFF38E8FF) : const Color(0xFFFFB347);
    return InkWell(
      onTap: () => setState(() => _formatFilter = fmt),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.18) : const Color(0xFF141828),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active ? color.withValues(alpha: 0.55) : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? color : Colors.white70,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _buildGroupsSliver(bool byFolder) {
    final counts = <String, int>{};
    for (final t in _allTracks) {
      if (_formatFilter != 'ALL' && t.format != _formatFilter) continue;
      final key = byFolder ? t.folder : t.artist;
      counts[key] = (counts[key] ?? 0) + 1;
    }
    final keys = counts.keys.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 110),
      sliver: SliverList.builder(
        itemCount: keys.length,
        itemBuilder: (_, idx) {
          final name = keys[idx];
          final count = counts[name] ?? 0;
          return Container(
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: const Color(0xFF141828),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            child: ListTile(
              leading: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: (byFolder ? const Color(0xFF38E8FF) : const Color(0xFFFF6B57)).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(
                  byFolder ? Icons.folder_rounded : Icons.person_rounded,
                  color: byFolder ? const Color(0xFF38E8FF) : const Color(0xFFFF6B57),
                ),
              ),
              title: Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
              subtitle: Text('$count track${count == 1 ? '' : 's'}', style: TextStyle(color: Colors.white.withValues(alpha: 0.6))),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white54),
              onTap: () => setState(() => _selectedGroup = name),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 86,
            height: 86,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: const Color(0xFFFF6B57).withValues(alpha: 0.14),
              border: Border.all(color: const Color(0xFFFF6B57).withValues(alpha: 0.4)),
            ),
            child: const Icon(Icons.library_music_rounded, size: 42, color: Color(0xFFFF6B57)),
          ),
          const SizedBox(height: 18),
          Text(
            _hasPermission ? 'No MP3 or WAV files found' : 'Load your local music',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(
            _hasPermission
                ? 'Copy MP3 or WAV songs to your device, or pick any folder directly using the buttons below.'
                : 'Scan your device for offline MP3 & WAV files, or pick specific files/folders without granting broad permissions.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white.withValues(alpha: 0.68), fontSize: 15, height: 1.4),
          ),
          const SizedBox(height: 22),
          ElevatedButton.icon(
            onPressed: _requestAndScan,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFF6B57),
              foregroundColor: const Color(0xFF0B0D17),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            ),
            icon: const Icon(Icons.radar_rounded),
            label: Text(
              _hasPermission ? 'Rescan Device Audio' : 'Allow Audio Scan',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: _addFiles,
                icon: const Icon(Icons.audio_file_rounded, size: 18),
                label: const Text('Add Files'),
              ),
              const SizedBox(width: 12),
              OutlinedButton.icon(
                onPressed: _addFolder,
                icon: const Icon(Icons.create_new_folder_rounded, size: 18),
                label: const Text('Add Folder'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141828),
        title: const Text('About My Music Player', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
        content: const Text(
          'Version 2.0.0\n'
          'Developer: Sandeep Dutta (AppRuLoft)\n\n'
          '• Plays local MP3 and lossless WAV files\n'
          '• Background playback with system media controls (AndroidX Media3)\n'
          '• 100% offline — zero ads, zero trackers, no internet permission\n'
          '• Scoped Storage & Storage Access Framework ready\n\n'
          'Contact: dutta15developer@gmail.com',
          style: TextStyle(color: Colors.white70, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
              );
            },
            child: const Text('Privacy Policy', style: TextStyle(color: Color(0xFF38E8FF))),
          ),
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }
}
