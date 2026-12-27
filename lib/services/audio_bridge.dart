import 'dart:async';
import 'package:flutter/services.dart';
import '../models/track.dart';

class AudioBridge {
  AudioBridge._();
  static final AudioBridge instance = AudioBridge._();

  static const _channel = MethodChannel('com.appruloft.music_player/audio');
  static const _events = EventChannel('com.appruloft.music_player/audio_events');

  final Map<String, Uint8List?> _artCache = {};
  Stream<PlayerSnapshot>? _stateStream;

  Stream<PlayerSnapshot> get stateStream {
    _stateStream ??= _events
        .receiveBroadcastStream()
        .where((e) => e is Map)
        .map((e) => PlayerSnapshot.fromMap(e as Map));
    return _stateStream!;
  }

  Future<bool> checkPermission() async {
    try {
      return await _channel.invokeMethod<bool>('checkPermission') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } on PlatformException {
      return false;
    }
  }

  Future<List<AudioTrack>> scanAudio() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('scanAudio') ?? [];
      return raw
          .whereType<Map>()
          .map((m) => AudioTrack.fromMap(m))
          .toList();
    } on PlatformException {
      return [];
    }
  }

  Future<List<AudioTrack>> getImportedTracks() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getImportedTracks') ?? [];
      return raw.whereType<Map>().map((m) => AudioTrack.fromMap(m)).toList();
    } on PlatformException {
      return [];
    }
  }

  Future<List<AudioTrack>> pickAudioFiles() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('pickAudioFiles') ?? [];
      return raw.whereType<Map>().map((m) => AudioTrack.fromMap(m)).toList();
    } on PlatformException {
      return [];
    }
  }

  Future<List<AudioTrack>> pickFolder() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('pickFolder') ?? [];
      return raw.whereType<Map>().map((m) => AudioTrack.fromMap(m)).toList();
    } on PlatformException {
      return [];
    }
  }

  Future<void> removeImportedTrack(String uri) async {
    try {
      await _channel.invokeMethod('removeImportedTrack', {'uri': uri});
    } on PlatformException {
      // Ignore
    }
  }

  Future<Uint8List?> getAlbumArt(AudioTrack track) async {
    if (_artCache.containsKey(track.id)) return _artCache[track.id];
    try {
      final bytes = await _channel.invokeMethod<Uint8List>('getAlbumArt', {
        'uri': track.uri,
        'albumId': track.albumId,
      });
      _artCache[track.id] = bytes;
      return bytes;
    } on PlatformException {
      _artCache[track.id] = null;
      return null;
    }
  }

  Future<void> setQueueAndPlay({
    required List<AudioTrack> queue,
    required int startIndex,
    bool autoPlay = true,
    int startPositionMs = 0,
  }) async {
    if (queue.isEmpty) return;
    await _channel.invokeMethod('setQueueAndPlay', {
      'queue': queue.map((t) => t.toMap()).toList(),
      'startIndex': startIndex,
      'autoPlay': autoPlay,
      'startPositionMs': startPositionMs,
    });
  }

  Future<void> play() => _channel.invokeMethod('play');
  Future<void> pause() => _channel.invokeMethod('pause');
  Future<void> togglePlayPause() => _channel.invokeMethod('togglePlayPause');
  Future<void> seekTo(int positionMs) =>
      _channel.invokeMethod('seekTo', {'positionMs': positionMs});
  Future<void> next() => _channel.invokeMethod('next');
  Future<void> previous() => _channel.invokeMethod('previous');
  Future<void> setShuffle(bool enabled) =>
      _channel.invokeMethod('setShuffle', {'enabled': enabled});
  Future<void> setRepeatMode(int mode) =>
      _channel.invokeMethod('setRepeatMode', {'mode': mode});
  Future<void> setSpeed(double speed) =>
      _channel.invokeMethod('setSpeed', {'speed': speed});
  Future<void> stop() => _channel.invokeMethod('stop');

  Future<Set<String>> getFavorites() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('getFavorites') ?? [];
      return raw.map((e) => e.toString()).toSet();
    } on PlatformException {
      return {};
    }
  }

  Future<void> setFavorites(Set<String> ids) async {
    try {
      await _channel.invokeMethod('setFavorites', {'ids': ids.toList()});
    } on PlatformException {
      // Ignore
    }
  }
}
