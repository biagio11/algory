# Algory

Diagrammi di flusso da costruire ed eseguire nel browser, anche dal telefono.
Pensata per chi a scuola non può installare programmi per Windows.

**Provala:** https://algory.netlify.app

## Cosa fa

- **Editor a blocchi**: Dichiara (Intero, Reale, Stringa, Booleano, anche array), Assegna,
  Leggi, Scrivi, Se, Mentre, Per, Fai-Mentre, Commento. Toccando una freccia (il **+**) si apre lì
  accanto il menu dei blocchi; toccando un blocco lo si modifica, duplica, copia, taglia o elimina.
  Annulla e Ripeti.
- **Spostare e copiare pezzi**: un blocco si trascina su un'altra freccia (al telefono tenendolo
  premuto). Per prenderne più di uno, **Seleziona più blocchi** (o tenere premuto e lasciare, o
  Maiusc+clic), poi toccare l'ultimo: quelli in mezzo si trascinano, copiano, tagliano o eliminano
  insieme, anche da una scheda all'altra. Al computer anche Ctrl+C, Ctrl+X, Ctrl+V, Ctrl+A, Canc.
- **Esecuzione** con console, velocità regolabile e **passo passo** con il blocco evidenziato,
  tabella delle **variabili** (gli array come caselle numerate) e **tabella di traccia**
  (si copia e si incolla in un foglio di calcolo).
- **Prevedi il risultato**: con Passo, prima di un'assegnazione si indovina il valore, prima di
  una condizione se è vera o falsa, con il punteggio.
- **Pseudocodice** accanto al diagramma.
- **File .fprg**: apre e salva file in formato .fprg (XML), per compatibilità.
  Il titolo in alto è il nome del file. I diagrammi aperti restano salvati nel browser.
- **Più diagrammi aperti** in schede, ognuno con il suo annulla e ripeti; i file .fprg si aprono
  anche trascinandoli sulla pagina.
- **Esporta** in PDF (diagramma, pseudocodice, console, variabili, traccia) e in PNG.
- **Personalizzazione** come in [Basil](https://github.com/biagio11/basil): palette, tema chiaro
  e scuro, caratteri, colori e dimensione dei blocchi, frecce, spessore delle linee, spazio tra i
  blocchi, italiano e inglese.

Niente account, niente statistiche, niente cookie: tutto gira nel browser e nessun dato esce dal
dispositivo. Font e motore Flutter sono serviti dallo stesso sito.

Algory è un progetto indipendente.

[Informativa sulla privacy](https://algory.netlify.app/privacy.html) · [Termini di utilizzo](https://algory.netlify.app/terms.html)

## Segnalazioni

Problemi e idee: [Issues](https://github.com/biagio11/algory/issues).

## Provarla in locale

```bash
flutter pub get
flutter test
flutter run -d edge      # oppure -d chrome
```

Per provare anche dei file .fprg veri: `ALGORY_FPRG_DIR=<cartella> flutter test`.

## Build per il web

```bash
flutter build web --release --csp --no-web-resources-cdn --no-source-maps --no-wasm-dry-run
node tool/serve.mjs 8090
```

`tool/serve.mjs` serve `build/web` con gli stessi header di produzione (`web/_headers`).
Per pubblicare: `netlify deploy --dir build/web --prod`. In alternativa `netlify.toml` lancia
`build_netlify.sh`, che scarica Flutter e compila su Netlify.

Le pagine `web/privacy.html` e `web/terms.html` si rifanno con `dart run tool/gen_legal.dart`
(stesso testo dell'app, in `lib/content/legal.dart`). Le icone si rifanno con `python tool/make_icons.py` (serve Pillow).

## Licenze

Codice: MIT (vedi `LICENSE`).
Font in `assets/fonts`: Roboto (Apache 2.0), JetBrains Mono, VT323 e Silkscreen (SIL Open Font
License 1.1). Pacchetti: `xml` (MIT), `pdf` (Apache 2.0), `web` (BSD).
