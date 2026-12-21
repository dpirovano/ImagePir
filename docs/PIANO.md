# ImagePir: analisi tecnologica e piano della v1

Visualizzatore di immagini per macOS ispirato a FastStone Image Viewer. La v1 è volutamente piccola: si apre una foto, la si guarda a schermo intero, si scorre la cartella, si ispeziona a 100% e si leggono i dati di scatto.

## 1. Requisiti della v1

| # | Requisito | Note di comportamento |
|---|-----------|------------------------|
| R1 | Apertura a schermo intero | Doppio clic in Finder / "Apri con" / trascinamento sull'icona del Dock / argomento da riga di comando |
| R2 | Navigatore orizzontale in alto | Striscia di miniature dei file della cartella, clic per saltare, rotellina per scorrere |
| R3 | Pannello EXIF a destra, a scomparsa | Compare portando il mouse al bordo destro o con il tasto `I` |
| R4 | Sfondo nero | Ovunque, anche intorno all'immagine adattata |
| R5 | Adatta allo schermo + zoom col mouse | Tasto sinistro premuto = 100% sul punto sotto il cursore; trascinando si sposta l'inquadratura; al rilascio si torna ad "adatta" |
| R6 | Tutti i formati principali | JPEG, PNG, HEIC/HEIF, TIFF, GIF, BMP, WebP, AVIF, JPEG XL, PSD (composito), RAW (CR2/CR3, NEF, ARW, RAF, ORF, RW2, DNG…) |
| R7 | Overlay in alto a sinistra | Semitrasparente: nome, peso, formato, pixel, data/ora di scatto, fotocamera, obiettivo, diaframma, tempo, ISO |

## 2. Opzioni valutate

| Opzione | Pro | Contro | Verdetto |
|---------|-----|--------|----------|
| **Swift + AppKit (+ SwiftUI per i pannelli)** | Usa ImageIO/Core Image di sistema: HEIC, AVIF, JXL, RAW e EXIF "gratis"; avvio istantaneo; GPU e memoria efficienti; controllo totale degli eventi mouse | Solo macOS (che è l'obiettivo) | **Scelta** |
| SwiftUI puro | Meno codice per le UI semplici | Gesti fini (pressione prolungata + trascinamento con mappatura al cursore), schermo intero senza bordi e liste di migliaia di miniature sono più fragili e meno performanti | Solo per pannelli secondari |
| Electron / Tauri | Web stack noto, multipiattaforma | Niente RAW né (in modo affidabile) HEIC nel motore web; servirebbero librerie native comunque; avvio lento, molta RAM | Scartata |
| Qt (C++/Python) | Multipiattaforma | Aspetto non nativo, RAW/HEIC tramite librerie terze (LibRaw, libheif), licenze, bundle pesante | Scartata |
| C++ + LibRaw/libvips | Massimo controllo sul RAW | Enorme lavoro di integrazione per una v1 | Eventuale fase futura solo per il RAW |

### Perché lo stack nativo vince su questo prodotto

- **ImageIO** (`CGImageSource`) decodifica tutti i formati di R6 e legge in un'unica chiamata i dizionari EXIF, TIFF, GPS, IPTC e del produttore (`CGImageSourceCopyPropertiesAtIndex`).
- **Miniature e anteprime veloci**: `CGImageSourceCreateThumbnailAtIndex` usa la miniatura o l'anteprima JPEG incorporata (fondamentale per i RAW, dove l'anteprima "adatta allo schermo" arriva in pochi millisecondi senza sviluppare il file).
- **Decodifica ridimensionata** (`kCGImageSourceThumbnailMaxPixelSize`): per la vista adattata si decodifica già alla risoluzione dello schermo, non a 45 megapixel.
- **Core Image `CIRAWFilter`** per lo sviluppo RAW a piena risoluzione quando si zooma al 100%.
- **Core Animation** (`CALayer`) per disegnare e spostare l'immagine con la GPU: zoom e pan fluidi a 120 Hz.

## 3. Scelte tecniche

