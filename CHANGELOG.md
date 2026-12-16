# Changelog

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- Show the menu bar icon and menu labels when starting in Observe only mode.

## [1.0.0] - 2026-12-16

### Added

- Detect window drags rejected by macOS and optionally move the window using Accessibility.
- Show the last recovery result or the reason a drag was skipped.
- Offer separate settings for opening at login and enabling recovery at launch.
- Provide English and German menus, an app icon and an About panel.

### Fixed

- Delayed mouse event counters could cause DragRescue to miss a drag or stop midway.
- Automatic recovery now starts when permission is granted and stops when access is revoked.

[Unreleased]: https://github.com/morgenthum/DragRescue/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/morgenthum/DragRescue/releases/tag/v1.0.0
