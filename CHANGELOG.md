# Changelog

All notable changes to ImagePir. Versions follow `MAJOR.MINOR.PATCH`.
Each section below is used as-is for the GitHub release notes (see `scripts/make-release.sh`).

## [1.2.0] - 2026-12-22

- Printing: press P or ⌘P, or use the new Print button in the bottom bar, to print the photo on
  screen at full resolution, with a live preview. The macOS print panel brings every option of your
  printer: paper size and type, quality, tray, color, copies, presets.
- ImagePir's own section of the panel sets the photo's size (fit, fill or 10–400%), borders
  (borderless if the printer supports it, the printer's minimum, or in millimeters) and position on
  the sheet. It shows the printed size and resolution, and warns when the resolution is low.

## [1.1.0] - 2026-12-21

- Updates: once a day ImagePir asks GitHub whether there is a new version and offers to download it.
  The download is verified and shown in the Finder. You can turn the automatic check off, check
  whenever you like, or skip a version from Menu › Updates.
- New menu (Menu button in the bottom bar, or press M) with display settings, updates and
  information about the app.
- Fixed: a click on an empty part of the bottom bar no longer zooms the photo and leaves it stuck,
  which made the zoom buttons stop responding.

## [1.0.3] - 2026-12-11

- Universal app: runs natively on both Apple Silicon and Intel Macs.
- ImagePir is now free software under the GNU General Public License v3 (GPL-3.0).
  The license text is included in the download and inside the app.
- Copyright and license shown in "About ImagePir".

## [1.0.2] - 2026-12-07

- The interface follows the macOS language, with English as fallback.
- 15 languages: English, Italian, French, German, Spanish, Portuguese, Dutch, Polish,
  Swedish, Danish, Norwegian, Finnish, Czech, Greek, Ukrainian.
- Permission prompts are translated too.

## [1.0.1] - 2026-12-07

- Trackpad pinch for free zoom around your fingers; when zoomed, two fingers pan the image.
  Zooming out below the fitted view returns to fit-to-screen.
- Bottom bar that appears at the bottom edge (press B to pin it): Reset zoom, Fit, 100%, 200%,
  current zoom and the "Open RAW with twin JPG" option to skip RAW files that have a JPG/HEIC
  with the same name.
- File name under each thumbnail in the top strip.

## [1.0.0] - 2026-12-06

First release.

- Full-screen viewer on black; browse the whole folder with keyboard and mouse wheel.
- Hold the mouse button to zoom to 100% on the clicked point, move to pan, release to go back.
- Thumbnail strip (top edge), EXIF panel (right edge), info overlay (top left).
- Fast RAW display: embedded preview first, then the full-quality macOS development.
- Background decoding, preloading of neighbouring photos and a cache of recent ones.
- Folder auto-refresh when files are added, removed, renamed or overwritten.
