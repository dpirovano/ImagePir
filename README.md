# ImagePir

Visualizzatore di immagini per macOS, veloce e a schermo intero, ispirato a FastStone Image Viewer.
Piano e architettura: [docs/PIANO.md](docs/PIANO.md).

## Requisiti

- macOS 14 o successivo
- Swift 6 (bastano i Command Line Tools: `xcode-select --install`)

## Compilare e avviare

```bash
scripts/make-app.sh            # crea build/ImagePir.app (release)
open -a build/ImagePir.app ~/Pictures/foto.jpg
```

Senza argomenti l'app chiede una foto o una cartella. Dopo la prima compilazione ImagePir compare in Finder → clic destro → "Apri con".

```bash
swift test                     # test unitari
```

## Tasti

| Tasto | Azione |
|-------|--------|
| → ↓ Spazio PagGiù | foto successiva |
| ← ↑ Backspace PagSu | foto precedente |
| Home / Fine | prima / ultima |
| ⌘O | apri |
| Esc, ⌘Q | esci |
