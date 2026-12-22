# ImagePir — Base document for the promotional website

Software version described: **1.2.0** (December 2026).
Purpose of the document: give an AI agent (or a web designer) everything needed to build the ImagePir website without having to read the code. All the features listed are **actually present** in the app; section 9 lists what is **not** there, so as not to promise anything false.

---

## 1. In one sentence

**ImagePir is a very fast, full-screen photo viewer for Mac: open a photo and browse the whole folder without waiting, even with RAW files, zoom to 100% with one click and read the capture data when you need it.**

Declared inspiration: FastStone Image Viewer (on Windows), designed natively for macOS.

### Possible slogans (to choose/adapt)
- "See your photos. Instantly."
- "The photo, full screen. Nothing else."
- "From RAW to screen in an instant."
- "The photo viewer macOS doesn't have."

## 2. Who it is for

- **Photographers** (amateur and professional) who shoot RAW and have to go through hundreds of shots to pick the best ("culling").
- **Anyone checking sharpness**: immediate 100% zoom to verify focus and detail.
- **Anyone who wants to read EXIF data** (lens, aperture, shutter speed, ISO…) without opening a heavy editor.
- **Anyone** who finds Preview/Photos slow or cumbersome for browsing image folders.

## 3. What makes it different (the 5 strengths)

1. **Speed.** Decoding off the interface thread, preloading of neighboring photos and a cache: the next photo is usually already ready when you press the key.
2. **RAW out of the box, no plugins.** Uses the macOS development engines: shows the embedded preview immediately, then replaces it with the full-quality development.
3. **Zoom designed for checking photos.** Hold the mouse button = 100% on the point you are looking at; release = back to the full view.
4. **An interface that disappears.** The whole screen is the photo on a black background; thumbnails, bar and data appear only when you move the mouse to the edge.
5. **Lightweight, private and free.** No external dependencies, no account, no data collection. The only internet connection is the update check on GitHub, which can be turned off. Free software under the GNU GPL v3: the source code is public.

## 4. Features in detail

### 4.1 Opening and navigation
- Opens from **Finder** (double click or "Open With"), by dragging files or folders onto the **Dock** icon, from the **command line** or with **⌘O**.
- Opens either a **single photo** or a **whole folder**.
- Opens **full screen on a black background**, also around photos smaller than the screen.
- Browse the folder: **arrows, Space, Backspace, Page Up/Page Down, mouse scroll wheel**; **Home/End** for the first/last photo.
- "Natural" sort order as in Finder (`IMG_2` comes before `IMG_10`).
- **Automatic refresh**: if you add, delete or rename files in the folder, or if another program saves over the photo you are looking at, the view updates by itself. If the current photo disappears, it moves to the neighboring one.
- Error handling: an empty folder or an unreadable or damaged file shows a clear message instead of freezing.

### 4.2 Supported formats
All the formats the Mac can read, including:
- **Common:** JPEG, PNG, GIF, BMP, TIFF
- **Modern:** HEIC/HEIF, WebP, AVIF, JPEG XL
- **Photoshop:** PSD (composite image)
- **Camera RAW:** Canon (CR2, CR3), Nikon (NEF), Sony (ARW), Fujifilm (RAF), Olympus (ORF), Panasonic (RW2), Adobe DNG and others supported by macOS. Tested with real files from Sony A7R IV, Nikon Z6 III, Canon R7.

> Note for the copywriter: the exact list of RAW formats depends on the user's macOS version. Avoid promising "all cameras".

### 4.3 Zoom and panning (the heart of the app)
- **Initial view: fit to screen**, always.
- **Hold the left button** → zoom to **100%** exactly on the clicked point.
- **While holding, move the mouse** → you move around the image: from the left edge to the right edge of the screen you cover the whole width of the photo, without having to "drag" several times.
- **While holding, turn the scroll wheel** → you change the zoom, from the fitted view up to **800%**.
- **Release the button** → short animation and you return to the fitted view.
- **Trackpad pinch** → free zoom around your fingers; the zoom **stays** until you change it. Going below the fitted view automatically returns to "fit to screen".
- **Two fingers on the trackpad** when zoomed → you move the image.
- **Bottom bar** with buttons: **Reset zoom, Fit, 100%, 200%** and a current zoom indicator.
- While the full-resolution version is being prepared, the enlarged fitted one is shown immediately: the zoom never "freezes" waiting.
- Photo orientation (portrait/landscape, EXIF) is applied automatically.
- Correct color management: the embedded profile is respected and converted for the monitor (including Display P3).

