/// Privacy Policy and Terms of Use (Italian + English), pure Dart so the
/// same text feeds the app and the static web pages (tool/gen_legal.dart).
library;

import '../app/config.dart';
import '../app/i18n.dart';

class LegalSection {
  const LegalSection(this.heading, this.paragraphs);
  final String heading;
  final List<String> paragraphs;
}

class LegalDoc {
  const LegalDoc(this.title, this.intro, this.sections);
  final String title;
  final String intro;
  final List<LegalSection> sections;
}

const _owner = 'github.com/biagio11';

String get _author => tr('l’autore di Algory', 'the author of Algory');

String get _updated => tr(kLegalUpdatedIt, kLegalUpdatedEn);

String get _contact => tr(
    'aprendo una segnalazione (issue) su $kIssuesUrl. Le segnalazioni sono pubbliche, quindi non '
        'scriverci dati personali. Se la tua richiesta richiede riservatezza, apri una segnalazione '
        'chiedendo un canale privato, senza indicare altri dettagli.',
    'by opening an issue at $kIssuesUrl. Issues are public, so do not include personal data. If your '
        'request needs privacy, open an issue asking for a private channel without giving other details.');

LegalDoc privacyDoc() => LegalDoc(
      tr('Informativa sulla privacy', 'Privacy Policy'),
      tr('Versione $kAppVersion, aggiornata il $_updated. In breve, Algory non raccoglie dati personali. '
          'Non ci sono account, pubblicità, statistiche, cookie o strumenti di tracciamento. I diagrammi che '
          'costruisci restano sul tuo dispositivo.',
          'Version $kAppVersion, updated on $_updated. In short, Algory does not collect personal data. '
          'There are no accounts, ads, analytics, cookies or tracking tools. The flowcharts you build stay '
          'on your device.'),
      [
        LegalSection(tr('1. Titolare del trattamento', '1. Data controller'), [
          tr('Algory è uno strumento didattico gratuito e open source per costruire ed eseguire diagrammi di '
              'flusso nel browser, pubblicato da $_author, titolare dell’account GitHub $_owner («noi»). Puoi '
              'contattarci $_contact',
              'Algory is a free, open source educational tool to build and run flowcharts in the browser, '
              'published by $_author, owner of the GitHub account $_owner ("we", "us"). You can contact us '
              '$_contact'),
        ]),
        LegalSection(tr('2. Dati che raccogliamo', '2. Data we collect'), [
          tr('Nessuno. Diagrammi, espressioni, valori inseriti durante l’esecuzione, risultati e file sono '
              'elaborati solo sul tuo dispositivo e non vengono mai inviati a noi né a terzi. Non abbiamo un server '
              'che riceva dati dall’app.',
              'None. Flowcharts, expressions, values typed while a program runs, results and files are processed '
              'only on your device and are never sent to us or to third parties. We have no server that receives '
              'data from the app.'),
          tr('Non usiamo cookie, analytics, pubblicità, pixel, social plugin, font o librerie caricati da server '
              'esterni. Non facciamo profilazione né decisioni automatizzate.',
              'We use no cookies, analytics, ads, pixels, social plugins, or fonts or libraries loaded from '
              'external servers. We do no profiling and no automated decision making.'),
        ]),
        LegalSection(tr('3. Dati salvati sul tuo dispositivo', '3. Data stored on your device'), [
          tr('Per ricordare il tuo lavoro e le tue scelte, Algory salva solo nel browser (localStorage) il '
              'diagramma aperto con il suo titolo, i programmi che salvi con «Salva qui», tema, lingua e '
              'impostazioni.',
              'To remember your work and your choices, Algory stores only in the browser (localStorage) the open '
              'flowchart with its title, the programs you save with "Save here", theme, language and settings.'),
          tr('Questi dati servono solo a far funzionare le funzioni che usi, non ci vengono trasmessi e non possiamo '
              'vederli. Si tratta di memorizzazione strettamente necessaria a un servizio richiesto da te, che non '
              'richiede consenso (art. 122 del Codice Privacy, art. 5.3 della direttiva ePrivacy). Restano finché '
              'non li cancelli da Impostazioni, «Cancella tutti i dati», o cancellando i dati del sito nel browser.',
              'This data is only used to make the features you use work, is not transmitted to us and we cannot '
              'see it. It is storage strictly necessary for a service you requested, which needs no consent '
              '(ePrivacy Directive art. 5(3)). It stays until you delete it from Settings, "Delete all data", or '
              'by clearing the site data in your browser.'),
          tr('Il nome del file, l’autore e la descrizione che scrivi in «Informazioni sul programma» finiscono solo '
              'dentro il file .fprg che salvi. Ti consigliamo di non scrivere nei programmi dati personali di altre '
              'persone.',
              'The file name, author and description you type in "About this program" go only inside the .fprg '
              'file you save. We advise you not to write other people’s personal data in your programs.'),
        ]),
        LegalSection(tr('4. Hosting del sito', '4. Website hosting'), [
          tr('Il sito è ospitato da Netlify, Inc., che agisce come fornitore del servizio di hosting. Come per '
              'qualsiasi sito web, i suoi server trattano necessariamente dati tecnici (indirizzo IP, tipo di '
              'browser, pagina richiesta, data e ora) per consegnare le pagine e proteggerle da abusi e attacchi.',
              'The website is hosted by Netlify, Inc., acting as hosting provider. As with any website, its '
              'servers necessarily process technical data (IP address, browser type, requested page, date and '
              'time) to deliver the pages and protect them from abuse and attacks.'),
          tr('Base giuridica: legittimo interesse a fornire un sito funzionante e sicuro (art. 6.1.f GDPR). Non '
              'usiamo questi dati per identificarti, non li incrociamo con altre informazioni e non li vendiamo. '
              'Sono conservati per il tempo stabilito dal fornitore per finalità tecniche e di sicurezza. Il '
              'fornitore può trattarli anche fuori dall’Unione europea con le garanzie previste dagli artt. 44 e '
              'seguenti del GDPR, descritte nella sua informativa (netlify.com/privacy).',
              'Legal basis: legitimate interest in providing a working and secure website (GDPR art. 6(1)(f)). We '
              'do not use this data to identify you, do not combine it with other information and do not sell '
              'it. It is kept for the time set by the provider for technical and security purposes. The provider '
              'may process it outside the European Union with the safeguards required by GDPR art. 44 and '
              'following, described in its own policy (netlify.com/privacy).'),
        ]),
        LegalSection(tr('5. GitHub, PayPal e link esterni', '5. GitHub, PayPal and external links'), [
          tr('I link al codice sorgente e alle segnalazioni portano su GitHub, un servizio esterno. Se apri una '
              'segnalazione, quello che scrivi e il tuo nome utente sono pubblici e trattati da GitHub come titolare '
              'autonomo secondo la propria informativa. Usiamo queste informazioni solo per rispondere e migliorare '
              'Algory.',
              'Links to the source code and to issues lead to GitHub, an external service. If you open an issue, '
              'what you write and your username are public and processed by GitHub as an independent controller '
              'under its own policy. We only use this information to reply and to improve Algory.'),
          tr('Le impostazioni mostrano un link «Offrimi un caffè» che porta su PayPal. Se scegli di fare una '
              'donazione, il pagamento avviene interamente su PayPal, che tratta i tuoi dati come titolare autonomo '
              'secondo la propria informativa. Algory non vede né conserva i tuoi dati di pagamento. PayPal può '
              'mostrare all’autore il nome, l’indirizzo email e l’eventuale messaggio che inserisci, che vengono usati '
              'solo per gestire la donazione e gli obblighi di legge collegati.',
              'Settings show a "Buy me a coffee" link that leads to PayPal. If you choose to donate, the payment '
              'happens entirely on PayPal, which processes your data as an independent controller under its own '
              'policy. Algory never sees or stores your payment details. PayPal may show the author the name, email '
              'address and any message you enter, which are used only to handle the donation and the related legal '
              'obligations.'),
        ]),
        LegalSection(tr('6. File, PDF e immagini', '6. Files, PDFs and images')
          , [
          tr('I file .fprg che apri vengono letti sul tuo dispositivo e non vengono caricati da nessuna parte. I file '
              '.fprg, i PDF e le immagini PNG sono creati sul tuo dispositivo e scaricati nella cartella che sceglie '
              'il browser. Vanno altrove solo se scegli tu di condividerli, tramite l’app che selezioni (per esempio '
              'Classroom, Drive o la posta), che li tratta secondo le proprie regole.',
              'The .fprg files you open are read on your device and are not uploaded anywhere. The .fprg files, PDFs '
              'and PNG images are created on your device and downloaded to the folder your browser chooses. They go '
              'elsewhere only if you choose to share them, through the app you select (for example Classroom, Drive '
              'or email), which handles them under its own rules.'),
        ]),
        LegalSection(tr('7. Minori e scuole', '7. Children and schools'), [
          tr('Algory è pensato anche per studenti e per l’uso in classe. Poiché non raccoglie dati personali, può '
              'essere usato da minori senza registrazione. Chiediamo ai minori di non aprire segnalazioni su GitHub '
              'e di non fare donazioni senza il permesso di un genitore o di un insegnante.',
              'Algory is designed for students and classroom use too. Since it collects no personal data, minors '
              'can use it without registering. We ask minors not to open GitHub issues or make donations without '
              'permission from a parent or teacher.'),
        ]),
        LegalSection(tr('8. Sicurezza', '8. Security'), [
          tr('Il sito usa solo HTTPS, non carica script di terze parti e applica regole di sicurezza restrittive '
              '(Content Security Policy, blocco dell’inserimento in altri siti, nessun referrer, permessi del '
              'browser disattivati). Nessun sistema è sicuro al cento per cento, ma non avendo dati da custodire '
              'il rischio per i tuoi dati è minimo.',
              'The site uses HTTPS only, loads no third party scripts and applies strict security rules (Content '
              'Security Policy, no embedding in other sites, no referrer, browser permissions disabled). No system '
              'is one hundred percent secure, but since we hold no data the risk to your data is minimal.'),
        ]),
        LegalSection(tr('9. I tuoi diritti', '9. Your rights'), [
          tr('Hai i diritti previsti dagli artt. 15-22 GDPR (accesso, rettifica, cancellazione, limitazione, '
              'portabilità, opposizione) e il diritto di presentare reclamo al Garante per la protezione dei dati '
              'personali (garanteprivacy.it) o all’autorità del tuo Paese. Dato che non conserviamo dati che ti '
              'riguardano, le richieste riguarderanno di solito i log tecnici del fornitore di hosting, per i quali '
              'ti aiuteremo a contattarlo.',
              'You have the rights set out in GDPR arts. 15-22 (access, rectification, erasure, restriction, '
              'portability, objection) and the right to lodge a complaint with the Italian Data Protection '
              'Authority (garanteprivacy.it) or the authority in your country. Since we keep no data about you, '
              'requests will usually concern the hosting provider’s technical logs, and we will help you reach it.'),
        ]),
        LegalSection(tr('10. Modifiche', '10. Changes'), [
          tr('Se cambiamo questa informativa aggiorneremo versione e data in alto. Le modifiche importanti saranno '
              'segnalate nell’app. In caso di differenze tra la versione italiana e quella inglese prevale quella '
              'italiana.',
              'If we change this policy we will update the version and date at the top. Important changes will be '
              'announced in the app. If the Italian and English versions differ, the Italian one prevails.'),
        ]),
      ],
    );