- **Linguaggio**: Swift 6 (strict concurrency), toolchain già installata (Swift 6.4).
- **Sistema minimo**: macOS 14 Sonoma (JPEG XL e API ImageIO recenti). Proposta modificabile.
- **UI**: AppKit per finestra, canvas e striscia miniature; SwiftUI ospitato in `NSHostingView` per overlay e pannello EXIF (testo, tabelle, trasparenze).
- **Build**: Swift Package Manager + script `scripts/make-app.sh` che assembla `ImagePir.app` (Info.plist con i tipi di documento, icona, firma ad-hoc). Funziona con i soli Command Line Tools presenti sulla macchina; Xcode diventa utile solo per Instruments/debug visuale.
- **Nessuna sandbox** nella v1 (non è un'app da App Store): così l'app legge liberamente tutta la cartella del file aperto. Se un giorno si va sull'App Store servono i bookmark con ambito di sicurezza.
- **Dipendenze esterne**: nessuna.

## 4. Architettura

```
Sources/ImagePir/
  App/
    main.swift                 avvio NSApplication
    AppDelegate.swift          application(_:open:), argomenti CLI, menu minimo
  Model/
    FolderModel.swift          elenco file immagine della cartella, ordinamento "naturale", indice corrente
    PhotoMetadata.swift        struct con i campi già formattati (f/2.8, 1/250 s, ISO 400…)
  Imaging/
    ImageLoader.swift          actor: decodifica adattata allo schermo e a piena risoluzione
    ImageCache.swift           LRU in memoria (corrente ± 2 precaricate)
    ThumbnailProvider.swift    miniature in background con cancellazione
    MetadataReader.swift       CGImageSource → PhotoMetadata + dizionari grezzi per il pannello
    SupportedTypes.swift       UTType supportati (da CGImageSourceCopyTypeIdentifiers)
  UI/
    ViewerWindowController.swift  finestra senza bordi a tutto schermo, tastiera
    ImageCanvasView.swift      CALayer, matematica di zoom/pan, eventi mouse
    ThumbnailStripView.swift   NSCollectionView orizzontale
    InfoOverlayView.swift      SwiftUI, angolo in alto a sinistra
    ExifPanelView.swift        SwiftUI, pannello laterale destro
Tests/ImagePirTests/           Swift Testing
scripts/make-app.sh
Resources/Info.plist, AppIcon.icns
```

Flusso: `AppDelegate` riceve l'URL → `FolderModel` scansiona la cartella e posiziona l'indice → `ImageLoader` decodifica l'immagine alla dimensione dello schermo (anteprima incorporata per i RAW) → `ImageCanvasView` la mostra; in parallelo `MetadataReader` popola overlay/pannello e `ImageCache` precarica le vicine.

## 5. Comportamenti chiave in dettaglio

### Zoom e pan (R5)
1. **Riposo**: immagine adattata allo schermo (mai ingrandita oltre il 100% se più piccola dello schermo), centrata su nero.
2. **mouseDown**: passa al 100% mantenendo sotto il cursore lo stesso punto dell'immagine. Si mostra subito la versione adattata ingrandita (sfocata per un istante) e si sostituisce con quella a piena risoluzione appena decodificata (per i JPEG di solito < 100 ms; per i RAW si sviluppa con `CIRAWFilter` e si tiene in cache).
3. **mouseDragged**: pan in stile FastStone, cioè la posizione del cursore sullo schermo corrisponde in proporzione alla posizione nell'immagine, così attraversando lo schermo si percorre tutta la foto senza dover "trascinare" più volte.
4. **Rotellina con il tasto premuto**: cambia il livello di zoom (50%…400%) attorno al cursore.
5. **mouseUp**: torna ad "adatta", con un'animazione breve.

> Da confermare: "tenendo premuto e scorrendo si zooma mentre si muove l'inquadratura". L'ho letto come trascinare per spostare a 100% e usare la rotellina per cambiare lo zoom. Si possono avere entrambe le cose.

### Navigatore (R2)
- Striscia alta circa 110 pt, semitrasparente sopra l'immagine; compare portando il mouse al bordo superiore (come in FastStone) oppure resta fissa con il tasto `T`.
- Miniature caricate in modo lazy solo per le celle visibili, con cancellazione allo scorrimento: regge cartelle con migliaia di file.
- La miniatura corrente è evidenziata e resta centrata.

### Pannello EXIF (R3)
- Largo circa 320 pt, scorre da destra; si apre portando il mouse al bordo destro o con `I`.
- Sezioni: File (percorso, peso, date di creazione e modifica, tipo), Immagine (pixel, profondità, profilo colore, orientamento), Scatto (corpo, obiettivo, focale e focale equivalente 35 mm, diaframma, tempo, ISO, compensazione, flash, modalità di misurazione), GPS, IPTC, e infine "Tutti i tag" grezzi.

### Overlay (R7)
- Testo bianco su un riquadro nero al 45% di opacità, con angoli arrotondati; si sposta sotto la striscia quando questa è visibile; si nasconde/mostra con `F`.
- Righe, ad esempio: `DSC_1234.NEF · 24,3 MB · NEF` / `6048 × 4024` / `12/10/2026 14:32:05` / `Nikon Z6 II · NIKKOR Z 24-70mm f/4 S` / `f/5.6 · 1/250 s · ISO 200`.

### Tastiera (v1)
`→` `Spazio` successiva · `←` `Backspace` precedente · `Home`/`End` prima/ultima · `I` pannello EXIF · `T` navigatore · `F` overlay · `Esc` esci

## 6. Prestazioni (lo scopo del prodotto)

- Target: immagine successiva in < 50 ms se precaricata, < 150 ms a freddo per un JPEG da 24 MP; avvio a freddo dell'app in < 0,5 s.
- Precarico corrente ± 2 nella direzione di navigazione; cancellazione dei task superati quando si scorre velocemente (tasto tenuto premuto).
- Cache LRU con limite di memoria; la piena risoluzione si tiene solo per l'immagine corrente.
- Orientamento EXIF applicato in fase di decodifica (`kCGImageSourceCreateThumbnailWithTransform`).
- Gestione colore: si mantiene il profilo incorporato; Core Animation lo converte per il monitor (anche Display P3/HDR).

## 7. Tappe

| Tappa | Contenuto | Esito verificabile |
|-------|-----------|--------------------|
| M1 Scheletro ✅ | Pacchetto SPM, `make-app.sh`, finestra nera a tutto schermo, apertura da Finder e da CLI, immagine adattata, frecce per navigare | `open -a ImagePir foto.jpg` mostra la foto e le frecce scorrono la cartella |
| M2 Zoom/pan ✅ | Matematica di zoom e pan, piena risoluzione asincrona, rotellina | Clic e trascinamento esplorano un file da 45 MP senza scatti |
| M3 Overlay ✅ | `MetadataReader`, `PhotoMetadata` e la sua formattazione, overlay | Dati corretti su JPEG, HEIC e RAW di prova |
| M4 Navigatore ✅ | Striscia miniature lazy, auto-nascondi | Cartella di 2.000 file fluida (non ancora provata con 2.000 file) |
| M5 Pannello EXIF ✅ | Pannello a scomparsa con tutte le sezioni | |
| M6 Formati e prestazioni ✅ | RAW con `CIRAWFilter`, precarico, cache, misure con `os_signpost` | Target del §6 rispettati |
| M7 Rifinitura ✅ | Icona, tipi di documento per "Apri con", gestione errori (file corrotti, cartella vuota, file cancellato) | `.app` pronta da usare ogni giorno |
| M8 Zoom e barra ✅ | Pinch to zoom e pan a due dita, barra inferiore (preset di zoom, filtro RAW gemelli), nomi sotto le miniature | |
| M9 Lingue ✅ | Interfaccia nella lingua di sistema con inglese di riserva; 15 lingue europee (`.lproj` nel bundle) | |
| M10 Menu ✅ | Tasto Menu nella barra (o M): modale con sezioni a sinistra e contenuto a destra; impostazioni di visualizzazione (filtro RAW gemelli) e informazioni | |

### Misure dopo M6 (MacBook, file letti dal disco foto, cache calda)

| File | Prima immagine a schermo | Nitida a schermo intero | Piena risoluzione |
|------|--------------------------|-------------------------|-------------------|
| Sony A7R IV ARW (61 MP, anteprima incorporata 1616 px) | ~25 ms (anteprima) | ~600 ms (Core Image) | ~1,15 s |
| Nikon Z6 III NEF (24 MP, anteprima a piena risoluzione) | ~150 ms | uguale | ~80 ms |
| Canon R7 CR3 (32 MP, anteprima a piena risoluzione) | ~90 ms | uguale | ~105 ms |
| JPEG 36 MP | ~205 ms | uguale | ~125 ms |

Con il precaricamento (due foto nella direzione di marcia e una indietro) la foto successiva di solito è già pronta quando si preme il tasto. Il primo file letto a freddo dal disco può richiedere qualche secondo: dipende dal disco, non dalla decodifica.

## 8. Test

- **Unità** (Swift Testing): formattazione EXIF (tempi frazionari, diaframmi, date con fuso orario), ordinamento naturale (`IMG_2` prima di `IMG_10`), matematica di zoom/pan (punto sotto il cursore invariato, limiti ai bordi).
- **Campioni**: una cartella `TestImages/` locale (non versionata) con un file per formato, incluso almeno un RAW per marca.
- **Manuali**: monitor Retina ed esterno, cartella enorme, immagini più piccole dello schermo, panorami molto larghi, foto verticali con orientamento EXIF.

## 9. Punti aperti

1. Va bene macOS 14 come sistema minimo?
2. Il navigatore deve essere sempre visibile o comparire al bordo come in FastStone (proposta)?
3. La rotellina **senza** tasto premuto deve passare alla foto successiva (come FastStone) o zoomare?
4. Fuori dalla v1, ma da tenere presenti nell'architettura: cestino/rinomina, rotazione senza perdita, presentazione, confronto affiancato, ordinamento per data, filtri.