### 4.4 Thumbnail strip (top)
- Appears **when the mouse reaches the top edge**; disappears when you move away.
- **T key** to keep it always visible (the choice is remembered).
- Each thumbnail has the **file name** below it.
- **Click** a thumbnail to open that photo; **scroll wheel** to scroll the strip.
- The thumbnail of the current photo is highlighted.
- Thumbnails are created only for the visible ones, with cancellation of outdated jobs: it handles very large folders.

### 4.5 EXIF data panel (right)
- Appears **when the mouse reaches the right edge**; **I key** to pin it (choice remembered).
- Does not steal the keyboard: the arrows keep changing photo.
- Organized sections:
  - **File:** name, folder, size, type, creation and modification dates
  - **Image:** pixels, color depth, color model and profile, orientation, resolution, software
  - **Capture:** date and time, camera, lens, focal length (and 35 mm equivalent), aperture, shutter speed, ISO, exposure compensation, exposure program, metering, flash, white balance, body and lens serial numbers
  - **Location:** latitude, longitude, altitude (from GPS, if present)
  - **IPTC:** author, copyright, title, caption, keywords, city, country
  - **All tags:** the complete raw list of every metadata item present in the file, for those who want every detail.

### 4.6 Overlaid information (top left)
- Semi-transparent box with: **name, size, format, dimensions in pixels, date/time, camera, lens, aperture, shutter speed, ISO**.
- **F key** to show/hide it (choice remembered). It moves by itself below the thumbnail strip when the strip is visible.

### 4.7 Bottom bar
- Appears at the bottom edge of the screen; **B key** to pin it.
- Contains the zoom controls, the **Print** button (see 4.12) and the **Menu** button (also the **M key**), which opens a box with the sections on the left and the content on the right.
- **Menu › Display settings:** **"Open RAW with JPEG twin"** option: if you turn it off, browsing the folder skips RAW files that have a JPEG or HEIC with the same name — useful for those who shoot RAW+JPEG and do not want to see every photo twice.
- **Menu › Updates:** automatic check once a day (can be turned off) or with "Check now"; if there is a new version it downloads it, verifies its integrity and shows it in the Finder, ready to replace the old one.
- **Menu › About:** version, license, source code and contact.

### 4.8 Languages
The interface **automatically follows the macOS language** (English if the language is not available). **15 languages:** English, Italian, French, German, Spanish, Portuguese, Dutch, Polish, Swedish, Danish, Norwegian, Finnish, Czech, Greek, Ukrainian.
→ The website should ideally be in at least **Italian and English**.

### 4.9 Performance (real data measured on a MacBook)

| File | First image on screen | Sharp at full screen | Full resolution (100%) |
|------|-----------------------|----------------------|------------------------|
| Sony A7R IV RAW (61 MP) | ~25 ms (preview) | ~0.6 s | ~1.15 s |
| Nikon Z6 III RAW (24 MP) | ~150 ms | same | ~80 ms |
| Canon R7 CR3 RAW (32 MP) | ~90 ms | same | ~105 ms |
| 36 MP JPEG | ~205 ms | same | ~125 ms |

How it does it (for the "technology" section, in plain language):
- Photos are decoded **in the background**, never blocking the interface.
- **Preloads** 2 photos in the direction you are going and 1 behind; keeps the last 7 in memory.
- If you scroll quickly, it **cancels** jobs that have become useless.
- Drawing accelerated by the **GPU**.

> Note: these are measurements with a warm cache; the first cold read from disk can take a few seconds and depends on the disk. Present the numbers as "measured examples", not as a guarantee.

