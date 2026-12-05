/// The main screen: diagram, run controls, console, variables, pseudocode.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/config.dart';
import '../app/settings.dart';
import '../app/theme.dart';
import '../engine/runner.dart';
import '../model/examples.dart';
import '../model/fprg.dart';
import '../model/program.dart';
import '../platform/io.dart';
import '../state/editor.dart';
import 'block_editor.dart';
import 'diagram.dart';
import 'panels.dart';
import 'pdf_export.dart';
import 'settings_screen.dart';
import 'widgets/logo.dart';
import 'widgets/theme_reveal.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

// Kept across language changes (the page is rebuilt with a new key).
final _editor = Editor();
final _runner = Runner();

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  Editor get editor => _editor;
  Runner get runner => _runner;
  final s = AppSettings.instance;
  final _diagram = GlobalKey<DiagramViewState>();
  late final TabController _tabs = TabController(length: 4, vsync: this);
  late final TabController _wideTabs = TabController(length: 2, vsync: this);
  bool _panelOpen = false; // phone: bottom panel expanded
  RunState _lastState = RunState.idle;

  @override
  void initState() {
    super.initState();
    runner.quiz = s.quiz;
    runner.addListener(_onRunner);
    editor.addListener(_onEditor);
    s.addListener(_onSettings);
  }

  @override
  void dispose() {
    runner.removeListener(_onRunner);
    editor.removeListener(_onEditor);
    s.removeListener(_onSettings);
    _tabs.dispose();
    _wideTabs.dispose();
    super.dispose();
  }

  void _onEditor() => setState(() {});
  void _onSettings() => runner.quiz = s.quiz;

  void _onRunner() {
    final st = runner.state;
    if (st != _lastState) {
      if (st == RunState.waitingInput || st == RunState.error) {
        _tabs.animateTo(0);
        _panelOpen = true;
      }
      _lastState = st;
    }
    setState(() {});
  }

  bool get _editable => !runner.isActive;

  // ------------------------------------------------------------ editing

  void _clearMarks() {
    if (!runner.isActive && (runner.current != null || runner.errorNode != null)) {
      runner.current = null;
      runner.errorNode = null;
    }
  }

  Node? _owner(List<Node> list) {
    Node? found;
    walk(editor.program.body, (n) {
      for (final l in childLists(n)) {
        if (identical(l, list)) found = n;
      }
    });
    return found;
  }

  String _where(DHot h) {
    String q(Node n) => '«${blockName(n)} ${_cut(blockText(n))}»';
    if (h.index > 0) return tr('Dopo ', 'After ') + q(h.list[h.index - 1]);
    final o = _owner(h.list);
    if (o == null) return tr('All\'inizio del programma', 'At the start of the program');
    if (o is IfNode) {
      final yes = identical(h.list, o.thenBody);
      return tr('All\'inizio del ramo ${yes ? 'Vero' : 'Falso'} di ', 'At the start of the ${yes ? 'True' : 'False'} branch of ') + q(o);
    }
    return tr('All\'inizio del ciclo ', 'At the start of the loop ') + q(o);
  }

  static String _cut(String s) => s.length > 28 ? '${s.substring(0, 28)}…' : s;

  Future<void> _onHot(DHot h) async {
    final picked = await pickBlock(context, clipboard: editor.clipboard, where: _where(h));
    if (picked == null || !mounted) return;
    var (node, pasted) = picked;
    if (!pasted) {
      final edited = await editBlock(context, node, editor.declaredNames(), isNew: true);
      if (edited == null) return;
      node = edited;
    }
    _clearMarks();
    editor.insert(h.list, h.index, node);
  }

  void _onMove(Node n, DHot h) {
    _clearMarks();
    editor.moveTo(n, h.list, h.index);
    _toast(tr('${blockName(n)} spostato', '${blockName(n)} moved'), undo: true);
  }

  Future<void> _onNode(Node n) async {
    if (!_editable) {
      _toast(tr('Fermare il programma per modificare il diagramma', 'Stop the program to edit the diagram'));
      return;
    }
    final loc = editor.locate(n);
    if (loc == null) return;
    final (list, i) = loc;
    final a = await blockMenu(context, n, canUp: i > 0, canDown: i < list.length - 1);
    if (a == null || !mounted) return;
    _clearMarks();
    switch (a) {
      case BlockAction.edit:
        await _edit(n);
      case BlockAction.up:
        editor.move(n, -1);
      case BlockAction.down:
        editor.move(n, 1);
      case BlockAction.duplicate:
        editor.duplicate(n);
      case BlockAction.copy:
        editor.clipboard = n.clone();
        _toast(tr('Copiato: toccare un + per incollarlo', 'Copied: tap a + to paste it'));
      case BlockAction.cut:
        editor.clipboard = n.clone();
        editor.remove(n);
        _toast(tr('Tagliato: toccare un + per incollarlo', 'Cut: tap a + to paste it'));
      case BlockAction.delete:
        editor.remove(n);
        _toast(tr('${blockName(n)} eliminato', '${blockName(n)} deleted'), undo: true);
    }
  }

  Future<void> _edit(Node n) async {
    final edited = await editBlock(context, n, editor.declaredNames());
    if (edited == null) return;
    final loc = editor.locate(n);
    if (loc == null) return;
    editor.change(() => loc.$1[loc.$2] = edited);
  }

  void _toast(String msg, {bool undo = false}) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      width: MediaQuery.sizeOf(context).width > 600 ? 480 : null,
      action: undo ? SnackBarAction(label: tr('Annulla', 'Undo'), onPressed: editor.undo) : null,
    ));
  }

  // ------------------------------------------------------------ files

  String get _title => editor.fileName.isNotEmpty
      ? editor.fileName
      : (editor.program.name.isNotEmpty ? editor.program.name : tr('Senza titolo', 'Untitled'));

  bool get _hasName => editor.fileName.isNotEmpty || editor.program.name.isNotEmpty;

  String _cleanName(String s) =>
      s.trim().replaceAll(RegExp(r'\.fprg$', caseSensitive: false), '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  Future<String?> _askName(String title, {String? ok}) {
    final c = TextEditingController(text: _hasName ? _title : '');
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          autocorrect: false,
          decoration: InputDecoration(
              labelText: tr('Nome del file', 'File name'), hintText: tr('Cognome_Nome', 'Surname_Name'), suffixText: '.fprg'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annulla', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: Text(ok ?? tr('Salva', 'Save'))),
        ],
      ),
    );
  }

  /// The file name to use: the title, or asks for one if there is none.
  Future<String?> _nameForFile(String title, {String? ok}) async {
    if (_hasName) return _cleanName(_title);
    final name = await _askName(title, ok: ok);
    if (name == null || _cleanName(name).isEmpty) return null;
    editor.rename(name);
    return _cleanName(name);
  }

  Future<void> _open() async {
    try {
      final f = await pickFile();
      if (f == null || !mounted) return;
      final p = parseFprg(f.text);
      runner.reset();
      editor.load(p, _cleanName(f.name));
      _warnUnsupported(p);
    } on FprgException catch (e) {
      _toast(e.message);
    } catch (e) {
      _toast(tr('Non riesco ad aprire il file: $e', 'Cannot open the file: $e'));
    }
  }

  void _warnUnsupported(Program p) {
    var odd = p.otherFunctions.isNotEmpty;
    walk(p.body, (n) => odd = odd || n is CallNode || n is UnknownNode);
    if (odd) {
      _toast(tr('Il file usa funzioni o blocchi che questa app mostra e salva, ma non esegue',
          'The file uses functions or blocks that this app shows and saves, but does not run'));
    }
  }

  Future<void> _saveFile() async {
    final n = await _nameForFile(tr('Salva il file .fprg', 'Save the .fprg file'));
    if (n == null) return;
    downloadText(editor.fileText(), '$n.fprg');
    _toast(tr('File $n.fprg scaricato (cartella Download)', 'File $n.fprg downloaded (Downloads folder)'));
  }

  bool _pdfBusy = false;

  Future<void> _exportPdf() async {
    if (_pdfBusy) return;
    final n = await _nameForFile(tr('Esporta in PDF', 'Export to PDF'), ok: tr('Esporta', 'Export'));
    if (n == null) return;
    _pdfBusy = true;
    _toast(tr('Preparo il PDF…', 'Making the PDF…'));
    try {
      final bytes = await buildPdf(editor.program, n, runner);
      downloadBytes(bytes, '$n.pdf', 'application/pdf');
      if (mounted) _toast(tr('File $n.pdf scaricato (cartella Download)', 'File $n.pdf downloaded (Downloads folder)'));
    } catch (e) {
      if (mounted) _toast(tr('PDF non riuscito: $e', 'PDF failed: $e'));
    } finally {
      _pdfBusy = false;
    }
  }

  Future<void> _exportPng() async {
    if (_pdfBusy) return;
    final n = await _nameForFile(tr('Salva come immagine', 'Save as image'), ok: tr('Salva', 'Save'));
    if (n == null) return;
    _pdfBusy = true;
    try {
      final bytes = await buildPng(editor.program);
      downloadBytes(bytes, '$n.png', 'image/png');
      if (mounted) _toast(tr('Immagine $n.png scaricata (cartella Download)', 'Image $n.png downloaded (Downloads folder)'));
    } catch (e) {
      if (mounted) _toast(tr('Immagine non riuscita: $e', 'Image failed: $e'));
    } finally {
      _pdfBusy = false;
    }
  }

  Future<void> _share() async {
    final n = await _nameForFile(tr('Condividi il file .fprg', 'Share the .fprg file'), ok: tr('Condividi', 'Share'));
    if (n == null) return;
    final ok = await shareText(editor.fileText(), '$n.fprg');
    if (ok != false || !mounted) return;
    // Sharing did not work here: download the file instead.
    downloadText(editor.fileText(), '$n.fprg');
    _toast(tr('Condivisione non disponibile: file $n.fprg scaricato (cartella Download)',
        'Sharing not available: file $n.fprg downloaded (Downloads folder)'));
  }

  Future<void> _saveInBrowser() async {
    final n = await _nameForFile(tr('Salva nel browser', 'Save in the browser'));
    if (n == null) return;
    editor.saveInBrowser(n);
    _toast(tr('Salvato in questo browser. Per consegnarlo usare «Salva file .fprg»',
        'Saved in this browser. To hand it in use «Save .fprg file»'));
  }

  Future<void> _openFromBrowser() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => StatefulBuilder(builder: (context, setLocal) {
        final names = editor.savedNames();
        final cs = context.cs;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .75),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _sheetTitle(context, tr('Salvati nel browser', 'Saved in the browser')),
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 4, 2, 10),
                  child: Text(
                      tr('Restano solo su questo dispositivo, in questo browser. Per consegnare un lavoro usare «Salva file .fprg».',
                          'They stay only on this device, in this browser. To hand in work use «Save .fprg file».'),
                      style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                ),
                if (names.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Text(tr('Nessun programma salvato.', 'No saved programs.'),
                        textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                  )
                else
                  Flexible(
                    child: ListView(shrinkWrap: true, children: [
                      for (final n in names)
                        Card(
                          margin: const EdgeInsets.only(bottom: 6),
                          child: ListTile(
                            leading: Icon(Icons.description_outlined, color: cs.primary),
                            title: Text(n, style: const TextStyle(fontWeight: FontWeight.w600)),
                            onTap: () {
                              Navigator.pop(context);
                              runner.reset();
                              editor.openFromBrowser(n);
                            },
                            trailing: IconButton(
                              tooltip: tr('Elimina', 'Delete'),
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () async {
                                final yes = await _confirm(
                                  tr('Eliminare «$n»?', 'Delete «$n»?'),
                                  tr('Il programma sparisce da questo browser e non si può recuperare.',
                                      'The program disappears from this browser and cannot be recovered.'),
                                  tr('Elimina', 'Delete'),
                                );
                                if (yes) {
                                  editor.deleteFromBrowser(n);
                                  setLocal(() {});
                                }
                              },
                            ),
                          ),
                        ),
                    ]),
                  ),
              ]),
            ),
          ),
        );
      }),
    );
  }

  Future<bool> _confirm(String title, String body, String ok) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annulla', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(ok)),
        ],
      ),
    );
    return yes == true;
  }

  Future<void> _newProgram() async {
    if (editor.program.body.isNotEmpty) {
      final yes = await _confirm(
        tr('Nuovo programma?', 'New program?'),
        tr('Il diagramma attuale viene svuotato (si può tornare indietro con Annulla).',
            'The current diagram is cleared (you can go back with Undo).'),
        tr('Nuovo', 'New'),
      );
      if (!yes) return;
    }
    runner.reset();
    editor.newProgram();
  }

  Future<void> _examples() async {
    final ex = await showModalBottomSheet<Example>(
      context: context,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _sheetTitle(c, tr('Esempi', 'Examples')),
            const SizedBox(height: 8),
            for (final e in examples)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  leading: Icon(Icons.lightbulb_outline, color: c.bc.accent),
                  title: Text(e.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(e.description),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pop(c, e),
                ),
              ),
          ]),
        ),
      ),
    );
    if (ex == null) return;
    runner.reset();
    editor.load(ex.build(), ex.it.replaceAll(' ', '_'));
  }

  Future<void> _properties() async {
    final p = editor.program;
    final name = TextEditingController(text: p.name.isEmpty ? editor.fileName : p.name);
    final authors = TextEditingController(text: p.authors);
    final about = TextEditingController(text: p.about);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr('Informazioni sul programma', 'About this program')),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: InputDecoration(labelText: tr('Titolo (anche nome del file)', 'Title (also the file name)'))),
            TextField(controller: authors, decoration: InputDecoration(labelText: tr('Autore', 'Author'))),
            TextField(
                controller: about, maxLines: 3, minLines: 1, decoration: InputDecoration(labelText: tr('Descrizione', 'Description'))),
            const SizedBox(height: 12),
            Text(tr('Questi dati vanno solo dentro il file .fprg.', 'This goes only inside the .fprg file.'),
                style: Theme.of(c).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Annulla', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
        ],
      ),
    );
    if (ok != true) return;
    editor.change(() {
      p.authors = authors.text.trim();
      p.about = about.text.trim();
    });
    if (name.text.trim() != p.name) editor.rename(name.text);
  }

  void _openSettings() =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SettingsScreen()));

  void _help() => showHelp(context);

  static Widget _sheetTitle(BuildContext context, String t) {
    final cs = context.cs;
    return Row(children: [
      Text('>', style: pixelStyle(size: 13, color: cs.primary)),
      const SizedBox(width: 8),
      Expanded(child: Text(t.toUpperCase(), style: pixelStyle(size: 12, color: cs.onSurface))),
    ]);
  }

  /// The main menu, as a sheet: files, browser, examples, settings.
  Future<void> _menu() async {
    final e = _editable;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (c) {
        final cs = c.cs;
        Widget big(String id, IconData icon, String label, String sub, {bool enabled = true, bool primary = false}) => Expanded(
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Material(
                  color: primary ? cs.primary.withValues(alpha: .16) : cs.surfaceContainerHigh,
                  shape: RoundedRectangleBorder(
                      borderRadius: appLook.br(12),
                      side: BorderSide(color: primary ? cs.primary.withValues(alpha: .5) : cs.outlineVariant)),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: enabled ? () => Navigator.pop(c, id) : null,
                    child: Opacity(
                      opacity: enabled ? 1 : .4,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(12, 14, 10, 12),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(icon, color: primary ? cs.primary : cs.onSurface),
                          const SizedBox(height: 8),
                          Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(sub, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant), maxLines: 2),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            );
        Widget row(String id, IconData icon, String label, {String? sub, bool enabled = true}) => ListTile(
              enabled: enabled,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              leading: Icon(icon),
              title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: sub == null ? null : Text(sub, style: const TextStyle(fontSize: 12)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.pop(c, id),
            );
        final saved = editor.savedNames().length;
        return ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .9),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                  child: Row(children: [
                    const PixelLogo(size: 30),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(_title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16), overflow: TextOverflow.ellipsis),
                        Text(
                            tr('${_count()} blocchi · salvato in automatico in questo browser',
                                '${_count()} blocks · autosaved in this browser'),
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                      ]),
                    ),
                    IconButton(
                      tooltip: tr('Titolo e autore', 'Title and author'),
                      onPressed: e ? () => Navigator.pop(c, 'props') : null,
                      icon: const Icon(Icons.edit_note),
                    ),
                  ]),
                ),
                Row(children: [
                  big('new', Icons.note_add_outlined, tr('Nuovo', 'New'), tr('diagramma vuoto', 'empty diagram'), enabled: e),
                  big('open', Icons.folder_open, tr('Apri', 'Open'), tr('file .fprg', '.fprg file'), enabled: e),
                ]),
                Row(children: [
                  big('save', Icons.download, tr('Salva file', 'Save file'), tr('.fprg da consegnare', '.fprg to hand in'), primary: true),
                  if (canShareFiles())
                    big('share', Icons.ios_share, tr('Condividi', 'Share'), tr('Classroom, Drive, mail', 'Classroom, Drive, mail'))
                  else
                    big('bsave', Icons.bookmark_add_outlined, tr('Salva qui', 'Save here'), tr('nel browser', 'in the browser')),
                ]),
                const SizedBox(height: 6),
                row('pdf', Icons.picture_as_pdf_outlined, tr('Esporta in PDF', 'Export to PDF'),
                    sub: runner.console.isEmpty
                        ? tr('diagramma e pseudocodice (dopo un\'esecuzione anche console e traccia)',
                            'diagram and pseudocode (after a run, console and trace too)')
                        : tr('diagramma, pseudocodice, console, variabili e traccia',
                            'diagram, pseudocode, console, variables and trace')),
                row('png', Icons.image_outlined, tr('Salva come immagine PNG', 'Save as PNG image'),
                    sub: tr('il diagramma, da incollare in slide e documenti', 'the diagram, to paste into slides and documents')),
                if (canShareFiles()) row('bsave', Icons.bookmark_add_outlined, tr('Salva nel browser', 'Save in the browser')),
                row('bopen', Icons.bookmarks_outlined, tr('Salvati nel browser', 'Saved in the browser'),
                    sub: saved == 0 ? tr('nessuno', 'none') : tr('$saved programmi', '$saved programs'), enabled: e),
                row('examples', Icons.lightbulb_outline, tr('Esempi', 'Examples'),
                    sub: tr('Indovina il numero, Tabellina, Somma', 'Guess the number, Times table, Sum'), enabled: e),
                row('help', Icons.help_outline, tr('Come si usa', 'How to use it')),
                const Divider(height: 18),
                Row(children: [
                  Expanded(
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: 'it', label: Text('IT')),
                        ButtonSegment(value: 'en', label: Text('EN')),
                      ],
                      selected: {s.lang},
                      onSelectionChanged: (v) {
                        Navigator.pop(c);
                        s.setLang(v.first);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Builder(
                    builder: (b) => IconButton.filledTonal(
                      tooltip: tr('Tema chiaro/scuro', 'Light/dark theme'),
                      onPressed: () => switchTheme(b, b.isDark ? ThemeMode.light : ThemeMode.dark, from: centerOf(b)),
                      icon: Icon(b.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                    ),
                  ),
                  const SizedBox(width: 4),
                  IconButton.filledTonal(
                    tooltip: tr('Impostazioni', 'Settings'),
                    onPressed: () => Navigator.pop(c, 'settings'),
                    icon: const Icon(Icons.tune),
                  ),
                ]),
                const SizedBox(height: 10),
                Text(tr('Niente account, niente tracciamento: tutto resta su questo dispositivo.',
                        'No account, no tracking: everything stays on this device.'),
                    textAlign: TextAlign.center, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
              ]),
            ),
          ),
        );
      },
    );
    switch (action) {
      case 'new':
        _newProgram();
      case 'open':
        _open();
      case 'save':
        _saveFile();
      case 'share':
        _share();
      case 'pdf':
        _exportPdf();
      case 'png':
        _exportPng();
      case 'bsave':
        _saveInBrowser();
      case 'bopen':
        _openFromBrowser();
      case 'examples':
        _examples();
      case 'props':
        _properties();
      case 'help':
        _help();
      case 'settings':
        _openSettings();
    }
  }

  int _count() {
    var n = 0;
    walk(editor.program.body, (_) => n++);
    return n;
  }

  // ------------------------------------------------------------ running

  void _run() {
    _clearMarks();
    if (runner.state != RunState.paused) _tabs.animateTo(0);
    runner.run(editor.program);
  }

  void _step() {
    if (!runner.isActive) {
      _tabs.animateTo(1);
      _wideTabs.animateTo(0);
    }
    runner.step(editor.program);
  }

  Widget _runBar(bool compact) {
    final st = runner.state;
    final paused = st == RunState.paused;
    final active = runner.isActive;
    final running = st == RunState.running && !runner.stepMode;
    final cs = context.cs;
    final status = switch (st) {
      RunState.idle => '',
      RunState.running => runner.stepMode ? '' : tr('In esecuzione…', 'Running…'),
      RunState.paused => runner.question != null
          ? tr('Rispondere alla domanda', 'Answer the question')
          : tr('Il blocco evidenziato è il prossimo', 'The highlighted block is next'),
      RunState.waitingInput => tr('Aspetta un valore nella console', 'Waiting for a value in the console'),
      RunState.finished => tr('Terminato', 'Finished'),
      RunState.error => tr('Errore', 'Error'),
      RunState.stopped => tr('Fermato', 'Stopped'),
    };
    final pad = compact ? const EdgeInsets.symmetric(horizontal: 12) : null;
    return Container(
      decoration: BoxDecoration(
        color: context.bc.panel,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(children: [
        FilledButton.icon(
          style: FilledButton.styleFrom(padding: pad),
          onPressed: running || st == RunState.waitingInput ? null : _run,
          icon: const Icon(Icons.play_arrow),
          label: Text(paused ? tr('Continua', 'Continue') : tr('Esegui', 'Run')),
        ),
        const SizedBox(width: 6),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(padding: pad),
          onPressed: st == RunState.waitingInput || (runner.question != null && !runner.question!.answered) ? null : _step,
          icon: const Icon(Icons.skip_next),
          label: Text(tr('Passo', 'Step')),
        ),
        const SizedBox(width: 4),
        IconButton(
          tooltip: tr('Ferma', 'Stop'),
          onPressed: active ? runner.stop : null,
          icon: const Icon(Icons.stop_circle_outlined),
        ),
        IconButton(
          tooltip: s.quiz
              ? tr('Domande nel passo passo: attive', 'Questions in step mode: on')
              : tr('Domande nel passo passo: spente', 'Questions in step mode: off'),
          isSelected: s.quiz,
          onPressed: () {
            s.setQuiz(!s.quiz);
            _toast(s.quiz
                ? tr('Con «Passo» Algory chiede il valore delle variabili e delle condizioni',
                    'With «Step» Algory asks for the value of variables and conditions')
                : tr('Domande spente', 'Questions off'));
          },
          icon: const Icon(Icons.quiz_outlined),
          selectedIcon: Icon(Icons.quiz, color: cs.primary),
        ),
        PopupMenuButton<Speed>(
          tooltip: tr('Velocità', 'Speed'),
          icon: const Icon(Icons.speed),
          initialValue: runner.speed,
          onSelected: (v) => setState(() => runner.speed = v),
          itemBuilder: (_) => [
            for (final v in Speed.values)
              CheckedPopupMenuItem(value: v, checked: v == runner.speed, child: Text('${tr('Velocità', 'Speed')}: ${v.label.toLowerCase()}')),
          ],
        ),
        if (!compact && status.isNotEmpty) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(status,
                overflow: TextOverflow.ellipsis, style: TextStyle(color: st == RunState.error ? cs.error : cs.onSurfaceVariant)),
          ),
        ],
        if (!compact && runner.quiz && runner.quizAsked > 0) ...[
          const Spacer(),
          Text('${runner.quizRight}/${runner.quizAsked}', style: monoStyle(size: 13, weight: FontWeight.w700, color: cs.primary)),
          const SizedBox(width: 8),
        ],
      ]),
    );
  }

  // ------------------------------------------------------------ layout

  Widget _diagramArea(bool phone) {
    final cs = context.cs;
    final q = runner.question;
    return Stack(children: [
      Positioned.fill(
        child: ColoredBox(
          color: cs.surface,
          child: DiagramView(
            key: _diagram,
            program: editor.program,
            version: editor.version,
            viewKey: editor.loadCount,
            editable: _editable,
            current: runner.current,
            error: runner.errorNode,
            onTapHot: _onHot,
            onTapNode: _onNode,
            onMove: _onMove,
          ),
        ),
      ),
      if (q == null)
        Positioned(
          right: 10,
          bottom: 10,
          child: Material(
            color: context.bc.panelHi,
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: appLook.br(12), side: BorderSide(color: cs.outlineVariant)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              IconButton(tooltip: tr('Ingrandisci', 'Zoom in'), onPressed: () => _diagram.currentState?.zoom(1.25), icon: const Icon(Icons.add)),
              IconButton(
                  tooltip: tr('Riduci', 'Zoom out'), onPressed: () => _diagram.currentState?.zoom(1 / 1.25), icon: const Icon(Icons.remove)),
              IconButton(
                  tooltip: tr('Adatta allo schermo', 'Fit to screen'),
                  onPressed: () => _diagram.currentState?.fit(),
                  icon: const Icon(Icons.fit_screen_outlined)),
            ]),
          ),
        ),
      if (q != null)
        Positioned(
          left: 10,
          right: 10,
          bottom: 10,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: QuizCard(runner: runner, onNext: _step),
            ),
          ),
        ),
      if (editor.program.body.isEmpty)
        Positioned(
          left: 12,
          right: 70,
          bottom: 12,
          child: Center(
            child: Material(
              color: context.bc.panelHi,
              shape: RoundedRectangleBorder(borderRadius: appLook.br(12), side: BorderSide(color: cs.outlineVariant)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(
                      tr('Toccare il + sulla freccia per inserire il primo blocco.',
                          'Tap the + on the arrow to insert the first block.'),
                      textAlign: TextAlign.center),
                  const SizedBox(height: 6),
                  TextButton.icon(
                    onPressed: _examples,
                    icon: const Icon(Icons.lightbulb_outline, size: 18),
                    label: Text(tr('Aprire un esempio', 'Open an example')),
                  ),
                ]),
              ),
            ),
          ),
        ),
      if (runner.state == RunState.error && runner.errorMessage != null)
        Positioned(
          left: 12,
          right: 12,
          top: 12,
          child: Material(
            color: cs.errorContainer,
            borderRadius: appLook.br(10),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
              child: Row(children: [
                Icon(Icons.error_outline, color: cs.onErrorContainer),
                const SizedBox(width: 10),
                Expanded(child: Text(runner.errorMessage!, style: TextStyle(color: cs.onErrorContainer))),
                IconButton(
                  tooltip: tr('Chiudi', 'Close'),
                  onPressed: () => setState(runner.reset),
                  icon: Icon(Icons.close, color: cs.onErrorContainer),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }

  Widget _tabbedPanel({required bool phone}) {
    final tabs = TabBar(
      controller: _tabs,
      isScrollable: false,
      labelPadding: EdgeInsets.zero,
      dividerHeight: 0,
      onTap: (_) {
        if (phone) setState(() => _panelOpen = true);
      },
      tabs: [
        Tab(text: tr('Console', 'Console')),
        Tab(text: tr('Variabili', 'Variables')),
        Tab(text: tr('Traccia', 'Trace')),
        Tab(text: tr('Codice', 'Code')),
      ],
    );
    final views = TabBarView(
      controller: _tabs,
      physics: const NeverScrollableScrollPhysics(),
      children: [
        ConsolePanel(runner: runner),
        VariablesPanel(runner: runner),
        TracePanel(runner: runner),
        PseudoPanel(program: editor.program, current: runner.current, version: editor.version),
      ],
    );
    if (!phone) return Column(children: [tabs, const Divider(height: 1), Expanded(child: views)]);
    return Column(children: [
      Row(children: [
        Expanded(child: tabs),
        IconButton(
          tooltip: _panelOpen ? tr('Riduci', 'Collapse') : tr('Apri', 'Expand'),
          onPressed: () => setState(() => _panelOpen = !_panelOpen),
          icon: Icon(_panelOpen ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up),
        ),
      ]),
      if (_panelOpen) ...[const Divider(height: 1), Expanded(child: views)],
    ]);
  }

  Widget _widePanel() => Column(children: [
        _PanelTitle(tr('Console', 'Console')),
        Expanded(flex: 3, child: ConsolePanel(runner: runner)),
        const Divider(height: 1),
        TabBar(
            controller: _wideTabs,
            dividerHeight: 0,
            tabs: [Tab(text: tr('Variabili', 'Variables')), Tab(text: tr('Traccia', 'Trace'))]),
        const Divider(height: 1),
        Expanded(
          flex: 2,
          child: TabBarView(
            controller: _wideTabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [VariablesPanel(runner: runner), TracePanel(runner: runner)],
          ),
        ),
      ]);

  PreferredSizeWidget _appBar(bool phone) {
    final cs = context.cs;
    return AppBar(
      toolbarHeight: 58,
      titleSpacing: phone ? 8 : 14,
      title: Row(children: [
        Tooltip(
          message: tr('Come si usa', 'How to use it'),
          child: InkWell(
            onTap: _help,
            borderRadius: appLook.br(8),
            child: Padding(padding: const EdgeInsets.all(2), child: phone ? const PixelLogo(size: 30) : const AlgoryLogo(size: 28)),
          ),
        ),
        SizedBox(width: phone ? 8 : 16),
        if (!phone) Container(width: 1, height: 26, color: cs.outlineVariant, margin: const EdgeInsets.only(right: 10)),
        Flexible(
          child: TitleField(
            key: ValueKey('title-${editor.loadCount}'),
            title: _hasName ? _title : '',
            placeholder: tr('Senza titolo', 'Untitled'),
            enabled: true,
            onSubmit: (t) {
              if (t.trim() != _title || !_hasName) editor.rename(t);
            },
          ),
        ),
      ]),
      actions: [
        IconButton(
            tooltip: tr('Annulla (Ctrl+Z)', 'Undo (Ctrl+Z)'),
            onPressed: editor.canUndo && _editable ? editor.undo : null,
            icon: const Icon(Icons.undo)),
        IconButton(
            tooltip: tr('Ripeti (Ctrl+Y)', 'Redo (Ctrl+Y)'),
            onPressed: editor.canRedo && _editable ? editor.redo : null,
            icon: const Icon(Icons.redo)),
        if (!phone) ...[
          IconButton(
              tooltip: tr('Apri file .fprg (Ctrl+O)', 'Open .fprg file (Ctrl+O)'),
              onPressed: _editable ? _open : null,
              icon: const Icon(Icons.folder_open_outlined)),
          IconButton(
              tooltip: tr('Salva file .fprg (Ctrl+S)', 'Save .fprg file (Ctrl+S)'), onPressed: _saveFile, icon: const Icon(Icons.download)),
          IconButton(
              tooltip: tr('Esporta in PDF (Ctrl+P)', 'Export to PDF (Ctrl+P)'),
              onPressed: _exportPdf,
              icon: const Icon(Icons.picture_as_pdf_outlined)),
          const SizedBox(width: 4),
          TextButton(
            onPressed: () => s.setLang(s.lang == 'it' ? 'en' : 'it'),
            child: Text(s.lang == 'it' ? 'IT' : 'EN', style: pixelStyle(size: 12, color: cs.primary)),
          ),
          Builder(
            builder: (btn) => IconButton(
              tooltip: tr('Tema chiaro/scuro', 'Light/dark theme'),
              onPressed: () => switchTheme(btn, context.isDark ? ThemeMode.light : ThemeMode.dark, from: centerOf(btn)),
              icon: AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                transitionBuilder: (c, a) => RotationTransition(
                    turns: Tween(begin: .75, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                child: Icon(context.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, key: ValueKey(context.isDark)),
              ),
            ),
          ),
          IconButton(tooltip: tr('Impostazioni', 'Settings'), onPressed: _openSettings, icon: const Icon(Icons.tune)),
        ],
        IconButton(tooltip: tr('Menu', 'Menu'), onPressed: _menu, icon: const Icon(Icons.menu)),
        const SizedBox(width: 4),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth;
      final phone = w < 760;
      final wide = w >= 1180;
      Widget body;
      if (wide) {
        body = Row(children: [
          Expanded(child: _diagramArea(false)),
          const VerticalDivider(width: 1),
          SizedBox(
            width: 330,
            child: Column(children: [
              _PanelTitle(tr('Pseudocodice', 'Pseudocode')),
              Expanded(child: PseudoPanel(program: editor.program, current: runner.current, version: editor.version)),
            ]),
          ),
          const VerticalDivider(width: 1),
          SizedBox(width: 380, child: _widePanel()),
        ]);
      } else if (!phone) {
        body = Row(children: [
          Expanded(child: _diagramArea(false)),
          const VerticalDivider(width: 1),
          SizedBox(width: 360, child: _tabbedPanel(phone: false)),
        ]);
      } else {
        // Phone: while a program runs the panel takes less room, so the
        // diagram with the highlighted block stays readable.
        final share = runner.isActive && runner.state != RunState.waitingInput ? .34 : .42;
        final panelH = _panelOpen ? c.maxHeight * share : 48.0;
        body = Column(children: [
          Expanded(child: _diagramArea(true)),
          const Divider(height: 1),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: panelH,
            child: _tabbedPanel(phone: true),
          ),
        ]);
      }
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () => _editable ? editor.undo() : null,
          const SingleActivator(LogicalKeyboardKey.keyY, control: true): () => _editable ? editor.redo() : null,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _saveFile,
          const SingleActivator(LogicalKeyboardKey.keyP, control: true): _exportPdf,
          const SingleActivator(LogicalKeyboardKey.keyO, control: true): () => _editable ? _open() : null,
          const SingleActivator(LogicalKeyboardKey.f5): _run,
          const SingleActivator(LogicalKeyboardKey.f10): _step,
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            appBar: _appBar(phone),
            body: SafeArea(
              top: false,
              child: Column(children: [
                _runBar(phone),
                Expanded(child: body),
              ]),
            ),
          ),
        ),
      );
    });
  }
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      height: 44,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant))),
      child: Row(children: [
        Text('>', style: pixelStyle(size: 12, color: cs.primary)),
        const SizedBox(width: 8),
        Text(text.toUpperCase(), style: pixelStyle(size: 11, color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

/// The program's title in the app bar: tap to rename it in place.
/// The new title is also the name of the saved file.
class TitleField extends StatefulWidget {
  const TitleField({super.key, required this.title, required this.placeholder, required this.onSubmit, this.enabled = true});
  final String title;
  final String placeholder;
  final bool enabled;
  final ValueChanged<String> onSubmit;
  @override
  State<TitleField> createState() => _TitleFieldState();
}

class _TitleFieldState extends State<TitleField> {
  late final _c = TextEditingController(text: widget.title);
  final _f = FocusNode();
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus && _editing) _done();
    });
  }

  @override
  void didUpdateWidget(TitleField old) {
    super.didUpdateWidget(old);
    if (!_editing && old.title != widget.title) _c.text = widget.title;
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _start() {
    if (!widget.enabled) return;
    setState(() => _editing = true);
    _c.text = widget.title;
    _c.selection = TextSelection(baseOffset: 0, extentOffset: _c.text.length);
    WidgetsBinding.instance.addPostFrameCallback((_) => _f.requestFocus());
  }

  void _done() {
    final t = _c.text.trim();
    setState(() => _editing = false);
    if (t.isNotEmpty && t != widget.title) widget.onSubmit(t);
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    if (_editing) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: TextField(
          controller: _c,
          focusNode: _f,
          autocorrect: false,
          style: TextStyle(fontFamily: kSans, fontSize: 16, fontWeight: FontWeight.w600, color: cs.onSurface),
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _done(),
          onTapOutside: (_) => _f.unfocus(),
          decoration: InputDecoration(
            isDense: true,
            hintText: widget.placeholder,
            suffixText: '.fprg',
            contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            border: OutlineInputBorder(borderRadius: appLook.br(8)),
          ),
        ),
      );
    }
    final empty = widget.title.isEmpty;
    return Tooltip(
      message: tr('Toccare per rinominare (è anche il nome del file)', 'Tap to rename (it is also the file name)'),
      child: InkWell(
        onTap: _start,
        borderRadius: appLook.br(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(
                empty ? widget.placeholder : widget.title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kSans,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: empty ? cs.onSurfaceVariant : cs.onSurface,
                  fontStyle: empty ? FontStyle.italic : null,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Icon(Icons.edit_outlined, size: 15, color: cs.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

/// A short guide, as a sheet.
void showHelp(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 640),
    builder: (c) {
      final cs = c.cs;
      Widget item(IconData icon, String title, String body) => Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(icon, color: cs.primary, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(body, style: TextStyle(color: cs.onSurfaceVariant, height: 1.35)),
                ]),
              ),
            ]),
          );
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .88),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const AlgoryLogo(size: 30),
              const SizedBox(height: 8),
              Text(tr('Diagrammi di flusso da costruire ed eseguire nel browser, anche dal telefono.',
                  'Flowcharts to build and run in the browser, on a phone too.')),
              const SizedBox(height: 18),
              item(Icons.add_circle_outline, tr('Inserire un blocco', 'Insert a block'),
                  tr('Toccare un + su una freccia e scegliere il blocco.', 'Tap a + on an arrow and choose the block.')),
              item(Icons.touch_app_outlined, tr('Modificare, copiare, eliminare', 'Edit, copy, delete'),
                  tr('Toccare un blocco per aprire il suo menu.', 'Tap a block to open its menu.')),
              item(Icons.pan_tool_alt_outlined, tr('Spostare un blocco', 'Move a block'),
                  tr('Tenere premuto il blocco e trascinarlo su un +.', 'Hold the block and drag it onto a +.')),
              item(Icons.open_with, tr('Muoversi nel diagramma', 'Move around the diagram'),
                  tr('Trascinare per spostarsi, due dita o Ctrl + rotella per lo zoom. Il pulsante in basso a destra rimette tutto in vista.',
                      'Drag to move, pinch or Ctrl + wheel to zoom. The button at the bottom right brings everything back into view.')),
              item(Icons.play_arrow, tr('Esegui e Passo', 'Run and Step'),
                  tr('Esegui fa girare tutto il programma. Passo esegue un blocco alla volta e mostra le variabili.',
                      'Run runs the whole program. Step runs one block at a time and shows the variables.')),
              item(Icons.quiz_outlined, tr('Domande', 'Questions'),
                  tr('Con le domande attive, a ogni Passo si indovina il valore di una variabile o se una condizione è vera.',
                      'With questions on, at every Step you guess the value of a variable or whether a condition is true.')),
              item(Icons.download, tr('Salvare e consegnare', 'Save and hand in'),
                  tr('«Salva file» scarica un .fprg, lo stesso formato di Flowgorithm, da caricare su Classroom. Il titolo in alto è il nome del file.',
                      '«Save file» downloads a .fprg, the same format as Flowgorithm, to upload to Classroom. The title at the top is the file name.')),
              item(Icons.shield_outlined, tr('Privacy', 'Privacy'),
                  tr('Niente account, niente pubblicità, niente statistiche. I programmi restano in questo browser e nei file che si salvano.',
                      'No account, no ads, no statistics. Programs stay in this browser and in the files you save.')),
              const SizedBox(height: 4),
              Text(
                tr('$kAppName è un progetto indipendente, non collegato a Flowgorithm.',
                    '$kAppName is an independent project, not affiliated with Flowgorithm.'),
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
              ),
            ]),
          ),
        ),
      );
    },
  );
}
