# Changelog

## 1.0.0 (2026-11-26)

- Four small black rounded corners on every attached display — top and bottom.
- Fixed circular radius (14 pt default), configurable via `DISPLAY_CORNERS_RADIUS`.
- One pinned overlay per display: `canJoinAllSpaces` + `stationary`, level `.screenSaver`.
- Click-through, no Dock icon, excluded from screenshots/recordings/screen sharing.
- Event-driven, no timers: idle CPU ≈ 0.
- Full-screen apps hide the overlay on their own display; corners return on exit.
- Private WindowServer APIs are optional with a public fallback.
- LaunchAgent with `KeepAlive`/`RunAtLoad` (auto-restart after crash / `kill -9`).
- Debug mode with bright pink corners, plus a 14-assertion self-check script.
- DMG and tarball release artifacts.