### 4.10 Privacy and security
- **No account, no telemetry, no ads.** The only internet connection is to GitHub, to look for and download updates: at most one automatic check a day, which can be turned off.
- **Never modifies your photos**: it is only a viewer (read-only).
- Asks macOS for permission only to read the folders you open (Desktop, Documents, Downloads, external disks, memory cards, network disks). If you deny it, it shows only the opened file.

### 4.11 License
- **Free software under the GNU General Public License v3 (GPL-3.0)**, with no warranty. Anyone can use, study, modify and redistribute it under the terms of the license.
- The license text is included in the download (`LICENSE.txt`) and inside the app; copyright and license also appear in "About ImagePir".
- Copyright: © 2026 Daniele Pirovano. Contact: imagepir@alpenglow.it.

### 4.12 Printing (since 1.2.0)
- **P**, **⌘P** or the Print button: prints the photo on screen at full resolution, with a live preview.
- Uses the macOS print panel, so **every option of the printer's driver** is there: paper size and type, quality, tray, color, copies, presets. Which ones appear depends on the printer.
- ImagePir adds the photo layout: **fit, fill or custom size**, **borderless** (if the printer supports it), minimum or custom borders, position on the sheet, printed size in cm and resolution, with a warning when it is too low.

## 5. Shortcuts (table ready for a "Guide" page)

### Mouse and trackpad
| Gesture | Action |
|---------|--------|
| Hold the left button | 100% zoom on the clicked point |
| Hold and move | pan the view |
| Hold + scroll wheel | change the zoom (up to 800%) |
| Release | back to "fit to screen" |
| Scroll wheel | next / previous photo |
| Pinch (trackpad) | free zoom |
| Two fingers (when zoomed) | move the image |
| Mouse at the **top** edge | thumbnail strip |
| Mouse at the **bottom** edge | zoom bar, Print and Menu buttons |
| Mouse at the **right** edge | EXIF panel |

### Keyboard
| Key | Action |
|-----|--------|
| → ↓ Space Page Down | next photo |
| ← ↑ Backspace Page Up | previous photo |
| Home / End | first / last photo |
| F | show/hide the info at the top left |
| T | pin/unpin the thumbnail strip |
| I | pin/unpin the EXIF panel |
| B | pin/unpin the bottom bar |
| M | open/close the menu |
| P or ⌘P | print the photo |
| ⌘O | open photo or folder |
| Esc | closes the menu if it is open, otherwise quits |
| ⌘Q | quit |

## 6. Technical requirements
- **macOS 14 (Sonoma) or later.**
- **Universal app**: runs natively on both Apple Silicon and Intel Macs (since 1.0.3).
- App size: to be measured on the final package (not yet recorded).
- Category: Photography.

## 7. Distribution status
The repository includes `scripts/make-release.sh`, which prepares the download package: a **universal** `ImagePir-<version>.zip` (app + `LICENSE.txt`), its **SHA-256** checksum and the release notes taken from `CHANGELOG.md`. The package is distributed through **GitHub Releases**. The app is signed only locally (ad-hoc), **not notarized by Apple**, not on the App Store, not sandboxed. The code is on GitHub: `https://github.com/dpirovano/ImagePir` (current version 1.2.0).

The **1.2.0 release is published** on GitHub Releases: the site's "Download" button can link to it.

Because the app is not notarized, on first launch macOS may say it cannot verify it. The site needs a mini-guide "How to open the app the first time": System Settings › Privacy & Security › **Open Anyway**. Also show the SHA-256 and how to verify it (`shasum -a 256 -c ImagePir-<version>.zip.sha256`).

Distribution options still open:
- **Notarized download:** signing with an Apple Developer ID + notarization would remove the warning (not done today).
- **Mac App Store:** requires sandboxing and additional technical work (folder access with "security-scoped bookmarks").
- **Build it yourself** from the source (technical audience): already possible, see the README.

**Price and license:** decided. ImagePir is **free** and **open source under the GPL-3.0** (since 1.0.3; before it the repository had no license file). Say it clearly on the site.

