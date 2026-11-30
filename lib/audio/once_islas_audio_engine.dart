import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_scene/audio.dart';
import 'package:vector_math/vector_math.dart';

import 'audio_backend.dart' as backend;

/// Concrete `flutter_scene` [AudioEngine] backend (`package:flutter_scene/audio.dart`)
/// for **Once Islas**, powering scene-graph [ClipAudioSource] components with
/// zero-dependency macOS native audio playback (`afplay`) and spatial volume/bus
/// control.
class OnceIslasAudioEngine extends AudioEngine {
  OnceIslasAudioEngine() {
    _masterBus = _OnceIslasAudioBus('master', null, _onBusVolumeChanged);
  }

  late final _OnceIslasAudioBus _masterBus;
  final List<_OnceIslasAudioVoice> _activeVoices = <_OnceIslasAudioVoice>[];

  Vector3 _listenerPosition = Vector3.zero();
  bool _isMuted = false;
  bool get isMuted => _isMuted;

  double _unmutedVolume = 0.85;

  /// Clips (by asset key) that loop with an overlapped crossfade instead of a
  /// hard restart, in seconds. The clip's first and last `seconds` are faded in
  /// and out, and the next playback is started that long before the end, so the
  /// loop point is seamless.
  final Map<String, double> crossfadeLoopSeconds = <String, double>{};

  @override
  String get backendName => 'once_islas_native_audio';

  @override
  AudioBus get masterBus => _masterBus;

  /// Toggles mute / unmute on the `flutter_scene` master [AudioBus].
  void toggleMute() {
    _isMuted = !_isMuted;
    if (_isMuted) {
      _unmutedVolume = masterVolume > 0.05 ? masterVolume : 0.85;
      masterVolume = 0.0;
    } else {
      masterVolume = _unmutedVolume;
    }
    _onBusVolumeChanged();
  }

  void _onBusVolumeChanged() {
    for (final v in _activeVoices) {
      v._syncEffectiveGain();
    }
  }

  @override
  AudioBus onCreateBus(String name, AudioBus parent) {
    return _OnceIslasAudioBus(name, parent, _onBusVolumeChanged);
  }

  @override
  Future<AudioClip> loadClip(String assetKey) async {
    try {
      final byteData = await rootBundle.load(assetKey);
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      return await loadClipFromBytes(assetKey, bytes);
    } catch (_) {
      final bytes = await backend.readLocalFile(assetKey);
      if (bytes != null) return loadClipFromBytes(assetKey, bytes);
      rethrow;
    }
  }

  @override
  Future<AudioClip> loadClipFromBytes(String key, Uint8List bytes) async {
    final crossfade = crossfadeLoopSeconds[key] ?? 0.0;
    final wav = _parseWav(bytes);
    var playable = bytes;
    if (crossfade > 0.0 && wav != null) {
      playable = _withEdgeFades(bytes, wav, crossfade);
    }
    final source = await backend.storeClip(key, playable);

    Duration? duration;
    if (wav != null) {
      duration = Duration(
        milliseconds: (wav.frames * 1000) ~/ math.max(1, wav.sampleRate),
      );
    }

    return _OnceIslasAudioClip(
      key: key,
      source: source,
      duration: duration,
      crossfadeSeconds: wav != null ? crossfade : 0.0,
    );
  }

  @override
  AudioVoice createVoice(AudioClip clip) {
    if (clip.isDisposed || clip is! _OnceIslasAudioClip) {
      throw StateError('Cannot create AudioVoice for disposed AudioClip.');
    }
    late final _OnceIslasAudioVoice voice;
    voice = _OnceIslasAudioVoice(
      clip: clip,
      engine: this,
      onDisposed: () => _activeVoices.remove(voice),
    );
    _activeVoices.add(voice);
    return voice;
  }

  @override
  void onSyncListener(
    Vector3 position,
    Vector3 forward,
    Vector3 up,
    Vector3 velocity,
  ) {
    _listenerPosition = position.clone();
    for (final v in _activeVoices) {
      v._onListenerMoved(_listenerPosition);
    }
  }

  @override
  void onUnmount() {
    for (final v in List<_OnceIslasAudioVoice>.from(_activeVoices)) {
      v.stop();
    }
    _activeVoices.clear();
    super.onUnmount();
  }
}

class _WavInfo {
  _WavInfo({
    required this.dataOffset,
    required this.dataLength,
    required this.channels,
    required this.sampleRate,
    required this.bitsPerSample,
  });

  final int dataOffset;
  final int dataLength;
  final int channels;
  final int sampleRate;
  final int bitsPerSample;

  int get frames =>
      dataLength ~/ (channels * (bitsPerSample ~/ 8)).clamp(1, 64);
}

