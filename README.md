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

I test sui RAW girano solo se `IMAGEPIR_TEST_IMAGES` indica una cartella con file RAW (anche solo link simbolici: i RAW non stanno nel repository):

```bash
IMAGEPIR_TEST_IMAGES=~/percorso/cartella-raw swift test --scratch-path ~/Library/Caches/ImagePir/build
```

Per i tempi di caricamento, Instruments → Points of Interest / os_signpost mostra gli intervalli "decode" e "full resolution" (sottosistema `io.github.dpirovano.ImagePir`).

Se la compilazione dei test riporta "plugin for module 'TestingMacros' not found" su tutti i file, di solito c'è un normale errore di compilazione nascosto tra quei messaggi: filtrali (`swift test … 2>&1 | grep error: | grep -v TestingMacros`) per trovarlo. Sono stati segnalati anche crash del plugin con `@Test(arguments:)` usato con tuple, quindi meglio un ciclo `for` dentro un test normale.

## Mouse

| Gesto | Azione |
|-------|--------|
| Tieni premuto il tasto sinistro | zoom al 100% sul punto cliccato |
| Tieni premuto e muovi | sposta l'inquadratura: da un bordo all'altro della foto adattata percorri tutta l'immagine |
| Tieni premuto e rotellina | cambia lo zoom (dalla foto adattata fino all'800%) |
| Rilascia | torna ad adatta allo schermo |
| Rotellina | foto successiva / precedente |
| Mouse al bordo superiore | mostra la striscia di miniature (clic per aprire, rotellina per scorrerla) |
| Mouse al bordo destro | mostra il pannello EXIF (file, immagine, scatto, posizione, IPTC, tutti i tag) |

## Tasti

| Tasto | Azione |
|-------|--------|
| → ↓ Spazio PagGiù | foto successiva |
| ← ↑ Backspace PagSu | foto precedente |
| Home / Fine | prima / ultima |
| F | mostra / nasconde le informazioni in alto a sinistra |
| T | tiene fissa / libera la striscia di miniature |
| I | tiene fisso / libera il pannello EXIF a destra |
| ⌘O | apri |
| Esc, ⌘Q | esci |
