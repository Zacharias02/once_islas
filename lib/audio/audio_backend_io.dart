import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

/// Native playback can't change volume mid-clip, so the engine restarts the
/// clip when the gain changes noticeably.
const bool kLiveGain = false;

/// Writes [bytes] to a temp file and returns its path (the clip "source").
Future<String> storeClip(String key, Uint8List bytes) async {
  final safeName = key.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  final tempFile = File('${Directory.systemTemp.path}/once_islas_$safeName');
  await tempFile.writeAsBytes(bytes, flush: true);
  return tempFile.path;
}

/// Reads a clip from the local file system (fallback when it isn't an asset).
Future<Uint8List?> readLocalFile(String path) async {
  final f = File(path);
  if (await f.exists()) return f.readAsBytes();
  return null;
}

/// A playing clip.
class PlayHandle {
  PlayHandle._(this._proc);

  final Process _proc;

  /// Completes when playback ends (naturally or killed).
  Future<void> get done => _proc.exitCode.then((_) {});

  void setGain(double gain) {}

  void kill() => _proc.kill(ProcessSignal.sigterm);
}

Future<PlayHandle?> play(String source, double gain, double pitch) async {
  try {
    final args = <String>[
      '-v',
      gain.toStringAsFixed(2),
      if ((pitch - 1.0).abs() > 0.02) ...<String>['-r', pitch.toStringAsFixed(2)],
      source,
    ];
    return PlayHandle._(await Process.start('afplay', args));
  } catch (e) {
    debugPrint('OnceIslasAudioEngine playback error: $e');
    return null;
  }
}
