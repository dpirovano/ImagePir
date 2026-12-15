# Changelog

Tutte le modifiche rilevanti di ImagePir. Le versioni seguono lo schema `MAJOR.MINOR.PATCH`.
Ogni sezione qui sotto viene usata così com'è per le note di rilascio su GitHub (vedi `scripts/make-release.sh`).

## [1.0.3] - 2026-12-11

- App universale: gira in modo nativo sia su Mac Apple Silicon sia su Mac Intel.
- ImagePir è ora software libero con licenza GNU General Public License v3 (GPL-3.0).
  Il testo della licenza è incluso nel download e dentro l'app.
- Copyright e licenza compaiono in "Informazioni su ImagePir".

## [1.0.2] - 2026-12-07

- L'interfaccia segue la lingua di macOS, con l'inglese come lingua di riserva.
- 15 lingue: inglese, italiano, francese, tedesco, spagnolo, portoghese, olandese, polacco,
  svedese, danese, norvegese, finlandese, ceco, greco, ucraino.
- Tradotte anche le richieste di permesso.

## [1.0.1] - 2026-12-07

- Pinch sul trackpad per lo zoom libero attorno alle dita; da zoomato, due dita spostano l'immagine.
  Uscendo sotto la vista adattata si torna ad "adatta allo schermo".
- Barra inferiore che compare al bordo basso (premi B per fissarla): Reset zoom, Adatta, 100%, 200%,
  zoom attuale e l'opzione "Apri RAW con JPG gemello" per saltare i file RAW che hanno un JPG/HEIC
  con lo stesso nome.
- Nome del file sotto ogni miniatura della striscia in alto.

## [1.0.0] - 2026-12-06

Prima versione.

- Visualizzatore a schermo intero su fondo nero; si scorre l'intera cartella con tastiera e rotellina del mouse.
- Tieni premuto il tasto del mouse per zoomare al 100% sul punto cliccato, muovi per spostarti, rilascia per tornare indietro.
- Striscia di miniature (bordo superiore), pannello EXIF (bordo destro), informazioni sovrapposte (in alto a sinistra).
- Visualizzazione rapida dei RAW: prima l'anteprima incorporata, poi lo sviluppo a qualità piena di macOS.
- Decodifica in background, precaricamento delle foto vicine e cache di quelle recenti.
- Aggiornamento automatico della cartella quando i file vengono aggiunti, rimossi, rinominati o sovrascritti.
