# InputSourceMarker

A macOS menu bar app that shows a floating HUD with the current input source name when you switch input methods or focus on a new text field.

## Features

- lives in the menu bar, no Dock icon.
- Requests Accessibility permissions to track focus.
- Shows a black HUD with white text near the caret/focused input box.
- Automatically switches to the configured default input source when you switch apps.
- Writes detailed debug logs for app activation, default input switching, focused window/AX role detection, and HUD show/hide reasons.
- Stages an app icon from `Resources/AppIcon.icns` into the local app bundle.
- HUD automatically fades out after a short confirmation interval.
- Built with Swift and Carbon/Accessibility APIs.

## Configuration

The app loads TOML configuration from the first existing path below:

1. `INPUT_SOURCE_MARKER_CONFIG`
2. `~/.config/inputsourcemarker/config.toml`
3. `config/input-source-marker.toml` in this project

Default project configuration:

```toml
[general]
auto_switch_default_on_app_activation = true
default_input_source_id = "com.tencent.inputmethod.wetype.pinyin"
# default_input_mode_id = ""
```

`default_input_mode_id` is optional and is tried before `default_input_source_id`.

## How to Build and Run

1. Open Terminal in the project directory.
2. Run the project launcher:
   ```bash
   ./script/build_and_run.sh --verify
   ```
   The script builds the SwiftPM target, stages `dist/InputSourceMarker.app`,
   launches it as a menu bar app, and verifies the process is running.

3. To inspect runtime decisions:
   ```bash
   ./script/build_and_run.sh --logs
   ```
   Logs include non-default input source switching, detected app/window, focused
   AX role/subrole, caret detection method, and the exact HUD show/hide reason.
   The same app-specific lines are also appended to
   `~/Library/Logs/InputSourceMarker/debug.log`.

## Requirements

- macOS 13.0 or later.
- Accessibility permissions (the app will prompt you on first run).
