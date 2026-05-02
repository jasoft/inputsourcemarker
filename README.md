# InputSourceMarker

A macOS menu bar app that shows a floating HUD with the current input source name when you switch input methods or focus on a new text field.

## Features

- lives in the menu bar, no Dock icon.
- Requests Accessibility permissions to track focus.
- Shows a black HUD with white text near the caret/focused input box.
- HUD automatically fades out after a short confirmation interval.
- Built with Swift and Carbon/Accessibility APIs.

## How to Build and Run

1. Open Terminal in the project directory.
2. Run the project launcher:
   ```bash
   ./script/build_and_run.sh --verify
   ```
   The script builds the SwiftPM target, stages `dist/InputSourceMarker.app`,
   launches it as a menu bar app, and verifies the process is running.

## Requirements

- macOS 13.0 or later.
- Accessibility permissions (the app will prompt you on first run).
