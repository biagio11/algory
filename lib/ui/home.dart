/// The main screen: diagram, run controls, console, variables, pseudocode.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/config.dart';
import '../app/settings.dart';
import '../app/theme.dart';
import '../content/legal.dart';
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
import 'widgets/sheet.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

// Kept across language changes (the page is rebuilt with a new key).
final _editor = Editor();
final _runner = Runner();

// Files dragged onto the page: listened to once, delivered to the live page.
final _dropOver = ValueNotifier<bool>(false);
void Function(List<PickedFile>)? _onDrop;
var _dropsReady = false;

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  Editor get editor => _editor;
  Runner get runner => _runner;
  final s = AppSettings.instance;
  final _diagram = GlobalKey<DiagramViewState>();
  late final TabController _tabs = TabController(length: 4, vsync: this);
  late final TabController _wideTabs = TabController(length: 2, vsync: this);
  final _pageFocus = FocusNode();
  bool _panelOpen = false; // phone: bottom panel expanded
  RunState _lastState = RunState.idle;

  @override
  void initState() {
    super.initState();
    runner.quiz = s.quiz;
    runner.addListener(_onRunner);
    editor.addListener(_onEditor);
    s.addListener(_onSettings);
    _onDrop = _openFiles;
    if (!_dropsReady) {
      _dropsReady = true;
      listenFileDrops(onHover: (v) => _dropOver.value = v, onDrop: (f) => _onDrop?.call(f));
    }
  }

  @override
  void dispose() {
    runner.removeListener(_onRunner);
    editor.removeListener(_onEditor);
    s.removeListener(_onSettings);
    _tabs.dispose();
    _wideTabs.dispose();
    _pageFocus.dispose();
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

  Future<void> _onHot(DHot h, Rect at) async {
    _pageFocus.requestFocus();
    final picked = await insertMenu(context, at, clipboard: editor.clipboard);
    if (picked == null || !mounted) return;
    final (node,) = picked;
    if (node == null) {
      _clearMarks();
      editor.paste(h.list, h.index);
      return;
    }
    final edited = await editBlock(context, node, editor.declaredNames(), isNew: true);
    if (edited == null) return;
    _clearMarks();
    editor.insert(h.list, h.index, edited);
  }

  void _onMove(List<Node> nodes, DHot h) {
    _clearMarks();
    editor.moveTo(nodes, h.list, h.index);
    _toast(
      nodes.length == 1
          ? tr('${blockName(nodes.first)} spostato', '${blockName(nodes.first)} moved')
          : tr('${blocksName(nodes)} spostati', '${blocksName(nodes)} moved'),
      undo: true,
    );
  }

  Future<void> _onNode(Node n, Rect at) async {
    _pageFocus.requestFocus();
    if (!_editable) {
      _toast(tr('Fermare il programma per modificare il diagramma', 'Stop the program to edit the diagram'));
      return;
    }
    if (editor.selection.isNotEmpty || HardwareKeyboard.instance.isShiftPressed) {
      editor.selectTo(n);
      return;
    }
    final loc = editor.locate(n);
    if (loc == null) return;
    final (list, i) = loc;
    final a = await blockMenu(context, at, n, canUp: i > 0, canDown: i < list.length - 1);
    if (a == null || !mounted) return;
    switch (a) {
      case BlockAction.edit:
        _clearMarks();
        await _edit(n);
      case BlockAction.up:
        _clearMarks();
        editor.move(n, -1);
      case BlockAction.down:
        _clearMarks();
        editor.move(n, 1);
      case BlockAction.select:
        editor.selectTo(n);
      default:
        _blocksAction(a, [n]);
    }
  }

  void _onHold(Node n) {
    _pageFocus.requestFocus();
    editor.selectTo(n);
  }

  /// Copy, cut, duplicate or delete, for one block or the selected ones.
  void _blocksAction(BlockAction a, List<Node> nodes) {
    if (nodes.isEmpty) return;
    if (a != BlockAction.copy) _clearMarks();
    final one = nodes.length == 1;
    switch (a) {
      case BlockAction.copy:
        editor.copy(nodes);
        _toast(one
            ? tr('Copiato: toccare un + e poi Incolla', 'Copied: tap a + and then Paste')
            : tr('${blocksName(nodes)} copiati: toccare un + e poi Incolla', '${blocksName(nodes)} copied: tap a + and then Paste'));
      case BlockAction.cut:
        editor.cut(nodes);
        _toast(one
            ? tr('Tagliato: toccare un + e poi Incolla', 'Cut: tap a + and then Paste')
            : tr('${blocksName(nodes)} tagliati: toccare un + e poi Incolla', '${blocksName(nodes)} cut: tap a + and then Paste'));
      case BlockAction.duplicate:
        editor.duplicate(nodes);
      case BlockAction.delete:
        editor.removeAll(nodes);
        _toast(
          one
              ? tr('${blockName(nodes.first)} eliminato', '${blockName(nodes.first)} deleted')
              : tr('${blocksName(nodes)} eliminati', '${blocksName(nodes)} deleted'),
          undo: true,
        );
      default:
        break;
    }
  }

  /// Keys for the selected blocks. Only when no text field or button has the
  /// focus, so that copying and pasting text keeps working.
  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || !node.hasPrimaryFocus || !_editable) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final kb = HardwareKeyboard.instance;
    final sel = editor.selection;
    if (kb.isControlPressed || kb.isMetaPressed) {
      if (k == LogicalKeyboardKey.keyA) {
        editor.selectAll();
      } else if (k == LogicalKeyboardKey.keyC && sel.isNotEmpty) {
        _blocksAction(BlockAction.copy, sel);
      } else if (k == LogicalKeyboardKey.keyX && sel.isNotEmpty) {
        _blocksAction(BlockAction.cut, sel);
      } else if (k == LogicalKeyboardKey.keyV && editor.clipboard.isNotEmpty) {
        final r = editor.selectedRange;
        if (r == null) {
          _toast(tr('Per incollare: toccare un + e poi Incolla', 'To paste: tap a + and then Paste'));
        } else {
          _clearMarks();
          editor.paste(r.$1, r.$3 + 1);
        }
      } else {
        return KeyEventResult.ignored;
      }
      return KeyEventResult.handled;
    }
    if (sel.isEmpty) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.escape) {
      editor.clearSelection();
    } else if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      _blocksAction(BlockAction.delete, sel);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Future<void> _edit(Node n) async {
    final edited = await editBlock(context, n, editor.declaredNames());
    if (edited == null) return;
    final loc = editor.locate(n);
    if (loc == null) return;
    editor.change(() => loc.$1[loc.$2] = edited);
  }

  void _toast(String msg, {bool undo = false, (String, VoidCallback)? action}) {
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
        persist: false, // goes away by itself, also with a button
        width: MediaQuery.sizeOf(context).width > 600 ? 480 : null,
        action: action != null
            ? SnackBarAction(label: action.$1, onPressed: action.$2)
            : (undo ? SnackBarAction(label: tr('Annulla', 'Undo'), onPressed: editor.undo) : null),
      ),
    );
  }

  // ------------------------------------------------------------ files

  String get _title => editor.fileName.isNotEmpty
      ? editor.fileName
      : (editor.program.name.isNotEmpty ? editor.program.name : tr('Senza titolo', 'Untitled'));

  bool get _hasName => editor.fileName.isNotEmpty || editor.program.name.isNotEmpty;

  String _cleanName(String s) =>
      s.trim().replaceAll(RegExp(r'\.fprg$', caseSensitive: false), '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  Future<String?> _askName(String title, {String? ok}) => askTextSheet(
    context,
    title: title,
    icon: Icons.drive_file_rename_outline,
    label: tr('Nome del file', 'File name'),
    hint: tr('Cognome_Nome', 'Surname_Name'),
    suffix: '.fprg',
    initial: _hasName ? _title : '',
    note: tr('Diventa anche il titolo del programma.', 'It also becomes the title of the program.'),
    ok: ok ?? tr('Salva', 'Save'),
  );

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
      final files = await pickFiles();
      if (files.isNotEmpty && mounted) _openFiles(files);
    } catch (e) {
      _toast(tr('Non riesco ad aprire il file: $e', 'Cannot open the file: $e'));
    }
  }

  String get _fullMsg => tr('Ci sono già $kMaxDocs diagrammi aperti: chiuderne uno per aprirne altri',
      'There are already $kMaxDocs diagrams open: close one to open more');

  /// Opens files chosen or dragged onto the page, each in its own tab.
  void _openFiles(List<PickedFile> files) {
    if (!mounted || files.isEmpty) return;
    if (!_editable) {
      _toast(tr('Fermare il programma per aprire altri file', 'Stop the program to open other files'));
      return;
    }
    final bad = <String>[];
    var opened = 0;
    Program? last;
    for (final f in files) {
      if (!RegExp(r'\.(fprg|xml)$', caseSensitive: false).hasMatch(f.name)) {
        bad.add(f.name);
        continue;
      }
      try {
        final p = parseFprg(f.text);
        if (!editor.open(p, _cleanName(f.name))) {
          _toast(_fullMsg);
          return;
        }
        runner.reset();
        opened++;
        last = p;
      } catch (_) {
        bad.add(f.name);
      }
    }
    if (bad.isNotEmpty) {
      _toast(bad.length == 1
          ? tr('«${bad.first}» non è un diagramma .fprg', '«${bad.first}» is not a .fprg diagram')
          : tr('${bad.length} file non sono diagrammi .fprg', '${bad.length} files are not .fprg diagrams'));
    } else if (opened > 1) {
      _toast(tr('Aperti $opened diagrammi', '$opened diagrams opened'));
    } else if (last != null) {
      _warnUnsupported(last);
    }
  }

  // ------------------------------------------------------------ tabs

  String _docName(Doc d) => d.fileName.isNotEmpty
      ? d.fileName
      : (d.program.name.isNotEmpty ? d.program.name : tr('Senza titolo', 'Untitled'));

  void _selectDoc(int i) {
    if (i == editor.active) return;
    runner.reset();
    editor.select(i);
  }

  void _closeDoc(int i) {
    if (i == editor.active) runner.reset();
    final d = editor.close(i);
    if (!d.blank) {
      _toast(tr('«${_docName(d)}» chiuso', '«${_docName(d)}» closed'),
          action: (tr('Riapri', 'Reopen'), () => editor.reopen(d, i)));
    }
  }

  Widget _docTabs(bool phone) {
    final cs = context.cs;
    final docs = editor.docs;
    return SizedBox(
      height: phone ? 38 : 40,
      child: Row(children: [
        Expanded(
          child: ReorderableListView.builder(
            scrollDirection: Axis.horizontal,
            buildDefaultDragHandles: false,
            padding: EdgeInsets.only(left: phone ? 6 : 10),
            itemCount: docs.length,
            onReorderItem: editor.reorder,
            proxyDecorator: (child, _, _) => Material(color: Colors.transparent, child: child),
            itemBuilder: (c, i) {
              final tab = _DocTab(
                name: _docName(docs[i]),
                maxWidth: phone ? 120 : 170,
                active: i == editor.active,
                onTap: () => _selectDoc(i),
                onClose: _editable || i != editor.active ? () => _closeDoc(i) : null,
              );
              return phone
                  ? ReorderableDelayedDragStartListener(key: ObjectKey(docs[i]), index: i, child: tab)
                  : ReorderableDragStartListener(key: ObjectKey(docs[i]), index: i, child: tab);
            },
          ),
        ),
        IconButton(
          tooltip: tr('Nuovo diagramma', 'New diagram'),
          visualDensity: VisualDensity.compact,
          onPressed: _editable ? _newProgram : null,
          icon: Icon(Icons.add, size: 20, color: cs.onSurfaceVariant),
        ),
        SizedBox(width: phone ? 4 : 8),
      ]),
    );
  }

  void _warnUnsupported(Program p) {
    var odd = p.otherFunctions.isNotEmpty;
    walk(p.body, (n) => odd = odd || n is CallNode || n is UnknownNode);
    if (odd) {
      _toast(
        tr(
          'Il file usa funzioni o blocchi che questa app mostra e salva, ma non esegue',
          'The file uses functions or blocks that this app shows and saves, but does not run',
        ),
      );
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
    _toast(
      tr(
        'Condivisione non disponibile: file $n.fprg scaricato (cartella Download)',
        'Sharing not available: file $n.fprg downloaded (Downloads folder)',
      ),
    );
  }

  Future<void> _saveInBrowser() async {
    final n = await _nameForFile(tr('Salva nel browser', 'Save in the browser'));
    if (n == null) return;
    editor.saveInBrowser(n);
    _toast(
      tr(
        'Salvato in questo browser. Per consegnarlo usare «Salva file .fprg»',
        'Saved in this browser. To hand it in use «Save .fprg file»',
      ),
    );
  }

  Future<void> _openFromBrowser() async {
    await showSheet<void>(
      context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) {
          final names = editor.savedNames();
          final cs = context.cs;
          return SheetBody(
            title: tr('Salvati nel browser', 'Saved in the browser'),
            subtitle: tr('Solo su questo dispositivo, in questo browser', 'Only on this device, in this browser'),
            leading: Icon(Icons.bookmarks_outlined, color: cs.primary),
            children: [
              if (names.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    tr('Nessun programma salvato.', 'No saved programs.'),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant),
                  ),
                )
              else
                for (final n in names)
                  SheetRow(
                    icon: Icons.description_outlined,
                    title: n,
                    onTap: () {
                      Navigator.pop(context);
                      if (editor.openFromBrowser(n)) {
                        runner.reset();
                      } else {
                        _toast(_fullMsg);
                      }
                    },
                    trailing: IconButton(
                      tooltip: tr('Elimina', 'Delete'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final yes = await confirmSheet(
                          context,
                          title: tr('Eliminare «$n»?', 'Delete «$n»?'),
                          body: tr(
                            'Il programma sparisce da questo browser e non si può recuperare.',
                            'The program disappears from this browser and cannot be recovered.',
                          ),
                          ok: tr('Elimina', 'Delete'),
                          icon: Icons.delete_outline,
                          danger: true,
                        );
                        if (yes) {
                          editor.deleteFromBrowser(n);
                          setLocal(() {});
                        }
                      },
                    ),
                  ),
              const SizedBox(height: 10),
              SheetText(
                tr(
                  'Per consegnare un lavoro usare «Salva file», che scarica il file .fprg.',
                  'To hand in work use «Save file», which downloads the .fprg file.',
                ),
                small: true,
              ),
            ],
          );
        },
      ),
    );
  }

  void _newProgram() {
    if (!editor.newProgram()) {
      _toast(_fullMsg);
      return;
    }
    runner.reset();
  }

  Future<void> _examples() async {
    final ex = await showSheet<Example>(
      context,
      builder: (c) => SheetBody(
        title: tr('Esempi', 'Examples'),
        subtitle: tr('Ognuno si apre in una nuova scheda', 'Each one opens in a new tab'),
        leading: Icon(Icons.lightbulb_outline, color: c.bc.accent),
        children: [
          for (final e in examples)
            SheetRow(
              icon: Icons.account_tree_outlined,
              title: e.title,
              subtitle: e.description,
              onTap: () => Navigator.pop(c, e),
            ),
        ],
      ),
    );
    if (ex == null) return;
    if (!editor.open(ex.build(), ex.it.replaceAll(' ', '_'))) {
      _toast(_fullMsg);
      return;
    }
    runner.reset();
  }

  Future<void> _properties() async {
    final p = editor.program;
    final name = TextEditingController(text: p.name.isEmpty ? editor.fileName : p.name);
    final authors = TextEditingController(text: p.authors);
    final about = TextEditingController(text: p.about);
    final ok = await showSheet<bool>(
      context,
      builder: (c) => SheetBody(
        title: tr('Informazioni sul programma', 'About this program'),
        leading: Icon(Icons.edit_note, color: c.cs.primary),
        actions: SheetActions(ok: tr('Salva', 'Save'), onOk: () => Navigator.pop(c, true)),
        children: [
          TextField(
            controller: name,
            decoration: InputDecoration(labelText: tr('Titolo (anche nome del file)', 'Title (also the file name)')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: authors,
            decoration: InputDecoration(labelText: tr('Autore', 'Author')),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: about,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(labelText: tr('Descrizione', 'Description')),
          ),
          const SizedBox(height: 12),
          SheetText(tr('Questi dati vanno solo dentro il file .fprg.', 'This goes only inside the .fprg file.'), small: true),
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

  void _openSettings() => openPage<void>(context, const SettingsScreen());

  void _help() => showHelp(context);

  /// The main menu, as a sheet: files, exports, examples, help, settings.
  Future<void> _menu(BuildContext anchor) async {
    final e = _editable;
    final wide = isWide(context);
    final action = await showMenuSheet<String>(
      anchor,
      builder: (c) {
        final cs = c.cs;
        Widget big(String id, IconData icon, String label, String sub, {bool enabled = true, bool primary = false}) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Material(
              color: primary ? cs.primary.withValues(alpha: .16) : cs.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: appLook.br(12),
                side: BorderSide(color: primary ? cs.primary.withValues(alpha: .5) : cs.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: enabled ? () => Navigator.pop(c, id) : null,
                child: Opacity(
                  opacity: enabled ? 1 : .4,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 10, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(icon, color: primary ? cs.primary : cs.onSurface),
                        const SizedBox(height: 8),
                        Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(
                          sub,
                          style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        // Keyboard shortcut shown on a computer, an arrow on a phone.
        Widget hint(String k) =>
            wide ? Text(k, style: monoStyle(size: 11.5, color: cs.onSurfaceVariant)) : const Icon(Icons.chevron_right, size: 20);
        final saved = editor.savedNames().length;
        return SheetBody(
          title: _title,
          upper: false,
          subtitle: tr(
            '${_count()} blocchi · salvato in automatico in questo browser',
            '${_count()} blocks · autosaved in this browser',
          ),
          leading: const PixelLogo(size: 30),
          trailing: IconButton(
            tooltip: tr('Informazioni sul programma', 'About this program'),
            onPressed: e ? () => Navigator.pop(c, 'props') : null,
            icon: const Icon(Icons.edit_note),
          ),
          children: [
            Row(
              children: [
                big('new', Icons.note_add_outlined, tr('Nuovo', 'New'), tr('in una nuova scheda', 'in a new tab'), enabled: e),
                big('open', Icons.folder_open, tr('Apri', 'Open'), tr('file .fprg', '.fprg file'), enabled: e),
              ],
            ),
            Row(
              children: [
                big(
                  'save',
                  Icons.download,
                  tr('Salva file', 'Save file'),
                  tr('.fprg da consegnare', '.fprg to hand in'),
                  primary: true,
                ),
                if (canShareFiles())
                  big('share', Icons.ios_share, tr('Condividi', 'Share'), tr('Classroom, Drive, mail', 'Classroom, Drive, mail'))
                else
                  big('bsave', Icons.bookmark_add_outlined, tr('Salva qui', 'Save here'), tr('nel browser', 'in the browser')),
              ],
            ),
            const SizedBox(height: 8),
            SheetRow(
              icon: Icons.picture_as_pdf_outlined,
              title: tr('Esporta in PDF', 'Export to PDF'),
              subtitle: runner.console.isEmpty
                  ? tr(
                      'Diagramma e pseudocodice; dopo un\'esecuzione anche console e traccia',
                      'Diagram and pseudocode; after a run, console and trace too',
                    )
                  : tr(
                      'Diagramma, pseudocodice, console, variabili e traccia',
                      'Diagram, pseudocode, console, variables and trace',
                    ),
              trailing: hint('Ctrl+P'),
              onTap: () => Navigator.pop(c, 'pdf'),
            ),
            SheetRow(
              icon: Icons.image_outlined,
              title: tr('Salva come immagine PNG', 'Save as PNG image'),
              subtitle: tr('Il diagramma, da incollare in slide e documenti', 'The diagram, to paste into slides and documents'),
              onTap: () => Navigator.pop(c, 'png'),
            ),
            if (canShareFiles())
              SheetRow(
                icon: Icons.bookmark_add_outlined,
                title: tr('Salva nel browser', 'Save in the browser'),
                onTap: () => Navigator.pop(c, 'bsave'),
              ),
            SheetRow(
              icon: Icons.bookmarks_outlined,
              title: tr('Salvati nel browser', 'Saved in the browser'),
              subtitle: saved == 0 ? tr('Nessuno', 'None') : tr('$saved programmi', '$saved programs'),
              onTap: e ? () => Navigator.pop(c, 'bopen') : null,
            ),
            SheetRow(
              icon: Icons.lightbulb_outline,
              title: tr('Esempi', 'Examples'),
              subtitle: tr('Indovina il numero, Tabellina, Somma', 'Guess the number, Times table, Sum'),
              onTap: e ? () => Navigator.pop(c, 'examples') : null,
            ),
            const Divider(height: 20),
            SheetRow(icon: Icons.help_outline, title: tr('Come si usa', 'How to use it'), onTap: () => Navigator.pop(c, 'help')),
            if (!wide)
              SheetRow(
                icon: Icons.settings_outlined,
                title: tr('Impostazioni', 'Settings'),
                subtitle: tr('Tema, lingua, colori, privacy', 'Theme, language, colours, privacy'),
                onTap: () => Navigator.pop(c, 'settings'),
              ),
            const SizedBox(height: 14),
            Text(
              tr(
                'Niente account, niente tracciamento: tutto resta su questo dispositivo.',
                'No account, no tracking: everything stays on this device.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(onPressed: () => Navigator.pop(c, 'privacy'), child: Text(tr('Privacy', 'Privacy'))),
                Text('·', style: TextStyle(color: cs.onSurfaceVariant)),
                TextButton(onPressed: () => Navigator.pop(c, 'terms'), child: Text(tr('Termini di utilizzo', 'Terms of use'))),
              ],
            ),
          ],
        );
      },
    );
    if (!mounted) return;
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
      case 'privacy':
        openLegal(context, privacyDoc);
      case 'terms':
        openLegal(context, termsDoc);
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

  /// How the program runs: speed and «Prevedi», with what it does.
  Future<void> _runOptions(BuildContext anchor) async {
    await showMenuSheet<void>(
      anchor,
      width: 420,
      builder: (c) => ListenableBuilder(
        listenable: s,
        builder: (c, _) {
          final cs = c.cs;
          return StatefulBuilder(
            builder: (c, setLocal) => SheetBody(
              title: tr('Esecuzione', 'Running'),
              subtitle: tr('Velocità e domande del passo passo', 'Speed and step-by-step questions'),
              leading: Icon(Icons.play_circle_outline, color: cs.primary),
              children: [
                Text(tr('Velocità di Esegui', 'Speed of Run'), style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
                SegmentedButton<Speed>(
                  showSelectedIcon: false,
                  segments: [for (final v in Speed.values.reversed) ButtonSegment(value: v, label: Text(v.label))],
                  selected: {runner.speed},
                  onSelectionChanged: (v) {
                    runner.speed = v.first;
                    setLocal(() {});
                    setState(() {});
                  },
                ),
                const SizedBox(height: 6),
                SheetText(
                  tr(
                    'Con Lenta e Media si vede il blocco che viene eseguito. Passo va sempre un blocco alla volta.',
                    'With Slow and Medium you see the block being run. Step always goes one block at a time.',
                  ),
                  small: true,
                ),
                const Divider(height: 32),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: Icon(Icons.psychology_alt_outlined, color: cs.primary),
                  title: Text(
                    tr('Prevedi il risultato', 'Predict the result'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(s.quiz ? tr('Attivo', 'On') : tr('Spento', 'Off')),
                  value: s.quiz,
                  onChanged: s.setQuiz,
                ),
                const SizedBox(height: 4),
                SheetText(
                  tr(
                    'Serve ad allenarsi a seguire il programma come fa il computer. Con «Passo», prima di ogni '
                        'assegnazione Algory chiede quanto varrà la variabile; prima di ogni Se o ciclo chiede se la '
                        'condizione è vera o falsa. Si risponde, si vede subito se è giusto e si continua con «Avanti». '
                        'Con «Esegui» non ci sono domande.',
                    'It is practice in following the program the way the computer does. With «Step», before every '
                        'assignment Algory asks what the variable will be; before every If or loop it asks whether the '
                        'condition is true or false. You answer, see at once if it is right and go on with «Next». '
                        '«Run» asks nothing.',
                  ),
                ),
                const SizedBox(height: 12),
                _PredictExample(),
              ],
            ),
          );
        },
      ),
    );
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
      RunState.paused =>
        runner.question != null
            ? tr('Rispondere alla domanda', 'Answer the question')
            : tr('Il blocco evidenziato è il prossimo', 'The highlighted block is next'),
      RunState.waitingInput => tr('Aspetta un valore nella console', 'Waiting for a value in the console'),
      RunState.finished => tr('Terminato', 'Finished'),
      RunState.error => tr('Errore', 'Error'),
      RunState.stopped => tr('Fermato', 'Stopped'),
    };
    final pad = compact ? const EdgeInsets.symmetric(horizontal: 12) : null;
    final opts = s.quiz
        ? (compact ? tr('Prevedi', 'Predict') : '${runner.speed.label} · ${tr('Prevedi', 'Predict')}')
        : runner.speed.label;
    return Container(
      decoration: BoxDecoration(
        color: context.bc.panel,
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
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
          const SizedBox(width: 2),
          IconButton(
            tooltip: tr('Ferma', 'Stop'),
            visualDensity: compact ? VisualDensity.compact : null,
            onPressed: active ? runner.stop : null,
            icon: const Icon(Icons.stop_circle_outlined),
          ),
          Builder(
            builder: (b) => Tooltip(
              message: tr('Velocità e «Prevedi il risultato»', 'Speed and «Predict the result»'),
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.symmetric(horizontal: compact ? 6 : 10),
                  foregroundColor: s.quiz ? cs.primary : cs.onSurfaceVariant,
                ),
                onPressed: () => _runOptions(b),
                icon: Icon(s.quiz ? Icons.psychology_alt : Icons.speed, size: 20),
                label: Text(opts),
              ),
            ),
          ),
          if (!compact) ...[
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                status,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: st == RunState.error ? cs.error : cs.onSurfaceVariant),
              ),
            ),
            if (runner.quiz && runner.quizAsked > 0) ...[
              Text(
                '${runner.quizRight}/${runner.quizAsked}',
                style: monoStyle(size: 13, weight: FontWeight.w700, color: cs.primary),
              ),
              const SizedBox(width: 8),
            ],
          ],
        ],
      ),
    );
  }

  // ------------------------------------------------------------ layout

  Widget _diagramArea(bool phone) {
    final cs = context.cs;
    final q = runner.question;
    final sel = _editable ? editor.selection : const <Node>[];
    return Stack(
      children: [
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
              onHold: _onHold,
              onTapEmpty: () {
                _pageFocus.requestFocus();
                editor.clearSelection();
              },
              selection: sel,
            ),
          ),
        ),
        if (sel.isNotEmpty)
          Positioned(
            left: 10,
            right: phone ? 10 : 68, // next to the zoom buttons
            bottom: 10,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: SelectionBar(
                  nodes: sel,
                  onAction: (a) => _blocksAction(a, sel),
                  onClose: editor.clearSelection,
                ),
              ),
            ),
          ),
        if (q == null && (sel.isEmpty || !phone))
          Positioned(
            right: 10,
            bottom: 10,
            child: Material(
              color: context.bc.panelHi,
              elevation: 2,
              shape: RoundedRectangleBorder(
                borderRadius: appLook.br(12),
                side: BorderSide(color: cs.outlineVariant),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: tr('Ingrandisci', 'Zoom in'),
                    onPressed: () => _diagram.currentState?.zoom(1.25),
                    icon: const Icon(Icons.add),
                  ),
                  IconButton(
                    tooltip: tr('Riduci', 'Zoom out'),
                    onPressed: () => _diagram.currentState?.zoom(1 / 1.25),
                    icon: const Icon(Icons.remove),
                  ),
                  IconButton(
                    tooltip: tr('Adatta allo schermo', 'Fit to screen'),
                    onPressed: () => _diagram.currentState?.fit(),
                    icon: const Icon(Icons.fit_screen_outlined),
                  ),
                ],
              ),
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
                shape: RoundedRectangleBorder(
                  borderRadius: appLook.br(12),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        tr(
                          'Toccare il + sulla freccia per inserire il primo blocco.',
                          'Tap the + on the arrow to insert the first block.',
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 6),
                      TextButton.icon(
                        onPressed: _examples,
                        icon: const Icon(Icons.lightbulb_outline, size: 18),
                        label: Text(tr('Aprire un esempio', 'Open an example')),
                      ),
                    ],
                  ),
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
                child: Row(
                  children: [
                    Icon(Icons.error_outline, color: cs.onErrorContainer),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(runner.errorMessage!, style: TextStyle(color: cs.onErrorContainer)),
                    ),
                    IconButton(
                      tooltip: tr('Chiudi', 'Close'),
                      onPressed: () => setState(runner.reset),
                      icon: Icon(Icons.close, color: cs.onErrorContainer),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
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
    if (!phone) {
      return Column(children: [tabs, const Divider(height: 1), Expanded(child: views)]);
    }
    return Column(
      children: [
        Row(
          children: [
            Expanded(child: tabs),
            IconButton(
              tooltip: _panelOpen ? tr('Riduci', 'Collapse') : tr('Apri', 'Expand'),
              onPressed: () => setState(() => _panelOpen = !_panelOpen),
              icon: Icon(_panelOpen ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up),
            ),
          ],
        ),
        if (_panelOpen) ...[const Divider(height: 1), Expanded(child: views)],
      ],
    );
  }

  Widget _widePanel() => Column(
    children: [
      _PanelTitle(tr('Console', 'Console')),
      Expanded(flex: 3, child: ConsolePanel(runner: runner)),
      const Divider(height: 1),
      TabBar(
        controller: _wideTabs,
        dividerHeight: 0,
        tabs: [
          Tab(text: tr('Variabili', 'Variables')),
          Tab(text: tr('Traccia', 'Trace')),
        ],
      ),
      const Divider(height: 1),
      Expanded(
        flex: 2,
        child: TabBarView(
          controller: _wideTabs,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            VariablesPanel(runner: runner),
            TracePanel(runner: runner),
          ],
        ),
      ),
    ],
  );

  PreferredSizeWidget _appBar(bool phone) {
    final cs = context.cs;
    return AppBar(
      toolbarHeight: 58,
      titleSpacing: phone ? 12 : 16,
      title: Row(
        children: [
          ExcludeSemantics(child: phone ? const PixelLogo(size: 28) : const AlgoryLogo(size: 26)),
          SizedBox(width: phone ? 8 : 14),
          if (!phone) Container(width: 1, height: 26, color: cs.outlineVariant, margin: const EdgeInsets.only(right: 8)),
          Flexible(
            child: TitleField(
              key: ValueKey('title-${editor.loadCount}'),
              title: _hasName ? _title : '',
              placeholder: tr('Senza titolo', 'Untitled'),
              enabled: true,
              pencil: !phone,
              onSubmit: (t) {
                if (t.trim() != _title || !_hasName) editor.rename(t);
              },
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          tooltip: tr('Annulla (Ctrl+Z)', 'Undo (Ctrl+Z)'),
          visualDensity: phone ? VisualDensity.compact : null,
          onPressed: editor.canUndo && _editable ? editor.undo : null,
          icon: const Icon(Icons.undo),
        ),
        IconButton(
          tooltip: tr('Ripeti (Ctrl+Y)', 'Redo (Ctrl+Y)'),
          visualDensity: phone ? VisualDensity.compact : null,
          onPressed: editor.canRedo && _editable ? editor.redo : null,
          icon: const Icon(Icons.redo),
        ),
        if (!phone) Container(width: 1, height: 24, color: cs.outlineVariant, margin: const EdgeInsets.symmetric(horizontal: 8)),
        // Language and theme always at hand, as in Basil.
        Tooltip(
          message: tr('Lingua: italiano', 'Language: English'),
          child: TextButton(
            style: TextButton.styleFrom(
              minimumSize: Size(phone ? 36 : 44, 40),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            onPressed: () => switchLang(context, s.lang == 'it' ? 'en' : 'it'),
            child: Text(s.lang == 'it' ? 'IT' : 'EN', style: labelStyle(size: 13, color: cs.primary)),
          ),
        ),
        Builder(
          builder: (btn) => IconButton(
            tooltip: tr('Tema chiaro/scuro', 'Light/dark theme'),
            visualDensity: phone ? VisualDensity.compact : null,
            onPressed: () => switchTheme(btn, context.isDark ? ThemeMode.light : ThemeMode.dark, from: centerOf(btn)),
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              transitionBuilder: (c, a) => RotationTransition(
                turns: Tween(begin: .75, end: 1.0).animate(a),
                child: FadeTransition(opacity: a, child: c),
              ),
              child: Icon(context.isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, key: ValueKey(context.isDark)),
            ),
          ),
        ),
        if (!phone) IconButton(tooltip: tr('Impostazioni', 'Settings'), onPressed: _openSettings, icon: const Icon(Icons.tune)),
        Builder(
          builder: (b) => IconButton(
            tooltip: tr('Menu', 'Menu'),
            visualDensity: phone ? VisualDensity.compact : null,
            onPressed: () => _menu(b),
            icon: const Icon(Icons.menu),
          ),
        ),
        const SizedBox(width: 6),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth;
        final phone = w < 760;
        final wide = w >= 1180;
        Widget body;
        if (wide) {
          body = Row(
            children: [
              Expanded(child: _diagramArea(false)),
              const VerticalDivider(width: 1),
              SizedBox(
                width: 330,
                child: Column(
                  children: [
                    _PanelTitle(tr('Pseudocodice', 'Pseudocode')),
                    Expanded(
                      child: PseudoPanel(program: editor.program, current: runner.current, version: editor.version),
                    ),
                  ],
                ),
              ),
              const VerticalDivider(width: 1),
              SizedBox(width: 380, child: _widePanel()),
            ],
          );
        } else if (!phone) {
          body = Row(
            children: [
              Expanded(child: _diagramArea(false)),
              const VerticalDivider(width: 1),
              SizedBox(width: 360, child: _tabbedPanel(phone: false)),
            ],
          );
        } else {
          // Phone: while a program runs the panel takes less room, so the
          // diagram with the highlighted block stays readable.
          final share = runner.isActive && runner.state != RunState.waitingInput ? .34 : .42;
          final panelH = _panelOpen ? c.maxHeight * share : 48.0;
          body = Column(
            children: [
              Expanded(child: _diagramArea(true)),
              const Divider(height: 1),
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutCubic,
                height: panelH,
                child: _tabbedPanel(phone: true),
              ),
            ],
          );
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
            focusNode: _pageFocus,
            autofocus: true,
            onKeyEvent: _onKey,
            child: Scaffold(
              appBar: _appBar(phone),
              body: SafeArea(
                top: false,
                child: Stack(
                  children: [
                    Column(
                      children: [
                        if (!phone || editor.docs.length > 1) _docTabs(phone),
                        _runBar(phone),
                        Expanded(child: body),
                      ],
                    ),
                    Positioned.fill(child: _DropOverlay(over: _dropOver)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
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
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: cs.outlineVariant)),
      ),
      child: Row(
        children: [Text(text.toUpperCase(), style: labelStyle(color: cs.onSurfaceVariant))],
      ),
    );
  }
}

/// The program's title in the app bar: tap to rename it in place.
/// The new title is also the name of the saved file.
class TitleField extends StatefulWidget {
  const TitleField({
    super.key,
    required this.title,
    required this.placeholder,
    required this.onSubmit,
    this.enabled = true,
    this.pencil = true,
  });
  final bool pencil; // the small pencil after the title (no room on a phone)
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
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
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
              if (widget.pencil) ...[
                const SizedBox(width: 6),
                Icon(Icons.edit_outlined, size: 15, color: cs.onSurfaceVariant),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A short guide, as a sheet.
void showHelp(BuildContext context) {
  showSheet<void>(
    context,
    builder: (c) {
      final cs = c.cs;
      Widget item(IconData icon, String title, String body) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 36, child: Icon(icon, color: cs.primary, size: 22)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 3),
                  Text(body, style: TextStyle(color: cs.onSurfaceVariant, height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      );
      return SheetBody(
        title: tr('Come si usa', 'How to use it'),
        subtitle: tr('Diagrammi di flusso da costruire ed eseguire nel browser', 'Flowcharts to build and run in the browser'),
        leading: const PixelLogo(size: 28),
        children: [
          item(
            Icons.add_circle_outline,
            tr('Inserire un blocco', 'Insert a block'),
            tr('Toccare un + su una freccia e scegliere il blocco.', 'Tap a + on an arrow and choose the block.'),
          ),
          item(
            Icons.touch_app_outlined,
            tr('Modificare, copiare, eliminare', 'Edit, copy, delete'),
            tr('Toccare un blocco per aprire il suo menu.', 'Tap a block to open its menu.'),
          ),
          item(
            Icons.pan_tool_alt_outlined,
            tr('Spostare un blocco', 'Move a block'),
            tr('Tenere premuto il blocco e trascinarlo su un +.', 'Hold the block and drag it onto a +.'),
          ),
          item(
            Icons.open_with,
            tr('Muoversi nel diagramma', 'Move around the diagram'),
            tr(
              'Trascinare per spostarsi, due dita o Ctrl + rotella per lo zoom. Il pulsante in basso a destra rimette tutto in vista.',
              'Drag to move, pinch or Ctrl + wheel to zoom. The button at the bottom right brings everything back into view.',
            ),
          ),
          item(
            Icons.play_arrow,
            tr('Esegui e Passo', 'Run and Step'),
            tr(
              'Esegui fa girare tutto il programma. Passo esegue un blocco alla volta e mostra le variabili.',
              'Run runs the whole program. Step runs one block at a time and shows the variables.',
            ),
          ),
          item(
            Icons.psychology_alt_outlined,
            tr('Prevedi il risultato', 'Predict the result'),
            tr(
              'Dal pulsante a destra nella barra di esecuzione. Con Passo, prima di ogni blocco si indovina il valore della variabile o se la condizione è vera.',
              'From the button on the right of the run bar. With Step, before each block you guess the value of the variable or whether the condition is true.',
            ),
          ),
          item(
            Icons.tab_outlined,
            tr('Più diagrammi', 'Several diagrams'),
            tr(
              'Ogni diagramma ha la sua scheda in alto: + ne apre uno nuovo, la X lo chiude. Per aprire dei file .fprg si possono anche trascinare sulla pagina.',
              'Each diagram has its own tab at the top: + opens a new one, the X closes it. .fprg files can also be dragged onto the page to open them.',
            ),
          ),
          item(
            Icons.download,
            tr('Salvare e consegnare', 'Save and hand in'),
            tr(
              'Dal menu, «Salva file» scarica un file .fprg da caricare su Classroom. Il titolo in alto è il nome del file.',
              'From the menu, «Save file» downloads a .fprg file to upload to Classroom. The title at the top is the file name.',
            ),
          ),
          item(
            Icons.shield_outlined,
            tr('Privacy', 'Privacy'),
            tr(
              'Niente account, niente pubblicità, niente statistiche. I programmi restano in questo browser e nei file che si salvano.',
              'No account, no ads, no statistics. Programs stay in this browser and in the files you save.',
            ),
          ),
          const Divider(height: 8),
          const SizedBox(height: 12),
          Text(
            tr(
              '$kAppName è un progetto indipendente. Versione $kAppVersion.',
              '$kAppName is an independent project. Version $kAppVersion.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
          ),
        ],
      );
    },
  );
}

/// A small, still picture of a «Prevedi» question, to show how it works.
class _PredictExample extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final bc = context.bc;
    final code = monoStyle(size: 13.5, weight: FontWeight.w700, color: cs.primary);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: bc.panelHi,
        borderRadius: appLook.br(12),
        border: Border.all(color: cs.primary.withValues(alpha: .5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(tr('ESEMPIO', 'EXAMPLE'), style: labelStyle(size: 11, color: cs.primary)),
              const Spacer(),
              Text(tr('x vale 3', 'x is 3'), style: monoStyle(size: 12, color: cs.onSurfaceVariant)),
            ],
          ),
          const SizedBox(height: 8),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: tr('Prossimo blocco ', 'Next block ')),
                TextSpan(text: 'x = x + 1', style: code),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: tr('Quanto varrà ', 'What will ')),
                TextSpan(text: 'x', style: code),
                TextSpan(text: tr(' dopo questo blocco?', ' be after this block?')),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  border: Border.all(color: cs.outline),
                  borderRadius: appLook.br(6),
                ),
                child: Text('4', style: monoStyle(size: 14)),
              ),
              const SizedBox(width: 10),
              Icon(Icons.check_circle, color: bc.ok, size: 20),
              const SizedBox(width: 6),
              Text(
                tr('Giusto!', 'Right!'),
                style: TextStyle(fontWeight: FontWeight.w700, color: bc.ok),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One tab of the open diagrams: the name and a button to close it.
class _DocTab extends StatelessWidget {
  const _DocTab({
    required this.name,
    required this.active,
    required this.onTap,
    required this.onClose,
    this.maxWidth = 170,
  });
  final String name;
  final double maxWidth;
  final bool active;
  final VoidCallback onTap;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final r = appLook.br(10).topLeft;
    return Padding(
      padding: const EdgeInsets.only(top: 4, right: 2),
      child: Material(
        color: active ? context.bc.panel : Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.only(topLeft: r, topRight: r)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 2),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.account_tree_outlined, size: 15, color: active ? cs.primary : cs.onSurfaceVariant),
              const SizedBox(width: 7),
              ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? cs.onSurface : cs.onSurfaceVariant,
                  ),
                ),
              ),
              IconButton(
                tooltip: tr('Chiudi', 'Close'),
                visualDensity: VisualDensity.compact,
                iconSize: 15,
                onPressed: onClose,
                icon: const Icon(Icons.close),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Shown while files are dragged over the page.
class _DropOverlay extends StatelessWidget {
  const _DropOverlay({required this.over});
  final ValueNotifier<bool> over;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return ValueListenableBuilder<bool>(
      valueListenable: over,
      builder: (context, on, _) => IgnorePointer(
        child: AnimatedOpacity(
          opacity: on ? 1 : 0,
          duration: const Duration(milliseconds: 140),
          child: Container(
            margin: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: cs.surface.withValues(alpha: .86),
              borderRadius: appLook.br(16),
              border: Border.all(color: cs.primary, width: 2),
            ),
            alignment: Alignment.center,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.file_open_outlined, size: 44, color: cs.primary),
              const SizedBox(height: 12),
              Text(tr('Rilasciare i file .fprg per aprirli', 'Drop the .fprg files to open them'),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(tr('Ognuno si apre in una nuova scheda', 'Each one opens in a new tab'),
                  style: TextStyle(color: cs.onSurfaceVariant)),
            ]),
          ),
        ),
      ),
    );
  }
}
