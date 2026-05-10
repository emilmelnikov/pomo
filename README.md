# Pomo

A tiny SwiftUI Pomodoro timer that lives in the macOS menu bar.

The app icon lives in `Assets/AppIcon`, with `source.png` as the editable source image and `icon.icns` as the bundled macOS icon.

Pomodoro and break durations can be adjusted from the menu bar UI with `-30m`, `-5m`, `-1m`, `+1m`, `+5m`, and `+30m` controls. The app remembers the selected values between launches.

The menu also shows a small session counter for completed pomodoros.

## Run

Build the app bundle:

```sh
scripts/build-app.sh
```

Open it:

```sh
open .build/Pomo.app
```

The `.app` bundle is required for clickable macOS notifications. Running with `swift run pomo` starts the menu bar UI, but macOS will not provide notification authorization to a bare SwiftPM executable.
