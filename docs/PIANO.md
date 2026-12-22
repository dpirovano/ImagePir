# ImagePir: technology analysis and v1 plan

An image viewer for macOS inspired by FastStone Image Viewer. v1 is deliberately small: you open a photo, view it full screen, browse the folder, inspect it at 100% and read the capture data.

## 1. v1 requirements

| # | Requirement | Behavior notes |
|---|-------------|----------------|
| R1 | Full-screen opening | Double click in Finder / "Open With" / drag onto the Dock icon / command-line argument |
| R2 | Horizontal navigator at the top | Strip of thumbnails of the folder's files, click to jump, scroll wheel to scroll |
| R3 | EXIF panel on the right, auto-hiding | Appears when the mouse reaches the right edge or with the `I` key |
| R4 | Black background | Everywhere, also around the fitted image |
| R5 | Fit to screen + mouse zoom | Left button held = 100% on the point under the cursor; dragging moves the view; on release it returns to "fit" |
| R6 | All the main formats | JPEG, PNG, HEIC/HEIF, TIFF, GIF, BMP, WebP, AVIF, JPEG XL, PSD (composite), RAW (CR2/CR3, NEF, ARW, RAF, ORF, RW2, DNG…) |
| R7 | Overlay at the top left | Semi-transparent: name, size, format, pixels, capture date/time, camera, lens, aperture, shutter speed, ISO |

## 2. Options evaluated

| Option | Pros | Cons | Verdict |
|--------|------|------|---------|
| **Swift + AppKit (+ SwiftUI for the panels)** | Uses the system ImageIO/Core Image: HEIC, AVIF, JXL, RAW and EXIF "for free"; instant launch; efficient GPU and memory; full control of mouse events | macOS only (which is the goal) | **Chosen** |
| Pure SwiftUI | Less code for simple UIs | Fine-grained gestures (long press + drag with cursor mapping), borderless full screen and lists of thousands of thumbnails are more fragile and less performant | Only for secondary panels |
| Electron / Tauri | Familiar web stack, cross-platform | No RAW or (reliably) HEIC in the web engine; native libraries would be needed anyway; slow launch, lots of RAM | Discarded |
| Qt (C++/Python) | Cross-platform | Non-native look, RAW/HEIC via third-party libraries (LibRaw, libheif), licenses, heavy bundle | Discarded |
| C++ + LibRaw/libvips | Maximum control over RAW | Huge integration effort for a v1 | Possible future phase for RAW only |

### Why the native stack wins for this product

- **ImageIO** (`CGImageSource`) decodes all the R6 formats and reads the EXIF, TIFF, GPS, IPTC and maker dictionaries in a single call (`CGImageSourceCopyPropertiesAtIndex`).
- **Fast thumbnails and previews**: `CGImageSourceCreateThumbnailAtIndex` uses the embedded JPEG thumbnail or preview (essential for RAW, where the "fit to screen" preview arrives in a few milliseconds without developing the file).
- **Downsized decoding** (`kCGImageSourceThumbnailMaxPixelSize`): for the fitted view the image is decoded directly at screen resolution, not at 45 megapixels.
- **Core Image `CIRAWFilter`** for full-resolution RAW development when zooming to 100%.
- **Core Animation** (`CALayer`) to draw and move the image on the GPU: smooth zoom and pan at 120 Hz.

## 3. Technical choices

- **Language**: Swift 6 (strict concurrency), toolchain already installed (Swift 6.4).
- **Minimum system**: macOS 14 Sonoma (JPEG XL and recent ImageIO APIs). Open to change.
- **UI**: AppKit for the window, canvas and thumbnail strip; SwiftUI hosted in `NSHostingView` for the overlay and the EXIF panel (text, tables, transparency).
- **Build**: Swift Package Manager + the `scripts/make-app.sh` script that assembles `ImagePir.app` (Info.plist with the document types, icon, ad-hoc signature). Works with only the Command Line Tools present on the machine; Xcode is useful only for Instruments/visual debugging.
- **No sandbox** in v1 (it is not an App Store app): this way the app freely reads the whole folder of the opened file. If it ever goes to the App Store, security-scoped bookmarks are needed.
- **External dependencies**: none.

## 4. Architecture

