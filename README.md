# InputSourceMarker

A macOS menu bar app that shows a floating HUD with the current input source name when you switch input methods or focus on a new text field.

## Features

- lives in the menu bar, no Dock icon.
- Requests Accessibility permissions to track focus.
- Shows a transparent HUD near the caret/focused input box.
- HUD automatically fades out after 1 second.
- Built with Swift and Carbon/Accessibility APIs.

## How to Build and Run

1. Open Terminal in the project directory.
2. Run `swift build`.
3. Run the executable:
   ```bash
   ./.build/debug/InputSourceMarker
   ```

## Requirements

- macOS 13.0 or later.
- Accessibility permissions (the app will prompt you on first run).
