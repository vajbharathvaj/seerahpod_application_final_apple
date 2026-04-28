class PlaybackSettings {
  final double playbackSpeed;
  final bool autoPlayNext;
  final bool downloadOverWifiOnly;
  final bool backgroundPlayEnabled;

  const PlaybackSettings({
    required this.playbackSpeed,
    required this.autoPlayNext,
    required this.downloadOverWifiOnly,
    required this.backgroundPlayEnabled,
  });

  factory PlaybackSettings.defaults() {
    return const PlaybackSettings(
      playbackSpeed: 1.0,
      autoPlayNext: true,
      downloadOverWifiOnly: true,
      backgroundPlayEnabled: true,
    );
  }

  factory PlaybackSettings.fromJson(Map<String, dynamic> json) {
    final speedRaw = json['playback_speed'];
    final parsedSpeed = speedRaw is num
        ? speedRaw.toDouble()
        : double.tryParse((speedRaw ?? '').toString()) ?? 1.0;

    return PlaybackSettings(
      playbackSpeed: parsedSpeed.clamp(0.25, 2.0),
      autoPlayNext: json['auto_play_next'] != false,
      downloadOverWifiOnly: json['download_over_wifi_only'] != false,
      backgroundPlayEnabled: json['background_play_enabled'] != false,
    );
  }

  Map<String, dynamic> toPatchJson() {
    return {
      'playback_speed': playbackSpeed,
      'auto_play_next': autoPlayNext,
      'download_over_wifi_only': downloadOverWifiOnly,
      'background_play_enabled': backgroundPlayEnabled,
    };
  }

  PlaybackSettings copyWith({
    double? playbackSpeed,
    bool? autoPlayNext,
    bool? downloadOverWifiOnly,
    bool? backgroundPlayEnabled,
  }) {
    return PlaybackSettings(
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      downloadOverWifiOnly: downloadOverWifiOnly ?? this.downloadOverWifiOnly,
      backgroundPlayEnabled:
          backgroundPlayEnabled ?? this.backgroundPlayEnabled,
    );
  }
}
