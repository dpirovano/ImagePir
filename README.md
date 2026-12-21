# ImagePir

Visualizzatore di immagini per macOS, veloce e a schermo intero, ispirato a FastStone Image Viewer.
Piano e architettura: [docs/PIANO.md](docs/PIANO.md).

## Requisiti

- macOS 14 o successivo
- Swift 6 (bastano i Command Line Tools: `xcode-select --install`)

## Compilare e avviare

```bash
scripts/make-app.sh            # crea build/ImagePir.app (release, universale Apple Silicon + Intel)
open -a build/ImagePir.app ~/Pictures/foto.jpg
```

L'app è un binario universale: lo script compila una volta per `arm64` e una per `x86_64` (bastano i Command Line Tools) e le unisce con `lipo`. Per compilare solo per il Mac in uso, più in fretta: `IMAGEPIR_ARCHS=arm64 scripts/make-app.sh`.

Senza argomenti l'app chiede una foto o una cartella. Dopo la prima compilazione ImagePir compare in Finder → clic destro → "Apri con".

ImagePir tiene d'occhio la cartella aperta: se aggiungi, cancelli o rinomini file, o se un programma salva sopra la foto che stai guardando, la vista si aggiorna da sola.

Alla prima apertura di una foto in Scrivania, Documenti, Download, su un disco esterno o di rete, macOS chiede il permesso di leggere la cartella. Siccome l'app è firmata solo localmente, la richiesta può ripresentarsi dopo ogni nuova compilazione. Se neghi il permesso, ImagePir mostra solo il file aperto.

L'icona si rigenera con `swift scripts/make-icon.swift` (scrive `Resources/AppIcon.icns`).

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
| Pinch sul trackpad | zoom libero attorno alle dita; lo zoom resta finché non lo cambi (sotto la foto adattata torna ad adatta allo schermo) |
| Due dita da zoomato | sposta l'immagine |
| Mouse al bordo superiore | mostra la striscia di miniature con il nome di ogni file (clic per aprire, rotellina per scorrerla) |
| Mouse al bordo inferiore | mostra la barra in basso: Reset zoom, Adatta, 100%, 200%, zoom attuale e il tasto Menu |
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
| B | tiene fissa / libera la barra in basso |
| M | apre / chiude il menu |
| ⌘O | apri |
| Esc | chiude il menu se è aperto, altrimenti esce |
| ⌘Q | esci |

## Menu

Si apre dal tasto Menu nella barra in basso o con M; si chiude con ✕, Esc, M o un clic fuori dal riquadro.

- **Impostazioni di visualizzazione**: casella "Apri RAW con JPG gemello" (se tolta, scorrendo la cartella i RAW con un JPG o HEIC dello stesso nome vengono saltati).
- **Informazioni**: versione, licenza, codice sorgente e contatto.

Per aggiungere una sezione: un caso in `MenuSection` e la sua vista in `MenuView` (`Sources/ImagePir/UI/MenuView.swift`).

## Lingue

ImagePir usa la lingua di macOS (Impostazioni di Sistema › Generali › Lingua e zona, anche per singola app) e, se non è tra quelle disponibili, l'inglese. Lingue incluse: inglese, italiano, francese, tedesco, spagnolo, portoghese, olandese, polacco, svedese, danese, norvegese, finlandese, ceco, greco, ucraino.

Le traduzioni sono in `Resources/<lingua>.lproj/` (`Localizable.strings` per l'interfaccia, `InfoPlist.strings` per i testi dei permessi); le chiavi sono il testo inglese. Per provare un'altra lingua senza cambiare quella del sistema:

```bash
open -n build/ImagePir.app --args -AppleLanguages '(de)'
```

## Pubblicare una nuova versione

1. Aggiorna `CFBundleShortVersionString` (e incrementa `CFBundleVersion`) in `Resources/Info.plist`.
2. Aggiungi in cima a [CHANGELOG.md](CHANGELOG.md) la sezione `## [x.y.z] - data`.
3. `scripts/make-release.sh` → in `dist/x.y.z/` trovi lo zip (app + `LICENSE.txt`), il file `.sha256` e `release-notes.md`.
4. Crea il tag `vx.y.z` e la release su GitHub con quei file (vedi le note di rilascio).

## Licenza

ImagePir è software libero: puoi ridistribuirlo e/o modificarlo secondo i termini della
GNU General Public License versione 3 pubblicata dalla Free Software Foundation.
È distribuito nella speranza che sia utile, ma **senza alcuna garanzia**. Testo completo in [LICENSE](LICENSE).

© 2026 Daniele Pirovano · contatto: imagepir@alpenglow.it
