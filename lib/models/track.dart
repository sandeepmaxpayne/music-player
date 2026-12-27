class AudioTrack {
  final String id;
  final String title;
  final String artist;
  final String album;
  final int albumId;
  final int durationMs;
  final int sizeBytes;
  final String format; // 'MP3' or 'WAV'
  final String uri;
  final String displayName;
  final String folder;
  final int dateAdded;
  final bool isImported;

  const AudioTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.durationMs,
    required this.sizeBytes,
    required this.format,
    required this.uri,
    required this.displayName,
    required this.folder,
    required this.dateAdded,
    required this.isImported,
  });

  bool get isLossless => format.toUpperCase() == 'WAV';

  String get formattedDuration {
    if (durationMs <= 0) return '--:--';
    final totalSeconds = durationMs ~/ 1000;
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    if (hours > 0) {
      return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    }
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  String get formattedSize {
    if (sizeBytes <= 0) return '';
    final mb = sizeBytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(sizeBytes / 1024).toStringAsFixed(0)} KB';
  }

  factory AudioTrack.fromMap(Map<dynamic, dynamic> map) {
    return AudioTrack(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? 'Untitled').toString(),
      artist: (map['artist'] ?? 'Unknown Artist').toString(),
      album: (map['album'] ?? 'Local Library').toString(),
      albumId: (map['albumId'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      sizeBytes: (map['sizeBytes'] as num?)?.toInt() ?? 0,
      format: (map['format'] ?? 'MP3').toString().toUpperCase(),
      uri: (map['uri'] ?? '').toString(),
      displayName: (map['displayName'] ?? '').toString(),
      folder: (map['folder'] ?? 'Device Music').toString(),
      dateAdded: (map['dateAdded'] as num?)?.toInt() ?? 0,
      isImported: map['isImported'] == true,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'albumId': albumId,
        'durationMs': durationMs,
        'sizeBytes': sizeBytes,
        'format': format,
        'uri': uri,
        'displayName': displayName,
        'folder': folder,
        'dateAdded': dateAdded,
        'isImported': isImported,
      };
}

class PlayerSnapshot {
  final bool isPlaying;
  final int positionMs;
  final int durationMs;
  final int currentIndex;
  final String currentId;
  final bool shuffle;
  final int repeatMode; // 0: off, 1: all, 2: one
  final double speed;
  final bool buffering;
  final bool completed;

  const PlayerSnapshot({
    this.isPlaying = false,
    this.positionMs = 0,
    this.durationMs = 0,
    this.currentIndex = -1,
    this.currentId = '',
    this.shuffle = false,
    this.repeatMode = 0,
    this.speed = 1.0,
    this.buffering = false,
    this.completed = false,
  });

  factory PlayerSnapshot.fromMap(Map<dynamic, dynamic> map) {
    return PlayerSnapshot(
      isPlaying: map['isPlaying'] == true,
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      currentIndex: (map['currentIndex'] as num?)?.toInt() ?? -1,
      currentId: (map['currentId'] ?? '').toString(),
      shuffle: map['shuffle'] == true,
      repeatMode: (map['repeatMode'] as num?)?.toInt() ?? 0,
      speed: (map['speed'] as num?)?.toDouble() ?? 1.0,
      buffering: map['buffering'] == true,
      completed: map['completed'] == true,
    );
  }
}
