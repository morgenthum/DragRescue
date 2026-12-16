# Changelog

This project follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Detect rejected window drags and optionally move the window using Accessibility.
- Show the last recovery result or the reason a drag was skipped.
- Offer separate settings for opening at login and enabling recovery at launch.
- Add an app icon, an About panel and English and German menus.
- Support Developer ID signing, local release packaging and optional Apple notarization.

### Fixed

- Delayed mouse event counters could cause DragRescue to miss a drag or stop midway.
- Automatic recovery now starts when the requested permission is granted and stops if access is revoked.

[Unreleased]: releases/v1.0.0.md
