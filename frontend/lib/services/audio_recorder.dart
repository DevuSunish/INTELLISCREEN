import 'dart:io';

/// Records microphone audio to a 16 kHz mono WAV file.
///
/// Linux only for now: it runs ALSA's `arecord` (package alsa-utils). Android
/// and iOS will need a recording plugin instead.
class AudioRecorder {
  Process? _process;
  String? _path;
  DateTime? _startedAt;

  bool get isRecording => _process != null;
  DateTime? get startedAt => _startedAt;

  static bool get isSupported => Platform.isLinux;

  /// Starts recording into a new file in the system temp directory.
  Future<void> start(String name) async {
    if (_process != null) return;
    if (!isSupported) {
      throw const AudioRecorderException('Audio recording is only available on Linux for now.');
    }
    final dir = await Directory.systemTemp.createTemp('intelliscreen-audio-');
    final path = '${dir.path}/$name.wav';
    try {
      _process = await Process.start(
        'arecord',
        ['-q', '-f', 'S16_LE', '-r', '16000', '-c', '1', '-t', 'wav', path],
      );
    } on ProcessException {
      throw const AudioRecorderException(
        'Could not start the microphone. Install alsa-utils (arecord) and check the microphone.',
      );
    }
    _path = path;
    _startedAt = DateTime.now();

    // arecord exits at once when no microphone is available.
    final exited = await _process!.exitCode
        .then<int?>((code) => code)
        .timeout(const Duration(milliseconds: 300), onTimeout: () => null);
    if (exited != null) {
      _reset();
      throw const AudioRecorderException('The microphone could not be opened.');
    }
  }

  /// Stops recording and returns the WAV file path.
  Future<String> stop() async {
    final process = _process;
    final path = _path;
    if (process == null || path == null) {
      throw const AudioRecorderException('No recording in progress.');
    }
    // SIGINT lets arecord finish the WAV header before exiting.
    process.kill(ProcessSignal.sigint);
    await process.exitCode.timeout(const Duration(seconds: 5), onTimeout: () {
      process.kill(ProcessSignal.sigkill);
      return -1;
    });
    _reset();
    return path;
  }

  /// Stops without keeping the file, e.g. when leaving the screen.
  Future<void> discard() async {
    if (_process == null) return;
    final path = await stop();
    try {
      await File(path).parent.delete(recursive: true);
    } on FileSystemException {
      // Temporary file; nothing else to do.
    }
  }

  void _reset() {
    _process = null;
    _path = null;
    _startedAt = null;
  }
}

class AudioRecorderException implements Exception {
  final String message;
  const AudioRecorderException(this.message);

  @override
  String toString() => message;
}
