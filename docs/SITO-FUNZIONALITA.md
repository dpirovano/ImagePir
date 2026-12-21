# ImagePir — Documento di base per il sito promozionale

Versione del software descritta: **1.0.2** (dicembre 2026).
Scopo del documento: dare a un agente AI (o a un web designer) tutto ciò che serve per costruire il sito di ImagePir senza dover leggere il codice. Tutte le funzionalità elencate sono **realmente presenti** nell'app; la sezione 9 elenca ciò che **non** c'è, per non promettere cose false.

---

## 1. In una frase

**ImagePir è un visualizzatore di foto per Mac, velocissimo e a schermo intero: apri una foto e sfogli l'intera cartella senza attese, anche con i file RAW, zoomi al 100% con un clic e leggi i dati di scatto quando ti servono.**

Ispirazione dichiarata: FastStone Image Viewer (su Windows), pensato nativamente per macOS.

### Possibili slogan (da scegliere/adattare)
- "Guarda le tue foto. Subito."
- "La foto, a schermo intero. Nient'altro."
- "Dal RAW allo schermo in un istante."
- "Il visualizzatore di foto che macOS non ha."

## 2. Per chi è

- **Fotografi** (amatori e professionisti) che scattano in RAW e devono scorrere centinaia di scatti per sceglierne i migliori ("culling").
- **Chi controlla la nitidezza** di una foto: zoom al 100% immediato per verificare messa a fuoco e dettagli.
- **Chi vuole leggere i dati EXIF** (obiettivo, diaframma, tempo, ISO…) senza aprire un editor pesante.
- **Chiunque** trovi lenta o ingombrante Anteprima/Foto per sfogliare cartelle di immagini.

## 3. Cosa lo rende diverso (i 5 punti di forza)

1. **Velocità.** Decodifica fuori dall'interfaccia, precaricamento delle foto vicine e cache: la foto successiva è di solito già pronta quando premi il tasto.
2. **RAW di serie, senza plugin.** Usa i motori di sviluppo di macOS: mostra subito l'anteprima incorporata, poi la sostituisce con lo sviluppo a qualità piena.
3. **Zoom pensato per controllare le foto.** Tieni premuto il mouse = 100% sul punto che stai guardando; rilasci = torni a vista intera.
4. **Interfaccia che scompare.** Tutto lo schermo è la foto su fondo nero; miniature, barra e dati compaiono solo quando porti il mouse al bordo.
5. **Leggero e privato.** Nessuna dipendenza esterna, nessun account, nessuna connessione internet, nessuna raccolta di dati.

## 4. Funzionalità in dettaglio

### 4.1 Apertura e navigazione
- Si apre da **Finder** (doppio clic o "Apri con"), trascinando file o cartelle sull'icona nel **Dock**, da **riga di comando** o con **⌘O**.
- Apre sia una **singola foto** sia una **cartella intera**.
- Si apre **a schermo intero su fondo nero**, anche attorno alle foto più piccole dello schermo.
- Scorrere la cartella: **frecce, Spazio, Backspace, PagSu/PagGiù, rotellina del mouse**; **Home/Fine** per la prima/ultima foto.
- Ordinamento "naturale" come nel Finder (`IMG_2` viene prima di `IMG_10`).
- **Aggiornamento automatico**: se nella cartella aggiungi, cancelli o rinomini file, o se un altro programma salva sopra la foto che stai guardando, la vista si aggiorna da sola. Se la foto corrente sparisce, passa a quella vicina.
- Gestione degli errori: cartella vuota, file illeggibile o danneggiato mostrano un messaggio chiaro invece di bloccarsi.

### 4.2 Formati supportati
Tutti i formati che il Mac sa leggere, tra cui:
- **Comuni:** JPEG, PNG, GIF, BMP, TIFF
- **Moderni:** HEIC/HEIF, WebP, AVIF, JPEG XL
- **Photoshop:** PSD (immagine composita)
- **RAW delle fotocamere:** Canon (CR2, CR3), Nikon (NEF), Sony (ARW), Fujifilm (RAF), Olympus (ORF), Panasonic (RW2), Adobe DNG e altri supportati da macOS. Testati con file reali di Sony A7R IV, Nikon Z6 III, Canon R7.

> Nota per il copywriter: l'elenco esatto dei RAW dipende dalla versione di macOS dell'utente. Evitare di promettere "tutte le fotocamere".

