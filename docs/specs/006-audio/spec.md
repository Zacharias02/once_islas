# Audio - spec

## Goal
Ocean and bird ambience with a quiet looping music track, on every platform that can play sound.

## Behaviour
- Ambience (`once_islas_ambience.wav`) plays at its original level (overall gain about 0.69).
- Music (`once_islas_bgm.wav`) is mastered about 22 dB louder than the ambience, so it plays at `bgmVolume = 0.14` (about 6 dB above the waves, which stay clearly audible).
- Seamless loop: the first and last 2 s of the music are faded when it is loaded, and the next play starts 2 s before the end so the two overlap.
- `U` mutes both. Muting stops playback; unmuting restarts it.
- macOS plays through `afplay`; web through an `HTMLAudioElement`, starting after the first click or key press.

## How to validate
**Manual**
1. Start the game: waves and birds are audible, with quiet music on top. The waves are never drowned out.
2. Listen through at least two music loops (the track is 30 s): there is no click, gap or jump at the loop point.
3. Press `U`: all sound stops. Press `U` again: it restarts.
4. On web, no sound plays until the first click or key press, and then it starts without an error in the console.
5. Run `flutter analyze lib/audio` to check the audio code has no warnings.