/// Finds the `fmt ` and `data` chunks of a RIFF/WAVE file (handles extra chunks
/// such as `LIST` before the audio data).
_WavInfo? _parseWav(Uint8List bytes) {
  if (bytes.length < 44 ||
      String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
    return null;
  }
  final bd = ByteData.sublistView(bytes);
  var pos = 12;
  var channels = 2;
  var sampleRate = 48000;
  var bits = 16;
  while (pos + 8 <= bytes.length) {
    final id = String.fromCharCodes(bytes.sublist(pos, pos + 4));
    final size = bd.getUint32(pos + 4, Endian.little);
    if (id == 'fmt ' && pos + 24 <= bytes.length) {
      channels = bd.getUint16(pos + 10, Endian.little);
      sampleRate = bd.getUint32(pos + 12, Endian.little);
      bits = bd.getUint16(pos + 22, Endian.little);
    } else if (id == 'data') {
      final start = pos + 8;
      return _WavInfo(
        dataOffset: start,
        dataLength: math.min(size, bytes.length - start),
        channels: channels,
        sampleRate: sampleRate,
        bitsPerSample: bits,
      );
    }
    pos += 8 + size + (size & 1);
  }
  return null;
}

/// Returns a copy of 16-bit PCM [src] with an equal-power fade-in over the
/// first and a fade-out over the last [seconds] of audio.
Uint8List _withEdgeFades(Uint8List src, _WavInfo wav, double seconds) {
  if (wav.bitsPerSample != 16 || wav.channels < 1) return src;
  final out = Uint8List.fromList(src);
  final od = ByteData.sublistView(out);
  final frames = wav.frames;
  final fadeFrames = math.min((seconds * wav.sampleRate).round(), frames ~/ 2);
  for (var f = 0; f < fadeFrames; f++) {
    final t = f / fadeFrames;
    final gIn = math.sin(t * math.pi / 2.0);
    final gOut = math.cos(t * math.pi / 2.0);
    final tailFrame = frames - fadeFrames + f;
    for (var c = 0; c < wav.channels; c++) {
      final headOff = wav.dataOffset + (f * wav.channels + c) * 2;
      od.setInt16(
        headOff,
        (od.getInt16(headOff, Endian.little) * gIn).round(),
        Endian.little,
      );
      final tailOff = wav.dataOffset + (tailFrame * wav.channels + c) * 2;
      od.setInt16(
        tailOff,
        (od.getInt16(tailOff, Endian.little) * gOut).round(),
        Endian.little,
      );
    }
  }
  return out;
}

class _OnceIslasAudioBus extends AudioBus {
  _OnceIslasAudioBus(this.name, this.parent, this._onChanged);

  @override
  final String name;

  @override
  final AudioBus? parent;

  final VoidCallback _onChanged;
  double _volume = 0.85;

  @override
  double get volume => _volume;

  @override
  set volume(double value) {
    final clamped = value.clamp(0.0, 2.0);
    if ((_volume - clamped).abs() < 1e-4) return;
    _volume = clamped;
    _onChanged();
  }

  double get cumulativeGain {
    var g = _volume;
    var p = parent;
    while (p != null) {
      g *= p.volume;
      p = p.parent;
    }
    return g;
  }
}

class _OnceIslasAudioClip extends AudioClip {
  _OnceIslasAudioClip({
    required this.key,
    required this.source,
    required this.duration,
    this.crossfadeSeconds = 0.0,
  });

  final String key;

  /// Temp-file path (native) or object URL (web).
  final String source;

  /// `> 0` when the clip loops by overlapping playbacks (see
  /// [OnceIslasAudioEngine.crossfadeLoopSeconds]).
  final double crossfadeSeconds;

  @override
  final Duration? duration;

  bool _disposed = false;

  @override
  bool get isDisposed => _disposed;

  @override
  void dispose() {
    _disposed = true;
  }
}

class _OnceIslasAudioVoice extends AudioVoice {
  _OnceIslasAudioVoice({
    required this.clip,
    required this.engine,
    required this.onDisposed,
  });

  final _OnceIslasAudioClip clip;
  final OnceIslasAudioEngine engine;
  final VoidCallback onDisposed;

  final Set<backend.PlayHandle> _procs = <backend.PlayHandle>{};
  Timer? _loopTimer;
  bool _started = false;
  bool _stopped = false;
  bool _paused = true;
  bool _looping = false;
  bool _positional = false;
  double _volume = 1.0;
  double _pitch = 1.0;
  double _spatialGain = 1.0;
  double _lastSpawnGain = -1.0;

  AudioBus? _bus;
  Vector3 _sourcePos = Vector3.zero();
  AudioAttenuation _attenuation = AudioAttenuation();

  @override
  bool get isPlaying => _started && !_stopped;

  @override
  bool get isPaused => _paused;

  @override
  double get volume => _volume;

  @override
  set volume(double value) {
    _volume = value.clamp(0.0, 2.0);
    _syncEffectiveGain();
  }

  @override
  double get pitch => _pitch;

  @override
  set pitch(double value) {
    _pitch = value.clamp(0.25, 4.0);
  }

  @override
  set looping(bool value) {
    _looping = value;
  }

  @override
  void setBus(AudioBus? bus) {
    _bus = bus;
  }