### 4.3 Zoom e spostamento (il cuore dell'app)
- **Vista iniziale: adatta allo schermo**, sempre.
- **Tieni premuto il tasto sinistro** → zoom al **100%** esattamente nel punto cliccato.
- **Tenendo premuto, muovi il mouse** → ti sposti nell'immagine: dal bordo sinistro al bordo destro dello schermo percorri tutta la larghezza della foto, senza dover "trascinare" più volte.
- **Tenendo premuto, gira la rotellina** → cambi lo zoom, dalla vista adattata fino all'**800%**.
- **Rilascia il tasto** → animazione breve e torni alla vista adattata.
- **Pinch sul trackpad** → zoom libero attorno alle dita; lo zoom **resta** finché non lo cambi. Scendendo sotto la vista adattata si torna automaticamente a "adatta allo schermo".
- **Due dita sul trackpad** quando sei zoomato → sposti l'immagine.
- **Barra inferiore** con pulsanti: **Reset zoom, Adatta, 100%, 200%** e indicatore dello zoom attuale.
- Mentre la versione a piena risoluzione viene preparata, si vede subito quella adattata ingrandita: lo zoom non si "blocca" mai ad aspettare.
- L'orientamento della foto (verticale/orizzontale, EXIF) è applicato automaticamente.
- Gestione colore corretta: il profilo incorporato è rispettato e convertito per il monitor (anche Display P3).

### 4.4 Striscia di miniature (in alto)
- Compare **portando il mouse al bordo superiore**; sparisce quando ti allontani.
- **Tasto T** per tenerla sempre visibile (la scelta viene ricordata).
- Ogni miniatura ha il **nome del file** sotto.
- **Clic** su una miniatura per aprire quella foto; **rotellina** per scorrere la striscia.
- La miniatura della foto corrente è evidenziata.
- Le miniature vengono create solo per quelle visibili, con cancellazione dei lavori superati: regge cartelle molto grandi.

### 4.5 Pannello dati EXIF (a destra)
- Compare **portando il mouse al bordo destro**; **tasto I** per fissarlo (scelta ricordata).
- Non ruba la tastiera: le frecce continuano a cambiare foto.
- Sezioni organizzate:
  - **File:** nome, cartella, peso, tipo, date di creazione e modifica
  - **Immagine:** pixel, profondità colore, modello e profilo colore, orientamento, risoluzione, software
  - **Scatto:** data e ora, fotocamera, obiettivo, focale (e focale equivalente 35 mm), diaframma, tempo, ISO, compensazione dell'esposizione, programma di esposizione, misurazione, flash, bilanciamento del bianco, numeri di serie di corpo e obiettivo
  - **Posizione:** latitudine, longitudine, altitudine (dal GPS, se presente)
  - **IPTC:** autore, copyright, titolo, didascalia, parole chiave, città, paese
  - **Tutti i tag:** elenco completo e grezzo di ogni metadato presente nel file, per chi vuole il dettaglio totale.

### 4.6 Informazioni sovrapposte (in alto a sinistra)
- Riquadro semitrasparente con: **nome, peso, formato, dimensioni in pixel, data/ora, fotocamera, obiettivo, diaframma, tempo, ISO**.
- **Tasto F** per mostrarlo/nasconderlo (scelta ricordata). Si sposta da solo sotto la striscia di miniature quando questa è visibile.

### 4.7 Barra inferiore
- Compare al bordo basso dello schermo; **tasto B** per fissarla.
- Contiene i controlli di zoom e il tasto **Menu** (anche **tasto M**), che apre un riquadro con le sezioni a sinistra e il contenuto a destra.
- **Menu › Impostazioni di visualizzazione:** opzione **"Apri RAW con JPG gemello"**: se la disattivi, scorrendo la cartella i RAW che hanno un JPG o HEIC con lo stesso nome vengono saltati — utile per chi scatta RAW+JPEG e non vuole vedere ogni foto due volte.
- **Menu › Informazioni:** versione, licenza, codice sorgente e contatto.

### 4.8 Lingue
L'interfaccia segue **automaticamente la lingua di macOS** (inglese se la lingua non è disponibile). **15 lingue:** inglese, italiano, francese, tedesco, spagnolo, portoghese, olandese, polacco, svedese, danese, norvegese, finlandese, ceco, greco, ucraino.
→ Il sito dovrebbe, idealmente, essere almeno in **italiano e inglese**.