```
Sources/ImagePir/
  App/
    main.swift                 NSApplication startup
    AppDelegate.swift          application(_:open:), CLI arguments, minimal menu
  Model/
    FolderModel.swift          list of the folder's image files, "natural" sort order, current index
    PhotoMetadata.swift        struct with already-formatted fields (f/2.8, 1/250 s, ISO 400…)
  Imaging/
    ImageLoader.swift          actor: screen-fitted and full-resolution decoding
    ImageCache.swift           in-memory LRU (current ± 2 preloaded)
    ThumbnailProvider.swift    background thumbnails with cancellation
    MetadataReader.swift       CGImageSource → PhotoMetadata + raw dictionaries for the panel
    SupportedTypes.swift       supported UTTypes (from CGImageSourceCopyTypeIdentifiers)
  UI/
    ViewerWindowController.swift  borderless full-screen window, keyboard
    ImageCanvasView.swift      CALayer, zoom/pan math, mouse events
    ThumbnailStripView.swift   horizontal NSCollectionView
    InfoOverlayView.swift      SwiftUI, top-left corner
    ExifPanelView.swift        SwiftUI, right side panel
  Printing/                    since 1.2.0
    PrintLayout.swift          settings and geometry of the photo on the sheet
    PrintPaper.swift           paper sizes with and without borders (Core Printing)
    PhotoPrintView.swift       the printed page
    PrintOptionsController.swift  ImagePir's section of the print panel
    PrintController.swift      print operation, remembered settings
Tests/ImagePirTests/           Swift Testing
scripts/make-app.sh
Resources/Info.plist, AppIcon.icns
```

Flow: `AppDelegate` receives the URL → `FolderModel` scans the folder and sets the index → `ImageLoader` decodes the image at screen size (embedded preview for RAW) → `ImageCanvasView` shows it; in parallel `MetadataReader` fills the overlay/panel and `ImageCache` preloads the neighbors.

## 5. Key behaviors in detail

### Zoom and pan (R5)
1. **Rest**: image fitted to the screen (never enlarged beyond 100% if smaller than the screen), centered on black.
2. **mouseDown**: switches to 100% keeping the same image point under the cursor. The enlarged fitted version is shown immediately (briefly blurry) and is replaced by the full-resolution one as soon as it is decoded (usually < 100 ms for JPEG; RAW files are developed with `CIRAWFilter` and cached).
3. **mouseDragged**: FastStone-style pan, i.e. the cursor position on screen maps proportionally to the position in the image, so crossing the screen covers the whole photo without having to "drag" several times.
4. **Scroll wheel with the button held**: changes the zoom level (50%…400%) around the cursor.
5. **mouseUp**: returns to "fit", with a short animation.

> To be confirmed: "hold and scroll to zoom while moving the view". I read it as dragging to pan at 100% and using the scroll wheel to change the zoom. Both can be supported.

### Navigator (R2)
- Strip about 110 pt tall, semi-transparent over the image; appears when the mouse reaches the top edge (as in FastStone) or stays fixed with the `T` key.
- Thumbnails loaded lazily only for the visible cells, with cancellation while scrolling: handles folders with thousands of files.
- The current thumbnail is highlighted and stays centered.

### EXIF panel (R3)
- About 320 pt wide, slides in from the right; opens when the mouse reaches the right edge or with `I`.
- Sections: File (path, size, creation and modification dates, type), Image (pixels, depth, color profile, orientation), Capture (body, lens, focal length and 35 mm equivalent, aperture, shutter speed, ISO, compensation, flash, metering mode), GPS, IPTC, and finally the raw "All tags".

### Overlay (R7)
- White text on a black box at 45% opacity, with rounded corners; moves below the strip when the strip is visible; hidden/shown with `F`.
- Lines, for example: `DSC_1234.NEF · 24.3 MB · NEF` / `6048 × 4024` / `12/10/2026 14:32:05` / `Nikon Z6 II · NIKKOR Z 24-70mm f/4 S` / `f/5.6 · 1/250 s · ISO 200`.

### Keyboard (v1)
`→` `Space` next · `←` `Backspace` previous · `Home`/`End` first/last · `I` EXIF panel · `T` navigator · `F` overlay · `Esc` quit

## 6. Performance (the purpose of the product)

