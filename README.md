# Algory

Diagrammi di flusso da costruire ed eseguire nel browser, anche dal telefono.
Pensata per chi non può installare programmi per Windows.

## Cosa fa

- **Editor a blocchi**: Dichiara (Intero, Reale, Stringa, Booleano, anche array), Assegna,
  Leggi, Scrivi, Se, Mentre, Per, Fai-Mentre, Commento. Si inserisce toccando il **+** su una
  freccia; toccando un blocco lo si modifica, sposta, copia, taglia o elimina. Annulla e Ripeti.
- **Esecuzione** con console (Leggi chiede il valore, Scrivi stampa), velocità regolabile,
  **passo passo** con il blocco evidenziato, tabella delle **variabili** e **tabella di traccia**
  (si copia e si incolla in Excel).
- **Pseudocodice** in italiano accanto al diagramma.
- **File .fprg**: apre e salva lo stesso formato XML di Flowgorithm, così i file si scambiano.
  Il programma corrente resta salvato nel browser; si possono tenere altri programmi con
  «Salva nel browser».

Niente account, niente statistiche, niente cookie: tutto gira nel browser e nessun dato esce dal
dispositivo. Font e motore Flutter sono serviti dallo stesso sito.

Algory è un progetto indipendente, non collegato a Flowgorithm.

## Provarla

```bash
flutter pub get
flutter test
flutter run -d edge      # oppure -d chrome
```

## Build per il web

```bash
flutter build web --release --csp --no-web-resources-cdn --no-source-maps --no-wasm-dry-run
node tool/serve.mjs 8090
```

`tool/serve.mjs` serve `build/web` con gli stessi header di produzione (`web/_headers`).
Su Netlify `netlify.toml` lancia `build_netlify.sh`, che scarica Flutter e compila.

Le icone si rifanno con `python tool/make_icons.py` (serve Pillow).

## Licenze

Font in `assets/fonts`: Roboto (Apache 2.0), JetBrains Mono (SIL Open Font License 1.1).
