# Controls - plan

- `lib/main.dart` `_handleKeyEvent` decides which keys apply: help panel, montage lock, drone lock, then global keys, then the current mode's controller.
- Dash: `PlayerController.handleKeyEvent`, `setTouchMove`, `setRunMode`.
- Boat: `VintaController.handleKeyEvent`, `setTouchControls`.
- Drone: `DroneCameraController.handleKeyEvent`.
- Montage: input is blocked in `main.dart`; only `Esc` calls `_exitMontageWithFade`.
- The help panel list is the `_sections` table in `_ControlsHelpPanel`; keep it in step with this spec.
