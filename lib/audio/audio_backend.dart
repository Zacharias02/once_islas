// Platform audio backend for [OnceIslasAudioEngine].
//
// Native (macOS/desktop) plays clips with `afplay`; web plays them with an
// `HTMLAudioElement`. Both expose the same small API.
export 'audio_backend_io.dart'
    if (dart.library.js_interop) 'audio_backend_web.dart';
