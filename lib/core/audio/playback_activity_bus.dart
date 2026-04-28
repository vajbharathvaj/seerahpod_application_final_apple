import 'dart:async';

class PlaybackActivityBus {
  PlaybackActivityBus._();

  static final PlaybackActivityBus instance = PlaybackActivityBus._();

  final StreamController<int> _controller = StreamController<int>.broadcast();
  final StreamController<String> _trackStartedController =
      StreamController<String>.broadcast();
  int _eventCount = 0;

  Stream<int> get stream => _controller.stream;
  Stream<String> get trackStartedStream => _trackStartedController.stream;

  void notifyTrackPlayed() {
    _eventCount += 1;
    if (!_controller.isClosed) {
      _controller.add(_eventCount);
    }
  }

  void notifyTrackStarted(String trackId) {
    final safeTrackId = trackId.trim();
    if (safeTrackId.isEmpty || _trackStartedController.isClosed) {
      return;
    }
    _trackStartedController.add(safeTrackId);
  }
}
