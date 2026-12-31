import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart' as rec;

/// Records microphone audio to a 16 kHz mono WAV file, the format the backend
/// stores.
///
/// - Linux desktop: ALSA's `arecord` (package alsa-utils), as before.
/// - Android, iOS, Windows, macOS: the `record` plugin. Android asks for the
///   microphone permission the first time a recording starts.
class AudioRecorder {
  /// Replaced in tests, which have no microphone.
  static AudioRecorder Function() create = AudioRecorder.new;

  Process? _process;
  rec.AudioRecorder? _plugin;
  String? _path;
  DateTime? _startedAt;

  bool get isRecording => _path != null;
  DateTime? get startedAt => _startedAt;

  static bool get isSupported =>
      !kIsWeb &&
      (Platform.isLinux ||
          Platform.isAndroid ||
          Platform.isIOS ||
          Platform.isWindows ||
          Platform.isMacOS);

  static const rec.RecordConfig _config = rec.RecordConfig(
    encoder: rec.AudioEncoder.wav,
    sampleRate: 16000,
    numChannels: 1,
  );

  /// Starts recording into a new file in the app's temporary directory.
  Future<void> start(String name) async {
    if (isRecording) return;
    if (!isSupported) {
      throw const AudioRecorderException(
        'Audio recording is not available on this device.',
      );
    }
    final base = Platform.isLinux
        ? Directory.systemTemp
        : await getTemporaryDirectory();
    final dir = await base.createTemp('intelliscreen-audio-');
    final path = '${dir.path}${Platform.pathSeparator}$name.wav';
    if (Platform.isLinux) {
      await _startArecord(path);
    } else {
      await _startPlugin(path);
    }
    _path = path;
    _startedAt = DateTime.now();
  }

  Future<void> _startArecord(String path) async {
    final Process process;
    try {
      process = await Process.start('arecord', [
        '-q',
        '-f',
        'S16_LE',
        '-r',
        '16000',
        '-c',
        '1',
        '-t',
        'wav',
        path,
      ]);
    } on ProcessException {
      throw const AudioRecorderException(
        'Could not start the microphone. Install alsa-utils (arecord) and check the microphone.',
      );
    }
    // arecord exits at once when no microphone is available.
    final exited = await process.exitCode
        .then<int?>((code) => code)
        .timeout(const Duration(milliseconds: 300), onTimeout: () => null);
    if (exited != null) {
      throw const AudioRecorderException('The microphone could not be opened.');
    }
    _process = process;
  }

  Future<void> _startPlugin(String path) async {
    final plugin = _plugin ??= rec.AudioRecorder();
    if (!await plugin.hasPermission()) {
      throw const AudioRecorderException(
        'Microphone permission is needed to record. Allow it in the device settings.',
      );
    }
    if (!await plugin.isEncoderSupported(rec.AudioEncoder.wav)) {
      throw const AudioRecorderException(
        'This device cannot record WAV audio.',
      );
    }
    try {
      await plugin.start(_config, path: path);
    } catch (_) {
      throw const AudioRecorderException('The microphone could not be opened.');
    }
  }

  /// Stops recording and returns the WAV file path.
  Future<String> stop() async {
    final path = _path;
    if (path == null) {
      throw const AudioRecorderException('No recording in progress.');
    }
    try {
      final process = _process;
      if (process != null) {
        // SIGINT lets arecord finish the WAV header before exiting.
        process.kill(ProcessSignal.sigint);
        await process.exitCode.timeout(
          const Duration(seconds: 5),
          onTimeout: () {
            process.kill(ProcessSignal.sigkill);
            return -1;
          },
        );
      } else {
        // The plugin finishes the WAV header when it stops.
        await _plugin?.stop();
      }
    } finally {
      _reset();
    }
    return path;
  }

  /// Stops without keeping the file, e.g. when leaving the screen.
  Future<void> discard() async {
    if (isRecording) {
      try {
        final path = await stop();
        await File(path).parent.delete(recursive: true);
      } on Object {
        // Temporary file; nothing else to do.
      }
    }
    await _plugin?.dispose();
    _plugin = null;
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