### 4.9 Prestazioni (dati reali misurati su MacBook)

| File | Prima immagine a schermo | Nitida a schermo intero | Piena risoluzione (100%) |
|------|--------------------------|--------------------------|--------------------------|
| RAW Sony A7R IV (61 MP) | ~25 ms (anteprima) | ~0,6 s | ~1,15 s |
| RAW Nikon Z6 III (24 MP) | ~150 ms | uguale | ~80 ms |
| RAW Canon R7 CR3 (32 MP) | ~90 ms | uguale | ~105 ms |
| JPEG 36 MP | ~205 ms | uguale | ~125 ms |

Come ci riesce (per la sezione "tecnologia", linguaggio semplice):
- Le foto vengono decodificate **in background**, senza mai bloccare l'interfaccia.
- **Precarica** 2 foto nella direzione in cui stai andando e 1 indietro; tiene in memoria le ultime 7.
- Se scorri velocemente, **annulla** i lavori ormai inutili.
- Disegno accelerato dalla **GPU**.

> Nota: sono misure con cache calda; la prima lettura a freddo da disco può richiedere qualche secondo e dipende dal disco. Presentare i numeri come "esempi misurati", non come garanzia.

### 4.10 Privacy e sicurezza
- **Nessuna connessione a internet**, nessun account, nessuna telemetria, nessuna pubblicità.
- **Non modifica mai le tue foto**: è solo un visualizzatore (sola lettura).
- Chiede il permesso a macOS solo per leggere le cartelle che apri (Scrivania, Documenti, Download, dischi esterni, schede di memoria, dischi di rete). Se neghi, mostra solo il file aperto.

## 5. Scorciatoie (tabella pronta per una pagina "Guida")

### Mouse e trackpad
| Gesto | Azione |
|-------|--------|
| Tieni premuto il tasto sinistro | zoom 100% sul punto cliccato |
| Tieni premuto e muovi | sposta l'inquadratura |
| Tieni premuto + rotellina | cambia lo zoom (fino a 800%) |
| Rilascia | torna a "adatta allo schermo" |
| Rotellina | foto successiva / precedente |
| Pinch (trackpad) | zoom libero |
| Due dita (da zoomato) | sposta l'immagine |
| Mouse al bordo **superiore** | striscia di miniature |
| Mouse al bordo **inferiore** | barra dello zoom e tasto Menu |
| Mouse al bordo **destro** | pannello EXIF |

### Tastiera
| Tasto | Azione |
|-------|--------|
| → ↓ Spazio PagGiù | foto successiva |
| ← ↑ Backspace PagSu | foto precedente |
| Home / Fine | prima / ultima foto |
| F | mostra/nasconde le info in alto a sinistra |
| T | fissa/libera la striscia di miniature |
| I | fissa/libera il pannello EXIF |
| B | fissa/libera la barra inferiore |
| M | apre/chiude il menu |
| ⌘O | apri foto o cartella |
| Esc | chiude il menu se è aperto, altrimenti esce |
| ⌘Q | esci |

