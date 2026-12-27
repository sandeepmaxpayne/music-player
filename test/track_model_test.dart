import 'package:flutter_test/flutter_test.dart';
import 'package:music_player/models/track.dart';

void main() {
  test('AudioTrack formats durations, sizes, and WAV lossless detection', () {
    const wav = AudioTrack(
      id: 'ms_1',
      title: 'Morning Rain',
      artist: 'Ambient Lab',
      album: 'Nature Tape',
      albumId: 10,
      durationMs: 185000,
      sizeBytes: 24 * 1024 * 1024,
      format: 'WAV',
      uri: 'content://media/external/audio/media/1',
      displayName: 'morning_rain.wav',
      folder: 'Lossless',
      dateAdded: 1700000000,
      isImported: false,
    );

    expect(wav.isLossless, isTrue);
    expect(wav.formattedDuration, '3:05');
    expect(wav.formattedSize, '24.0 MB');
    expect(AudioTrack.fromMap(wav.toMap()).title, 'Morning Rain');
  });

  test('AudioTrack detects MP3 and formats hour-long audio', () {
    const mp3 = AudioTrack(
      id: 'saf_2',
      title: 'Long Mix',
      artist: 'DJ Local',
      album: 'Sessions',
      albumId: 0,
      durationMs: 3661000,
      sizeBytes: 512 * 1024,
      format: 'MP3',
      uri: 'content://example/2',
      displayName: 'long_mix.mp3',
      folder: 'Mixes',
      dateAdded: 1700000000,
      isImported: true,
    );

    expect(mp3.isLossless, isFalse);
    expect(mp3.formattedDuration, '1:01:01');
    expect(mp3.formattedSize, '512 KB');
  });
}