LegalDoc termsDoc() => LegalDoc(
      tr('Termini di utilizzo', 'Terms of Use'),
      tr('Versione $kAppVersion, aggiornata il $_updated. Usando il sito accetti questi termini. Se non li '
          'accetti, non usare Algory.',
          'Version $kAppVersion, updated on $_updated. By using the website you accept these terms. If you do '
          'not accept them, do not use Algory.'),
      [
        LegalSection(tr('1. Il servizio', '1. The service'), [
          tr('Algory è uno strumento didattico gratuito per costruire diagrammi di flusso, eseguirli passo passo, '
              'vederne lo pseudocodice e salvarli in file .fprg, PDF o PNG. È fornito da $_author senza costi, senza '
              'account e senza alcun obbligo di assistenza, aggiornamento o disponibilità.',
              'Algory is a free educational tool to build flowcharts, run them step by step, see their pseudocode '
              'and save them as .fprg, PDF or PNG files. It is provided by $_author free of charge, without accounts '
              'and without any obligation of support, updates or availability.'),
          tr('I minori possono usarlo sotto la responsabilità di un genitore o di un insegnante, quando richiesto '
              'dalla legge del loro Paese.',
              'Minors may use it under the responsibility of a parent or teacher where the law of their country '
              'requires it.'),
        ]),
        LegalSection(tr('2. Uso didattico, nessuna garanzia', '2. Educational use, no warranty'), [
          tr('Algory è fornito «così com’è» e «come disponibile». Facciamo il possibile perché esecuzione, '
              'pseudocodice, domande e file siano corretti, ma, nei limiti consentiti dalla legge, non garantiamo che '
              'siano privi di errori, completi, aggiornati o adatti a uno scopo particolare, né che i file siano letti '
              'allo stesso modo da altri programmi, né che il servizio sia sempre disponibile o privo di difetti.',
              'Algory is provided "as is" and "as available". We do our best to make execution, pseudocode, '
              'questions and files correct but, to the extent permitted by law, we do not warrant that they are error '
              'free, complete, up to date or fit for a particular purpose, nor that files are read the same way by '
              'other programs, nor that the service is always available or free of defects.'),
          tr('Algory non è uno strumento professionale e non fornisce consulenza. Non usarlo come unica fonte per '
              'attività professionali o dove un errore può causare danni. Controlla sempre i lavori importanti, per '
              'esempio prima di consegnare un compito o una verifica, e tieni una copia dei file .fprg che ti servono.',
              'Algory is not a professional tool and gives no advice. Do not use it as the sole source for '
              'professional work or wherever an error could cause harm. Always check important work, for example '
              'before handing in homework or a test, and keep a copy of the .fprg files you need.'),
        ]),
        LegalSection(tr('3. Limitazione di responsabilità', '3. Limitation of liability'), [
          tr('Nella misura massima consentita dalla legge, $_author non risponde di danni diretti, indiretti, '
              'incidentali o consequenziali derivanti dall’uso o dall’impossibilità di usare Algory, inclusi errori '
              'nell’esecuzione o nei file, voti o valutazioni, perdita dei programmi salvati nel browser, '
              'interruzioni del servizio o contenuti di siti esterni.',
              'To the maximum extent permitted by law, $_author is not liable for any direct, indirect, incidental '
              'or consequential damage arising from the use of, or inability to use, Algory, including errors in '
              'execution or files, grades or assessments, loss of programs saved in the browser, service '
              'interruptions or content of external sites.'),
          tr('Nulla in questi termini esclude o limita la responsabilità che per legge non può essere esclusa o '
              'limitata, come quella per dolo o colpa grave (art. 1229 c.c.), né i diritti inderogabili dei '
              'consumatori previsti dal Codice del consumo o dalla legge del tuo Paese.',
              'Nothing in these terms excludes or limits liability that cannot be excluded or limited by law, such '
              'as liability for wilful misconduct or gross negligence, nor the mandatory rights of consumers under '
              'the law of your country.'),
        ]),
        LegalSection(tr('4. Uso consentito', '4. Acceptable use'), [
          tr('Puoi usare Algory liberamente per studio personale e in classe. Sul sito pubblicato non è consentito '
              'tentare di comprometterne, sovraccaricarne o aggirarne la sicurezza, inviare richieste automatizzate '
              'in modo massivo, usarlo per attività illecite o far credere che una versione modificata sia quella '
              'ufficiale. Possiamo limitare l’accesso in caso di abusi.',
              'You may use Algory freely for personal study and in class. On the published website you may not try '
              'to compromise, overload or bypass its security, send automated requests in bulk, use it for unlawful '
              'purposes or pass off a modified version as the official one. We may restrict access in case of abuse.'),
        ]),
        LegalSection(tr('5. I tuoi programmi', '5. Your programs'), [
          tr('I diagrammi che costruisci sono tuoi. Sei responsabile di quello che scrivi nei programmi, dei file che '
              'scegli di condividere e di dove li pubblichi. Puoi usare il nome e il logo di Algory solo per indicare '
              'che un contenuto è stato fatto con Algory.',
              'The flowcharts you build are yours. You are responsible for what you write in your programs, for the '
              'files you choose to share and for where you post them. You may use the Algory name and logo only to '
              'show that content was made with Algory.'),
        ]),
        LegalSection(tr('6. Codice aperto, licenze e marchi', '6. Open source, licences and trademarks'), [
          tr('Il codice di Algory è pubblicato su $kRepoUrl con licenza MIT. Per l’uso del codice valgono i termini '
              'di quella licenza, che prevalgono su questi in caso di conflitto e includono a loro volta '
              'l’esclusione di garanzia. Questi termini regolano l’uso del sito pubblicato.',
              'Algory’s code is published at $kRepoUrl under the MIT licence. Use of the code is governed by that '
              'licence, which prevails over these terms in case of conflict and also includes a warranty '
              'disclaimer. These terms govern the use of the published website.'),
          tr('I caratteri Roboto (Apache 2.0), JetBrains Mono, VT323 e Silkscreen (SIL Open Font License 1.1) sono '
              'distribuiti dai rispettivi autori (vedi Impostazioni, Licenze). Algory è un progetto indipendente. '
              'Legge e scrive file in formato .fprg solo per compatibilità; gli altri marchi citati appartengono ai '
              'rispettivi titolari e sono usati solo a scopo descrittivo.',
              'The Roboto (Apache 2.0), JetBrains Mono, VT323 and Silkscreen (SIL Open Font License 1.1) typefaces '
              'are distributed by their authors (see Settings, Licences). Algory is an independent project. It reads '
              'and writes files in the .fprg format only for compatibility; other trademarks mentioned belong to '
              'their owners and are used for descriptive purposes only.'),
        ]),
        LegalSection(tr('7. Link esterni e donazioni', '7. External links and donations'), [
          tr('Algory contiene link a servizi di terzi come GitHub e PayPal. Non controlliamo questi servizi e non '
              'siamo responsabili dei loro contenuti, della loro disponibilità o del loro trattamento dei dati.',
              'Algory contains links to third party services such as GitHub and PayPal. We do not control these '
              'services and are not responsible for their content, availability or handling of data.'),
          tr('Algory è e resta gratuito, con tutte le funzioni disponibili per tutti. Una donazione tramite il link '
              '«Offrimi un caffè» non è obbligatoria in nessun caso: è un regalo spontaneo e facoltativo. Non sblocca '
              'funzioni, non dà diritto a prestazioni, assistenza o priorità e non crea alcun rapporto contrattuale. '
              'Il pagamento è gestito da PayPal secondo i suoi termini; per problemi con un pagamento puoi rivolgerti '
              'a PayPal o scriverci come indicato nella sezione Contatti.',
              'Algory is and stays free, with every feature available to everyone. A donation through the "Buy me a '
              'coffee" link is never required: it is a spontaneous, optional gift. It unlocks no features, gives no '
              'right to any service, support or priority, and creates no contract. The payment is handled by PayPal '
              'under its own terms; for problems with a payment you can contact PayPal or reach us as described in '
              'the Contact section.'),
        ]),
        LegalSection(tr('8. Disponibilità e modifiche', '8. Availability and changes'), [
          tr('Possiamo modificare, sospendere o chiudere Algory, in tutto o in parte, in qualsiasi momento e senza '
              'preavviso. Possiamo aggiornare questi termini. La versione in vigore è sempre quella pubblicata '
              'nell’app, con versione e data in alto, e continuare a usare Algory dopo una modifica significa '
              'accettarla.',
              'We may change, suspend or discontinue Algory, in whole or in part, at any time and without notice. We '
              'may update these terms. The version in force is always the one published in the app, with version '
              'and date at the top, and continuing to use Algory after a change means accepting it.'),
        ]),
        LegalSection(tr('9. Clausole finali', '9. Final clauses'), [
          tr('Se una clausola risulta invalida o inapplicabile, le altre restano valide. Il mancato esercizio di '
              'un diritto non vale come rinuncia. Questi termini, insieme all’informativa sulla privacy, sono '
              'l’intero accordo tra te e noi su Algory. In caso di differenze tra la versione italiana e quella '
              'inglese prevale quella italiana.',
              'If any clause is found invalid or unenforceable, the others remain in force. Not exercising a right '
              'is not a waiver of it. These terms, together with the privacy policy, are the entire agreement '
              'between you and us about Algory. If the Italian and English versions differ, the Italian one '
              'prevails.'),
        ]),
        LegalSection(tr('10. Legge applicabile', '10. Governing law'), [
          tr('Questi termini sono regolati dalla legge italiana. Se sei un consumatore restano salve le tutele '
              'inderogabili della legge del tuo Paese di residenza e la competenza del giudice del luogo in cui '
              'risiedi.',
              'These terms are governed by Italian law. If you are a consumer you keep the mandatory protections '
              'of the law of your country of residence and the right to bring proceedings in your local courts.'),
        ]),
        LegalSection(tr('11. Contatti', '11. Contact'), [
          tr('Per segnalazioni, errori o domande puoi contattarci $_contact',
              'For reports, bugs or questions you can contact us $_contact'),
        ]),
      ],
    );
