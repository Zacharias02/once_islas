import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// `HTMLAudioElement.volume` can be changed while a clip plays.
const bool kLiveGain = true;

/// Wraps [bytes] in a Blob and returns an object URL (the clip "source").
Future<String> storeClip(String key, Uint8List bytes) async {
  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'audio/wav'),
  );
  return web.URL.createObjectURL(blob);
}

/// No local file system on web.
Future<Uint8List?> readLocalFile(String path) async => null;

/// A playing clip.
class PlayHandle {
  PlayHandle._(this._audio, this._done);

  final web.HTMLAudioElement _audio;
  final Completer<void> _done;

  /// Completes when playback ends (naturally or killed).
  Future<void> get done => _done.future;

  void setGain(double gain) => _audio.volume = gain.clamp(0.0, 1.0);

  void kill() {
    _audio.pause();
    if (!_done.isCompleted) _done.complete();
  }
}

/// Browsers block audio until the user interacts with the page; resolves on
/// the first pointer or key press.
Future<void> _userGesture() {
  final c = Completer<void>();
  late final JSFunction listener;
  void fire(web.Event _) {
    for (final type in const ['pointerdown', 'pointerup', 'mousedown', 'click', 'touchend', 'keydown']) {
      web.window.removeEventListener(type, listener);
    }
    if (!c.isCompleted) c.complete();
  }

  listener = fire.toJS;
  for (final type in const ['pointerdown', 'pointerup', 'mousedown', 'click', 'touchend', 'keydown']) {
    web.window.addEventListener(type, listener);
  }
  return c.future;
}

Future<PlayHandle?> play(String source, double gain, double pitch) async {
  final audio = web.HTMLAudioElement()
    ..src = source
    ..volume = gain.clamp(0.0, 1.0)
    ..playbackRate = pitch.clamp(0.25, 4.0);
  final done = Completer<void>();
  audio.onended = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
  final handle = PlayHandle._(audio, done);

  Future<void> start() async {
    // Browsers only allow audio after a user gesture. Keep waiting for gestures
    // and retrying (a failed retry just waits for the next click or key press).
    for (var attempt = 0; attempt < 12; attempt++) {
      try {
        await audio.play().toDart;
        return;
      } catch (e) {
        if (done.isCompleted) return;
        if (attempt == 11) {
          debugPrint('OnceIslasAudioEngine web playback error: $e');
        }
        await _userGesture();
        if (done.isCompleted) return;
      }
    }
    if (!done.isCompleted) done.complete();
  }

  unawaited(start());
  return handle;
}