  @override
  void setPositional(bool positional) {
    _positional = positional;
  }

  @override
  void update3d(
    Vector3 position,
    Vector3 velocity,
    AudioAttenuation attenuation,
  ) {
    _sourcePos = position.clone();
    _attenuation = attenuation;
    _onListenerMoved(engine._listenerPosition);
  }

  void _onListenerMoved(Vector3 listenerPos) {
    if (!_positional) {
      _spatialGain = 1.0;
      return;
    }
    final dist = (_sourcePos - listenerPos).length;
    final minD = math.max(0.01, _attenuation.minDistance);
    final maxD = math.max(minD + 0.01, _attenuation.maxDistance);
    if (dist <= minD) {
      _spatialGain = 1.0;
    } else {
      switch (_attenuation.rolloff) {
        case AudioRolloff.none:
          _spatialGain = 1.0;
        case AudioRolloff.linear:
          _spatialGain =
              (1.0 -
                      _attenuation.rolloffFactor *
                          ((dist - minD) / (maxD - minD)))
                  .clamp(0.0, 1.0);
        case AudioRolloff.inverse:
          final clampedD = math.min(dist, maxD);
          _spatialGain =
              minD / (minD + _attenuation.rolloffFactor * (clampedD - minD));
        case AudioRolloff.exponential:
          final clampedD = math.min(dist, maxD);
          _spatialGain = math
              .pow(clampedD / minD, -_attenuation.rolloffFactor)
              .toDouble();
      }
    }
  }

  double get _effectiveGain {
    final bus = _bus;
    final busGain = (bus is _OnceIslasAudioBus)
        ? bus.cumulativeGain
        : engine.masterVolume;
    return (_volume * busGain * _spatialGain).clamp(0.0, 2.0);
  }

  void _syncEffectiveGain() {
    if (!_started || _stopped) return;
    final gain = _effectiveGain;
    if (backend.kLiveGain) {
      // Web: change the volume of what's already playing.
      for (final h in _procs) {
        h.setGain(gain);
      }
      _lastSpawnGain = gain;
      if (_procs.isEmpty && !_paused && gain > 0.001) _spawnPlayback();
      return;
    }
    if (gain <= 0.001) {
      // Muted: kill active afplay process
      _killProcess();
      _lastSpawnGain = 0.0;
    } else if (_procs.isEmpty && !_paused) {
      // Unmuted: relaunch loop immediately
      _spawnPlayback();
    } else if ((gain - _lastSpawnGain).abs() > 0.18 && !_paused) {
      // Significant volume change: restart with updated -v gain
      _killProcess();
      _spawnPlayback();
    }
  }

  @override
  void start() {
    if (_started || _stopped) return;
    _started = true;
    _paused = false;
    _spawnPlayback();
  }

  @override
  void pause() {
    if (!_started || _stopped || _paused) return;
    _paused = true;
    _killProcess();
  }

  @override
  void resume() {
    if (!_started || _stopped || !_paused) return;
    _paused = false;
    _spawnPlayback();
  }

  @override
  void stop() {
    if (_stopped) return;
    _stopped = true;
    _paused = true;
    _killProcess();
    onDisposed();
  }

  void _killProcess() {
    _loopTimer?.cancel();
    _loopTimer = null;
    final running = List<backend.PlayHandle>.of(_procs);
    _procs.clear();
    for (final p in running) {
      p.kill();
    }
  }

  bool get _crossfadeLoop =>
      _looping &&
      clip.crossfadeSeconds > 0.0 &&
      (clip.duration?.inMilliseconds ?? 0) >
          (clip.crossfadeSeconds * 2000.0).round();

  Future<void> _spawnPlayback() async {
    if (_stopped || _paused || clip.isDisposed) return;
    final gain = _effectiveGain;
    if (gain <= 0.001) return;

    _lastSpawnGain = gain;
    try {
      final proc = await backend.play(clip.source, gain, _pitch);
      if (proc == null) return;
      if (_stopped || _paused) {
        proc.kill();
        return;
      }
      _procs.add(proc);

      if (_crossfadeLoop) {
        // Start the next playback while this one is fading out, so the two
        // overlap by exactly the baked-in fade length (seamless loop).
        final lead =
            clip.duration!.inMilliseconds -
            (clip.crossfadeSeconds * 1000.0).round();
        _loopTimer?.cancel();
        _loopTimer = Timer(Duration(milliseconds: lead), () {
          if (_stopped || _paused || !_looping) return;
          _spawnPlayback();
        });
      }

      unawaited(
        proc.done.then((_) {
          if (!_procs.remove(proc)) return;
          if (_stopped || _paused || clip.isDisposed) return;
          if (_looping) {
            // Hard-restart loops (and a safety net for the crossfade chain).
            if (!_crossfadeLoop || _procs.isEmpty) _spawnPlayback();
          } else {
            stop();
          }
        }),
      );
    } catch (e) {
      debugPrint('OnceIslasAudioEngine playback error: $e');
    }
  }
}
