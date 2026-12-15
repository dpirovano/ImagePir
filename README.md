# ImagePir

A fast, full-screen image viewer for macOS, inspired by FastStone Image Viewer.
Plan and architecture: [docs/PIANO.md](docs/PIANO.md) (in English).

## Requirements

- macOS 14 or later
- Swift 6 (the Command Line Tools are enough: `xcode-select --install`)

## Build and run

```bash
scripts/make-app.sh            # creates build/ImagePir.app (release, universal Apple Silicon + Intel)
open -a build/ImagePir.app ~/Pictures/photo.jpg
```

The app is a universal binary: the script builds once for `arm64` and once for `x86_64` (the Command Line Tools are enough) and merges them with `lipo`. To build only for the Mac you are using, which is faster: `IMAGEPIR_ARCHS=arm64 scripts/make-app.sh`.

With no arguments the app asks for a photo or a folder. After the first build ImagePir shows up in Finder → right click → "Open With".

ImagePir watches the open folder: if you add, delete or rename files, or if another program saves over the photo you are looking at, the view updates by itself.

The first time you open a photo in Desktop, Documents, Downloads, or on an external or network disk, macOS asks for permission to read the folder. Because the app is only signed locally, the prompt may come back after every new build. If you deny permission, ImagePir shows only the file you opened.

The icon is regenerated with `swift scripts/make-icon.swift` (writes `Resources/AppIcon.icns`).

```bash
swift test --scratch-path ~/Library/Caches/ImagePir/build   # unit tests
```

The project lives in a folder synced by iCloud, so the build uses a folder outside the project (`~/Library/Caches/ImagePir/build`); otherwise iCloud adds attributes to the files that make code signing fail.

The RAW tests run only if `IMAGEPIR_TEST_IMAGES` points to a folder with RAW files (symbolic links are fine: RAW files are not stored in the repository):

```bash
IMAGEPIR_TEST_IMAGES=~/path/to/raw-folder swift test --scratch-path ~/Library/Caches/ImagePir/build
```

For load times, Instruments → Points of Interest / os_signpost shows the "decode" and "full resolution" intervals (subsystem `io.github.dpirovano.ImagePir`).

If building the tests reports "plugin for module 'TestingMacros' not found" on every file, there is usually an ordinary compile error hidden among those messages: filter them out (`swift test … 2>&1 | grep error: | grep -v TestingMacros`) to find it. Crashes of the plugin have also been reported with `@Test(arguments:)` used with tuples, so prefer a `for` loop inside a regular test.

## Mouse

| Gesture | Action |
|---------|--------|
| Hold the left button | zoom to 100% on the clicked point |
| Hold and move | pan the view: from one edge of the fitted photo to the other you cover the whole image |
| Hold and scroll wheel | change the zoom (from fit-to-screen up to 800%) |
| Release | back to fit-to-screen |
| Scroll wheel | next / previous photo |
| Trackpad pinch | free zoom around your fingers; the zoom stays until you change it (below the fitted view it returns to fit-to-screen) |
| Two fingers when zoomed | pan the image |
| Mouse at the top edge | shows the thumbnail strip with each file's name (click to open, scroll wheel to scroll it) |
| Mouse at the bottom edge | shows the bottom bar: Reset zoom, Fit, 100%, 200%, current zoom and the "Open RAW with JPEG twin" checkbox (when unchecked, browsing the folder skips RAW files that have a JPEG or HEIC with the same name) |
| Mouse at the right edge | shows the EXIF panel (file, image, capture, location, IPTC, all tags) |

## Keys

| Key | Action |
|-----|--------|
| → ↓ Space Page Down | next photo |
| ← ↑ Backspace Page Up | previous photo |
| Home / End | first / last |
| F | show / hide the info overlay at the top left |
| T | pin / unpin the thumbnail strip |
| I | pin / unpin the EXIF panel on the right |
| B | pin / unpin the bottom bar |
| ⌘O | open |
| Esc, ⌘Q | quit |

## Languages

ImagePir uses the macOS language (System Settings › General › Language & Region, also per app) and, if it is not among the available ones, English. Included languages: English, Italian, French, German, Spanish, Portuguese, Dutch, Polish, Swedish, Danish, Norwegian, Finnish, Czech, Greek, Ukrainian.

The translations are in `Resources/<language>.lproj/` (`Localizable.strings` for the interface, `InfoPlist.strings` for the permission texts); the keys are the English text. To try another language without changing the system one:

```bash
open -n build/ImagePir.app --args -AppleLanguages '(de)'
```

## Publishing a new version

1. Update `CFBundleShortVersionString` (and increment `CFBundleVersion`) in `Resources/Info.plist`.
2. Add the `## [x.y.z] - date` section at the top of [CHANGELOG.md](CHANGELOG.md).
3. `scripts/make-release.sh` → in `dist/x.y.z/` you get the zip (app + `LICENSE.txt`), the `.sha256` file and `release-notes.md`.
4. Create the `vx.y.z` tag and the GitHub release with those files (see the release notes).

## License

ImagePir is free software: you can redistribute it and/or modify it under the terms of the
GNU General Public License version 3 as published by the Free Software Foundation.
It is distributed in the hope that it will be useful, but **without any warranty**. Full text in [LICENSE](LICENSE).

© 2026 Daniele Pirovano · contact: imagepir@alpenglow.it