## 8. Recommended site structure

One main page (one-page) + support pages:

1. **Hero:** title + slogan, one-line subtitle, "Download for macOS" button, screenshot/video of the app full screen with the thumbnail strip.
2. **The 5 strengths** (section 3) with icons.
3. **Zoom demo:** short video/GIF "hold → 100% → release". It is the most distinctive feature.
4. **For RAW photographers:** instant preview, full-quality development, "RAW with JPEG twin" option.
5. **The disappearing interface:** three screenshots showing the three edges (thumbnails at the top, bar at the bottom, EXIF on the right).
6. **EXIF data:** screenshot of the panel with the sections.
7. **Supported formats:** grid of badges (JPEG, PNG, HEIC, WebP, AVIF, JXL, PSD, RAW…).
8. **Performance:** the section 4.9 table in simplified form.
9. **Printing:** screenshot of the print panel with the ImagePir section (section 4.12).
10. **Languages:** badges with the 15 languages.
11. **Privacy:** "No account. No tracking. Online only for updates, if you want. It doesn't touch your photos."
12. **Shortcuts:** table (section 5), possibly as a "Guide" page.
13. **Requirements (macOS 14+, Apple Silicon and Intel) + Download + FAQ + link to GitHub.**
14. **Footer:** contacts (imagepir@alpenglow.it), license (GPL-3.0, link to the full text), privacy.

### Suggested FAQ
- *Does it modify or delete my photos?* No, it is only a viewer.
- *Does it work with my camera's RAW files?* With those supported by macOS; Sony, Nikon, Canon tested.
- *Why does macOS warn me when I open it?* The app is not notarized by Apple yet: open System Settings › Privacy & Security and click **Open Anyway** (section 7).
- *Is it free?* Yes. It is free software under the GNU GPL v3, and the source code is public on GitHub.
- *Does it run on Intel Macs?* Yes, the app is universal: Apple Silicon and Intel.
- *Does it work on Windows/iPhone?* No, Mac only.
- *How do I switch from a RAW to the twin JPEG?* Option in Menu › Display settings.
- *Does it collect data?* No.
- *Can I print?* Yes, one photo per sheet, with all the options of your printer and, if it supports it, borderless.

### Tone and style
- Direct, sober tone, a tool for photographers: few adjectives, concrete facts, numbers.
- Aesthetic consistent with the app: **black background**, light text, the photo always the protagonist, minimal animations. Use the app's real icon (`Resources/AppIcon.icns`).
- The **real screenshots** must be taken from the app itself (not yet in the repository): at least 4 images are needed (full view, open thumbnails, EXIF panel, zoom at 100%) and ideally a short recording of the zoom.

## 9. What ImagePir does NOT do (do not promise on the site)
- It is not an editor: no editing, retouching, cropping, filters or saved rotation.
- It does not delete, move or rename files; it has no trash.
- No slideshow, side-by-side comparison, star ratings/labels, custom sorting or search.
- No export/format conversion, no sharing. It prints one photo per sheet: no contact sheets.
- No video support.
- It does not develop RAW with adjustments (it shows the macOS default development).
- macOS only: no Windows, Linux, iOS.
- No map: GPS coordinates are shown as text.
- No cloud sync or account.

*(The internal plan lists as future ideas: trash/rename, lossless rotation, slideshow, side-by-side comparison, sorting by date, filters. They are not commitments: do not announce them on the site.)*

## 10. Quick reference data

| Item | Value |
|------|-------|
| Name | ImagePir |
| Version | 1.2.0 |
| Platform | macOS 14+, universal (Apple Silicon + Intel) |
| Technology | Swift 6, AppKit/SwiftUI, ImageIO, Core Image; no external dependencies |
| Bundle ID | io.github.dpirovano.ImagePir |
| Repository | https://github.com/dpirovano/ImagePir |
| Interface languages | 15 |
| Maximum zoom | 800% |
| Photos in cache | 7 |
| License | GNU GPL v3 (free software) |
| Automated tests | 110 unit tests in 16 suites, in the repository |
