<img src="Resources/DragRescue.svg" width="96" align="right" alt="">

# DragRescue

A macOS menu bar app that moves stuck windows when WindowServer rejects a title bar drag.

**macOS 27.2+ · Apple silicon**

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/dragrescue-dark.png">
  <img src="docs/dragrescue-light.png" width="820" alt="DragRescue menu in Observe only mode alongside settings for opening at login and enabling automatic recovery at launch.">
</picture>

## Get started

1. Unzip the [release](https://github.com/morgenthum/DragRescue/releases) or build from source. Move `DragRescue.app` to **Applications** and open it.
2. DragRescue starts in **Observe only**. If **Matches** increases when a window gets stuck, DragRescue recognized the failure.
3. Choose **Enable automatic recovery…** in the menu bar, grant Accessibility access and try dragging again.

Release the mouse button or press Escape to stop. **Settings** lets you open DragRescue at login and enable recovery at launch.

## Build from source

Requires Xcode or the Xcode Command Line Tools.

```sh
./test.sh && ./build.sh
```

The app is in `build/DragRescue.app`.

[Changelog](CHANGELOG.md) · [MIT](LICENSE-MIT) or [Apache-2.0](LICENSE-APACHE)
