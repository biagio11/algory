/// The main screen: diagram, run controls, console, variables, pseudocode.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/runner.dart';
import '../model/examples.dart';
import '../model/fprg.dart';
import '../model/program.dart';
import '../platform/io.dart';
import '../state/editor.dart';
import 'block_editor.dart';
import 'diagram.dart';
import 'panels.dart';

const appName = 'Algory';
const appVersion = '1.0.0';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with TickerProviderStateMixin {
  final editor = Editor();
  final runner = Runner();
  final _diagram = GlobalKey<DiagramViewState>();
  late final TabController _tabs = TabController(length: 4, vsync: this);
  late final TabController _wideTabs = TabController(length: 2, vsync: this);
  bool _panelOpen = false; // phone: bottom panel expanded
  RunState _lastState = RunState.idle;

  @override
  void initState() {
    super.initState();
    runner.addListener(_onRunner);
    editor.addListener(_onEditor);
  }

  @override
  void dispose() {
    runner.removeListener(_onRunner);
    editor.removeListener(_onEditor);
    _tabs.dispose();
    _wideTabs.dispose();
    super.dispose();
  }

  void _onEditor() => setState(() {});

  void _onRunner() {
    final s = runner.state;
    if (s != _lastState) {
      if (s == RunState.waitingInput || s == RunState.error) {
        _tabs.animateTo(0);
        _panelOpen = true;
      }
      if (_lastState != RunState.running && s == RunState.running && runner.stepMode) {
        _panelOpen = true;
      }
      _lastState = s;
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

  Future<void> _onHot(DHot h) async {
    final picked = await pickBlock(context, clipboard: editor.clipboard);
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

  Future<void> _onNode(Node n) async {
    if (!_editable) {
      _toast('Fermare il programma per modificare il diagramma');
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
      case BlockAction.copy:
        editor.clipboard = n.clone();
        _toast('Copiato: toccare un + per incollarlo');
      case BlockAction.cut:
        editor.clipboard = n.clone();
        editor.remove(n);
        _toast('Tagliato: toccare un + per incollarlo');
      case BlockAction.delete:
        editor.remove(n);
        _toast('${blockName(n)} eliminato', undo: true);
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
      action: undo ? SnackBarAction(label: 'Annulla', onPressed: editor.undo) : null,
    ));
  }

  // ------------------------------------------------------------ files

  String _cleanName(String s) =>
      s.trim().replaceAll(RegExp(r'\.fprg$', caseSensitive: false), '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');

  Future<String?> _askName(String title, String initial, {String hint = 'Cognome_Nome', String ok = 'Salva'}) {
    final c = TextEditingController(text: initial);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          autocorrect: false,
          decoration: InputDecoration(labelText: 'Nome del file', hintText: hint, suffixText: '.fprg'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(context, c.text), child: Text(ok)),
        ],
      ),
    );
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
      _toast('Non riesco ad aprire il file: $e');
    }
  }

  void _warnUnsupported(Program p) {
    var odd = p.otherFunctions.isNotEmpty;
    walk(p.body, (n) => odd = odd || n is CallNode || n is UnknownNode);
    if (odd) _toast('Il file usa funzioni o blocchi che questa app mostra e salva, ma non esegue');
  }

  Future<void> _saveFile() async {
    final name = await _askName('Salva il file .fprg', editor.fileName);
    if (name == null || _cleanName(name).isEmpty) return;
    final n = _cleanName(name);
    editor.fileName = n;
    downloadText(editor.fileText(), '$n.fprg');
    _toast('File $n.fprg scaricato (cartella Download)');
    setState(() {});
  }

  Future<void> _share() async {
    final name = await _askName('Condividi il file .fprg', editor.fileName, ok: 'Condividi');
    if (name == null || _cleanName(name).isEmpty) return;
    final n = _cleanName(name);
    editor.fileName = n;
    final ok = await shareText(editor.fileText(), '$n.fprg');
    if (!ok && mounted) _toast('Condivisione non riuscita: usare «Salva file .fprg»');
  }

  Future<void> _saveInBrowser() async {
    final name = await _askName('Salva nel browser', editor.fileName, hint: 'nome del programma');
    if (name == null || _cleanName(name).isEmpty) return;
    editor.saveInBrowser(_cleanName(name));
    _toast('Salvato in questo browser. Per consegnarlo usare «Salva file .fprg»');
  }

  Future<void> _openFromBrowser() async {
    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, setLocal) {
        final names = editor.savedNames();
        return AlertDialog(
          title: const Text('Programmi salvati nel browser'),
          content: SizedBox(
            width: 420,
            child: names.isEmpty
                ? const Text('Nessun programma salvato in questo browser.')
                : ListView(shrinkWrap: true, children: [
                    for (final n in names)
                      ListTile(
                        leading: const Icon(Icons.description_outlined),
                        title: Text(n),
                        onTap: () {
                          Navigator.pop(context);
                          runner.reset();
                          editor.openFromBrowser(n);
                        },
                        trailing: IconButton(
                          tooltip: 'Elimina',
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () async {
                            final yes = await showDialog<bool>(
                              context: context,
                              builder: (c) => AlertDialog(
                                title: Text('Eliminare «$n»?'),
                                content: const Text('Il programma sparisce da questo browser e non si può recuperare.'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
                                  FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Elimina')),
                                ],
                              ),
                            );
                            if (yes == true) {
                              editor.deleteFromBrowser(n);
                              setLocal(() {});
                            }
                          },
                        ),
                      ),
                  ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Chiudi'))],
        );
      }),
    );
  }

  Future<void> _newProgram() async {
    if (editor.program.body.isNotEmpty) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Nuovo programma?'),
          content: const Text('Il diagramma attuale viene svuotato (si può tornare indietro con Annulla).'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('No')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Nuovo')),
          ],
        ),
      );
      if (yes != true) return;
    }
    runner.reset();
    editor.newProgram();
  }

  Future<void> _examples() async {
    final ex = await showDialog<Example>(
      context: context,
      builder: (c) => SimpleDialog(title: const Text('Esempi'), children: [
        for (final e in examples)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, e),
            child: ListTile(title: Text(e.title), subtitle: Text(e.description), contentPadding: EdgeInsets.zero),
          ),
      ]),
    );
    if (ex == null) return;
    runner.reset();
    editor.load(ex.build(), ex.title.replaceAll(' ', '_'));
  }

  Future<void> _properties() async {
    final p = editor.program;
    final name = TextEditingController(text: p.name);
    final authors = TextEditingController(text: p.authors);
    final about = TextEditingController(text: p.about);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Informazioni sul programma'),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Titolo')),
            TextField(controller: authors, decoration: const InputDecoration(labelText: 'Autore')),
            TextField(controller: about, maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'Descrizione')),
            const SizedBox(height: 12),
            Text('Questi dati vanno solo dentro il file .fprg.', style: Theme.of(c).textTheme.bodySmall),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Annulla')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('OK')),
        ],
      ),
    );
    if (ok != true) return;
    editor.change(() {
      p.name = name.text.trim();
      p.authors = authors.text.trim();
      p.about = about.text.trim();
    });
  }

  void _about() {
    showDialog<void>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('$appName $appVersion'),
        content: const SizedBox(
          width: 440,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Diagrammi di flusso da costruire ed eseguire nel browser, anche dal telefono.'),
            SizedBox(height: 12),
            Text('Come si usa', style: TextStyle(fontWeight: FontWeight.w700)),
            Text('Toccare un + su una freccia per inserire un blocco. Toccare un blocco per modificarlo, '
                'spostarlo, copiarlo o eliminarlo. Esegui fa girare tutto il programma, Passo un blocco alla volta.'),
            SizedBox(height: 12),
            Text('Privacy', style: TextStyle(fontWeight: FontWeight.w700)),
            Text('Niente account, niente pubblicità, niente statistiche. I programmi restano in questo browser '
                'e nei file che si salvano: nessun dato viene inviato.'),
            SizedBox(height: 12),
            Text('File', style: TextStyle(fontWeight: FontWeight.w700)),
            Text('Apre e salva file .fprg, lo stesso formato di Flowgorithm. '
                '$appName è un progetto indipendente, non collegato a Flowgorithm.'),
          ]),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('Chiudi'))],
      ),
    );
  }

  // ------------------------------------------------------------ layout

  void _run() {
    _clearMarks();
    if (!runner.stepMode || runner.state != RunState.paused) _tabs.animateTo(0);
    runner.run(editor.program);
  }

  void _step() {
    if (!runner.isActive) _tabs.animateTo(1);
    runner.step(editor.program);
  }

  Widget _runBar(bool compact) {
    final s = runner.state;
    final paused = s == RunState.paused;
    final active = runner.isActive;
    final running = s == RunState.running && !runner.stepMode;
    final cs = Theme.of(context).colorScheme;
    String status = switch (s) {
      RunState.idle => '',
      RunState.running => runner.stepMode ? '' : 'In esecuzione…',
      RunState.paused => 'In pausa: il blocco evidenziato è il prossimo',
      RunState.waitingInput => 'Aspetta un valore nella console',
      RunState.finished => 'Terminato',
      RunState.error => 'Errore',
      RunState.stopped => 'Fermato',
    };
    return Material(
      color: cs.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(children: [
          FilledButton.icon(
            style: compact ? FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14)) : null,
            onPressed: running || s == RunState.waitingInput ? null : _run,
            icon: const Icon(Icons.play_arrow),
            label: Text(paused ? 'Continua' : 'Esegui'),
          ),
          const SizedBox(width: 6),
          FilledButton.tonalIcon(
            style: compact ? FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 14)) : null,
            onPressed: s == RunState.waitingInput ? null : _step,
            icon: const Icon(Icons.skip_next),
            label: const Text('Passo'),
          ),
          const SizedBox(width: 6),
          IconButton.outlined(
            tooltip: 'Ferma',
            onPressed: active ? runner.stop : null,
            icon: const Icon(Icons.stop),
          ),
          PopupMenuButton<Speed>(
            tooltip: 'Velocità',
            icon: const Icon(Icons.speed),
            initialValue: runner.speed,
            onSelected: (v) => setState(() => runner.speed = v),
            itemBuilder: (_) => [
              for (final v in Speed.values) CheckedPopupMenuItem(value: v, checked: v == runner.speed, child: Text('Velocità ${v.label.toLowerCase()}')),
            ],
          ),
          if (!compact && status.isNotEmpty) ...[
            const SizedBox(width: 8),
            Flexible(
                child: Text(status,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: s == RunState.error ? cs.error : cs.onSurfaceVariant))),
          ],
        ]),
      ),
    );
  }

  Widget _diagramArea() {
    final cs = Theme.of(context).colorScheme;
    return Stack(children: [
      Positioned.fill(
        child: Container(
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
          ),
        ),
      ),
      Positioned(
        right: 10,
        bottom: 10,
        child: Card(
          elevation: 2,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            IconButton(tooltip: 'Ingrandisci', onPressed: () => _diagram.currentState?.zoom(1.2), icon: const Icon(Icons.add)),
            IconButton(tooltip: 'Riduci', onPressed: () => _diagram.currentState?.zoom(1 / 1.2), icon: const Icon(Icons.remove)),
            IconButton(
                tooltip: 'Vista iniziale',
                onPressed: () => _diagram.currentState?.resetView(),
                icon: const Icon(Icons.center_focus_strong)),
          ]),
        ),
      ),
      if (editor.program.body.isEmpty)
        Positioned(
          left: 12,
          right: 12,
          bottom: 12,
          child: Center(
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text('Toccare il + sulla freccia per inserire il primo blocco.\nNel menu ci sono anche gli esempi.',
                    textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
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
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(runner.errorMessage!, style: TextStyle(color: cs.onErrorContainer)),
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
      onTap: (_) {
        if (phone) setState(() => _panelOpen = true);
      },
      tabs: const [
        Tab(text: 'Console'),
        Tab(text: 'Variabili'),
        Tab(text: 'Traccia'),
        Tab(text: 'Codice'),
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
    if (!phone) return Column(children: [tabs, Expanded(child: views)]);
    return Column(children: [
      Row(children: [
        Expanded(child: tabs),
        IconButton(
          tooltip: _panelOpen ? 'Riduci' : 'Apri',
          onPressed: () => setState(() => _panelOpen = !_panelOpen),
          icon: Icon(_panelOpen ? Icons.keyboard_arrow_down : Icons.keyboard_arrow_up),
        ),
      ]),
      if (_panelOpen) Expanded(child: views),
    ]);
  }

  Widget _widePanel() => Column(children: [
        Expanded(flex: 3, child: ConsolePanel(runner: runner)),
        const Divider(height: 1),
        TabBar(controller: _wideTabs, tabs: const [Tab(text: 'Variabili'), Tab(text: 'Traccia')]),
        Expanded(
          flex: 2,
          child: TabBarView(
            controller: _wideTabs,
            physics: const NeverScrollableScrollPhysics(),
            children: [VariablesPanel(runner: runner), TracePanel(runner: runner)],
          ),
        ),
      ]);

  PreferredSizeWidget _appBar(bool compact) {
    final title = editor.fileName.isEmpty ? (editor.program.name.isEmpty ? 'senza nome' : editor.program.name) : editor.fileName;
    return AppBar(
      titleSpacing: 12,
      title: Row(children: [
        const _Logo(),
        const SizedBox(width: 10),
        const Text(appName, style: TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(width: 12),
        Flexible(
          child: Text(title,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ),
      ]),
      actions: [
        IconButton(
            tooltip: 'Annulla',
            onPressed: editor.canUndo && _editable ? editor.undo : null,
            icon: const Icon(Icons.undo)),
        IconButton(
            tooltip: 'Ripeti',
            onPressed: editor.canRedo && _editable ? editor.redo : null,
            icon: const Icon(Icons.redo)),
        if (!compact) ...[
          IconButton(tooltip: 'Apri file .fprg', onPressed: _editable ? _open : null, icon: const Icon(Icons.folder_open)),
          IconButton(tooltip: 'Salva file .fprg', onPressed: _saveFile, icon: const Icon(Icons.download)),
        ],
        PopupMenuButton<String>(
          tooltip: 'Menu',
          onSelected: (v) {
            switch (v) {
              case 'new':
                _newProgram();
              case 'open':
                _open();
              case 'save':
                _saveFile();
              case 'share':
                _share();
              case 'bsave':
                _saveInBrowser();
              case 'bopen':
                _openFromBrowser();
              case 'examples':
                _examples();
              case 'props':
                _properties();
              case 'about':
                _about();
            }
          },
          itemBuilder: (_) {
            final e = _editable;
            PopupMenuItem<String> item(String v, IconData i, String t, {bool enabled = true}) => PopupMenuItem(
                value: v, enabled: enabled, child: ListTile(leading: Icon(i), title: Text(t), contentPadding: EdgeInsets.zero));
            return [
              item('new', Icons.note_add_outlined, 'Nuovo', enabled: e),
              item('open', Icons.folder_open, 'Apri file .fprg', enabled: e),
              item('save', Icons.download, 'Salva file .fprg'),
              if (canShareFiles()) item('share', Icons.share, 'Condividi file .fprg'),
              const PopupMenuDivider(),
              item('bsave', Icons.bookmark_add_outlined, 'Salva nel browser'),
              item('bopen', Icons.bookmarks_outlined, 'Salvati nel browser', enabled: e),
              item('examples', Icons.lightbulb_outline, 'Esempi', enabled: e),
              const PopupMenuDivider(),
              item('props', Icons.edit_note, 'Titolo e autore', enabled: e),
              item('about', Icons.info_outline, 'Informazioni'),
            ];
          },
        ),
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
          Expanded(child: _diagramArea()),
          const VerticalDivider(width: 1),
          SizedBox(
            width: 330,
            child: Column(children: [
              const _PanelTitle('Pseudocodice'),
              Expanded(child: PseudoPanel(program: editor.program, current: runner.current, version: editor.version)),
            ]),
          ),
          const VerticalDivider(width: 1),
          SizedBox(width: 380, child: _widePanel()),
        ]);
      } else if (!phone) {
        body = Row(children: [
          Expanded(child: _diagramArea()),
          const VerticalDivider(width: 1),
          SizedBox(width: 360, child: _tabbedPanel(phone: false)),
        ]);
      } else {
        final panelH = _panelOpen ? c.maxHeight * 0.42 : 48.0;
        body = Column(children: [
          Expanded(child: _diagramArea()),
          const Divider(height: 1),
          SizedBox(height: panelH, child: _tabbedPanel(phone: true)),
        ]);
      }
      return CallbackShortcuts(
        bindings: {
          const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () => _editable ? editor.undo() : null,
          const SingleActivator(LogicalKeyboardKey.keyY, control: true): () => _editable ? editor.redo() : null,
          const SingleActivator(LogicalKeyboardKey.keyS, control: true): _saveFile,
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
                const Divider(height: 1),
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
  Widget build(BuildContext context) => Container(
        height: 48,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Theme.of(context).colorScheme.outlineVariant))),
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      );
}

/// The app's mark: three small blocks joined by arrows.
class _Logo extends StatelessWidget {
  const _Logo();
  @override
  Widget build(BuildContext context) => CustomPaint(size: const Size(26, 26), painter: _LogoPainter(Theme.of(context).colorScheme));
}

class _LogoPainter extends CustomPainter {
  _LogoPainter(this.cs);
  final ColorScheme cs;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = cs.primary;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, 0, s.width, s.height), const Radius.circular(7)), p);
    final w = Paint()..color = cs.onPrimary;
    final l = Paint()
      ..color = cs.onPrimary
      ..strokeWidth = 1.6;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(8, 4, 10, 5), const Radius.circular(2.5)), w);
    canvas.drawLine(const Offset(13, 9), const Offset(13, 11), l);
    final d = Path()
      ..moveTo(13, 11)
      ..lineTo(18, 14.5)
      ..lineTo(13, 18)
      ..lineTo(8, 14.5)
      ..close();
    canvas.drawPath(d, w);
    canvas.drawLine(const Offset(13, 18), const Offset(13, 20), l);
    canvas.drawRect(const Rect.fromLTWH(9, 20, 8, 3), w);
  }

  @override
  bool shouldRepaint(_LogoPainter old) => old.cs != cs;
}
