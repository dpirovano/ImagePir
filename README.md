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
swift test --scratch-path ~/Library/Caches/ImagePir/build   # test unitari
```

Il progetto sta in una cartella sincronizzata da iCloud: per questo la compilazione usa una cartella fuori dal progetto (`~/Library/Caches/ImagePir/build`), altrimenti iCloud aggiunge attributi ai file che fanno fallire la firma.

Nei test non usare `@Test(arguments:)` con tuple: con i Command Line Tools attuali manda in crash il plugin delle macro di Swift Testing (errore "plugin for module 'TestingMacros' not found" su tutti i file). Meglio un ciclo `for` dentro un test normale.

## Mouse

| Gesto | Azione |
|-------|--------|
| Tieni premuto il tasto sinistro | zoom al 100% sul punto cliccato |
| Tieni premuto e muovi | sposta l'inquadratura: da un bordo all'altro della foto adattata percorri tutta l'immagine |
| Tieni premuto e rotellina | cambia lo zoom (dalla foto adattata fino all'800%) |
| Rilascia | torna ad adatta allo schermo |
| Rotellina | foto successiva / precedente |

## Tasti

| Tasto | Azione |
|-------|--------|
| → ↓ Spazio PagGiù | foto successiva |
| ← ↑ Backspace PagSu | foto precedente |
| Home / Fine | prima / ultima |
| F | mostra / nasconde le informazioni in alto a sinistra |
| ⌘O | apri |
| Esc, ⌘Q | esci |