- Target: next image in < 50 ms if preloaded, < 150 ms cold for a 24 MP JPEG; cold app launch in < 0.5 s.
- Preload current ± 2 in the direction of navigation; cancellation of outdated tasks when scrolling fast (key held down).
- LRU cache with a memory limit; full resolution is kept only for the current image.
- EXIF orientation applied at decode time (`kCGImageSourceCreateThumbnailWithTransform`).
- Color management: the embedded profile is kept; Core Animation converts it for the monitor (including Display P3/HDR).

## 7. Milestones

| Milestone | Content | Verifiable outcome |
|-----------|---------|--------------------|
| M1 Skeleton ✅ | SPM package, `make-app.sh`, black full-screen window, opening from Finder and CLI, fitted image, arrow keys to navigate | `open -a ImagePir photo.jpg` shows the photo and the arrows browse the folder |
| M2 Zoom/pan ✅ | Zoom and pan math, asynchronous full resolution, scroll wheel | Click and drag explore a 45 MP file without stutter |
| M3 Overlay ✅ | `MetadataReader`, `PhotoMetadata` and its formatting, overlay | Correct data on test JPEG, HEIC and RAW |
| M4 Navigator ✅ | Lazy thumbnail strip, auto-hide | Smooth with a 2,000-file folder (not yet tried with 2,000 files) |
| M5 EXIF panel ✅ | Auto-hiding panel with all the sections | |
| M6 Formats and performance ✅ | RAW with `CIRAWFilter`, preload, cache, measurements with `os_signpost` | §6 targets met |
| M7 Polish ✅ | Icon, document types for "Open With", error handling (corrupt files, empty folder, deleted file) | `.app` ready for daily use |
| M8 Zoom and bar ✅ | Pinch to zoom and two-finger pan, bottom bar (zoom presets, RAW twin filter), names under the thumbnails | |
| M9 Languages ✅ | Interface in the system language with English fallback; 15 European languages (`.lproj` in the bundle) | |
| M10 Menu ✅ | Menu button in the bar (or M): modal with sections on the left and content on the right; display settings (RAW twin filter) and about | |
| M11 Updates ✅ | Check for the latest GitHub release (once a day or on request) and verified download of the zip, in the Updates section of the menu | A 1.0.2 copy finds, downloads and shows 1.0.3 in the Finder |
| M12 Printing ✅ | macOS print panel (all the driver's options) with an ImagePir section for size, borders and position; borderless paper sizes through Core Printing | Panel and preview tried with a borderless and a non-borderless printer; page checked as PDF. Not yet tried on paper |

### Measurements after M6 (MacBook, files read from the photo disk, warm cache)

| File | First image on screen | Sharp at full screen | Full resolution |
|------|-----------------------|----------------------|-----------------|
| Sony A7R IV ARW (61 MP, embedded preview 1616 px) | ~25 ms (preview) | ~600 ms (Core Image) | ~1.15 s |
| Nikon Z6 III NEF (24 MP, full-resolution preview) | ~150 ms | same | ~80 ms |
| Canon R7 CR3 (32 MP, full-resolution preview) | ~90 ms | same | ~105 ms |
| 36 MP JPEG | ~205 ms | same | ~125 ms |

With preloading (two photos in the direction of travel and one behind) the next photo is usually already ready when you press the key. The first file read cold from disk can take a few seconds: it depends on the disk, not on the decoding.

## 8. Tests

- **Unit** (Swift Testing): EXIF formatting (fractional shutter speeds, apertures, dates with time zone), natural sort order (`IMG_2` before `IMG_10`), zoom/pan math (point under the cursor unchanged, edge limits).
- **Samples**: a local, unversioned `TestImages/` folder with one file per format, including at least one RAW per brand.
- **Manual**: Retina and external monitor, huge folder, images smaller than the screen, very wide panoramas, portrait photos with EXIF orientation.

## 9. Open points

1. Is macOS 14 acceptable as the minimum system?
2. Should the navigator always be visible or appear at the edge as in FastStone (proposal)?
3. Should the scroll wheel **without** the button held go to the next photo (as in FastStone) or zoom?
4. Out of scope for v1, but to keep in mind in the architecture: trash/rename, lossless rotation, slideshow, side-by-side comparison, sorting by date, filters.