## 6. Requisiti tecnici
- **macOS 14 (Sonoma) o successivo.**
- Mac con Apple Silicon o Intel: **da verificare** prima di scriverlo sul sito (il progetto compila per l'architettura della macchina di build).
- Dimensione dell'app: da misurare sul pacchetto finale (non ancora rilevata).
- Categoria: Fotografia.

## 7. Stato di distribuzione — da decidere prima di pubblicare il sito
Oggi **non esiste un pacchetto scaricabile pubblico firmato**: l'app è compilata dal codice (`scripts/make-app.sh`) e firmata solo localmente (ad-hoc), non notarizzata da Apple, non è sull'App Store, non è sandboxed. Il codice è su GitHub: `https://github.com/dpirovano/ImagePir` (tag v1.0.0; versione corrente 1.0.2).

Il sito deve quindi avere un pulsante "Scarica" coerente con la scelta di Daniele. Opzioni:
- **A. Download diretto (.dmg/.zip)** su GitHub Releases: richiede firma con Apple Developer ID + notarizzazione, altrimenti macOS mostra avvisi di sicurezza (da spiegare in una mini-guida "Come aprire l'app la prima volta").
- **B. Mac App Store:** richiede sandbox e un lavoro tecnico aggiuntivo (accesso alle cartelle con "security-scoped bookmarks").
- **C. Solo codice sorgente / compilazione da sé** (pubblico tecnico).

Anche **prezzo/licenza** (gratuito, a pagamento, open source con quale licenza) non sono definiti: il repository non contiene un file di licenza. Da decidere e comunicare nel sito.

## 8. Struttura consigliata del sito

Una pagina principale (one-page) + pagine di supporto:

1. **Hero:** titolo + slogan, sottotitolo di una riga, pulsante "Scarica per macOS", screenshot/video dell'app a schermo intero con la striscia di miniature.
2. **I 5 punti di forza** (sezione 3) con icone.
3. **Demo dello zoom:** breve video/GIF "tieni premuto → 100% → rilascia". È la funzione più distintiva.
4. **Per i fotografi RAW:** anteprima istantanea, sviluppo a piena qualità, opzione "RAW con JPG gemello".
5. **Interfaccia che scompare:** tre schermate che mostrano i tre bordi (miniature in alto, barra in basso, EXIF a destra).
6. **Dati EXIF:** screenshot del pannello con le sezioni.
7. **Formati supportati:** griglia di badge (JPEG, PNG, HEIC, WebP, AVIF, JXL, PSD, RAW…).
8. **Prestazioni:** tabella della sezione 4.9 in forma semplificata.
9. **Lingue:** badge con le 15 lingue.
10. **Privacy:** "Nessun account. Nessuna rete. Nessun tracciamento. Non tocca le tue foto."
11. **Scorciatoie:** tabella (sezione 5), eventualmente come pagina "Guida".
12. **Requisiti + Download + FAQ + link a GitHub.**
13. **Footer:** contatti, licenza, privacy.

### FAQ suggerite
- *Modifica o cancella le mie foto?* No, è solo un visualizzatore.
- *Funziona con i RAW della mia fotocamera?* Con quelli supportati da macOS; testati Sony, Nikon, Canon.
- *Perché macOS mi avvisa all'apertura?* (dipende dalla scelta di distribuzione, sezione 7)
- *Funziona su Windows/iPhone?* No, solo Mac.
- *Come passo da un RAW al JPG gemello?* Opzione in Menu › Impostazioni di visualizzazione.
- *Raccoglie dati?* No.

### Tono e stile
- Tono diretto, sobrio, da strumento per fotografi: pochi aggettivi, fatti concreti, numeri.
- Estetica coerente con l'app: **fondo nero**, testi chiari, la foto sempre protagonista, animazioni minime. Usare l'icona reale dell'app (`Resources/AppIcon.icns`).
- Gli **screenshot veri** dell'app vanno fatti dall'app stessa (non ancora presenti nel repository): servono almeno 4 immagini (vista intera, miniature aperte, pannello EXIF, zoom al 100%) e idealmente una breve registrazione dello zoom.

## 9. Cosa ImagePir NON fa (non promettere nel sito)
- Non è un editor: nessuna modifica, ritocco, ritaglio, filtro o rotazione salvata.
- Non cancella, sposta o rinomina file; non ha cestino.
- Nessuna presentazione (slideshow), confronto affiancato, valutazioni a stelle/etichette, ordinamento personalizzato o ricerca.
- Nessuna esportazione/conversione di formato, nessuna stampa, nessuna condivisione.
- Nessun supporto per video.
- Non sviluppa i RAW con regolazioni (mostra lo sviluppo predefinito di macOS).
- Solo macOS: niente Windows, Linux, iOS.
- Nessuna mappa: le coordinate GPS sono mostrate come testo.
- Nessuna sincronizzazione cloud né account.

*(Il piano interno cita come idee future: cestino/rinomina, rotazione senza perdita, presentazione, confronto affiancato, ordinamento per data, filtri. Non sono impegni: non annunciarle nel sito.)*

## 10. Dati di riferimento rapidi

| Voce | Valore |
|------|--------|
| Nome | ImagePir |
| Versione | 1.0.2 |
| Piattaforma | macOS 14+ |
| Tecnologia | Swift 6, AppKit/SwiftUI, ImageIO, Core Image; nessuna dipendenza esterna |
| Bundle ID | io.github.dpirovano.ImagePir |
| Repository | https://github.com/dpirovano/ImagePir |
| Lingue interfaccia | 15 |
| Zoom massimo | 800% |
| Foto in cache | 7 |
| Test automatici | 9 suite di test unitari nel repository |
