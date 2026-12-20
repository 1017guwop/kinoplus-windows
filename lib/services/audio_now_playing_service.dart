import 'dart:async';

/// Desktopová implementace bez iOS MethodChannelu (`cz.kinoplus/ios_media`)
/// a bez mobilního `audio_service`. Zachovává stejné rozhraní pro přehrávač.
class AudioNowPlayingService {
  AudioNowPlayingService._();
  static final AudioNowPlayingService instance = AudioNowPlayingService._();

  bool _initialized = false;

  Future<void> Function()? _onPlay;
  Future<void> Function()? _onPause;
  Future<void> Function(Duration)? _onSeek;
  Future<void> Function(int seconds)? _onSkip;

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
  }

  void attachPlayer({
    required String id,
    required String title,
    String subtitle = '',
    String artUrl = '',
    Duration? duration,
    required Future<void> Function() onPlay,
    required Future<void> Function() onPause,
    required Future<void> Function(Duration) onSeek,
    required Future<void> Function(int seconds) onSkip,
  }) {
    _onPlay = onPlay;
    _onPause = onPause;
    _onSeek = onSeek;
    _onSkip = onSkip;
  }

  void updateMetadata({
    required String id,
    required String title,
    String subtitle = '',
    String artUrl = '',
    Duration? duration,
  }) {}

  void updatePlaybackState({
    required bool playing,
    required Duration position,
    double speed = 1.0,
    bool buffering = false,
  }) {}

  Future<void> triggerPlay() async => await _onPlay?.call();
  Future<void> triggerPause() async => await _onPause?.call();
  Future<void> triggerSeek(Duration position) async =>
      await _onSeek?.call(position);
  Future<void> triggerSkip(int seconds) async => await _onSkip?.call(seconds);

  void clear() {
    _onPlay = null;
    _onPause = null;
    _onSeek = null;
    _onSkip = null;
  }

  Future<bool> showNativeAirPlayPicker() async => false;
}