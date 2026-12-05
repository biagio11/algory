/// Console, variables, trace table and pseudocode.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/expr.dart';
import '../engine/runner.dart';
import '../model/program.dart';
import '../model/pseudo.dart';
import 'style.dart';

const _mono = monoStyle;

class ConsolePanel extends StatefulWidget {
  const ConsolePanel({super.key, required this.runner});
  final Runner runner;
  @override
  State<ConsolePanel> createState() => _ConsolePanelState();
}

class _ConsolePanelState extends State<ConsolePanel> {
  final _scroll = ScrollController();
  final _input = TextEditingController();
  final _focus = FocusNode();
  int _lastCount = -1;
  RunState? _lastState;

  @override
  void dispose() {
    _scroll.dispose();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    widget.runner.provideInput(_input.text);
    _input.clear();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.runner;
    final cs = Theme.of(context).colorScheme;
    final waiting = r.state == RunState.waitingInput;
    if (r.console.length != _lastCount || r.state != _lastState) {
      _lastCount = r.console.length;
      final becameWaiting = waiting && _lastState != RunState.waitingInput;
      _lastState = r.state;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
        if (becameWaiting && mounted) _focus.requestFocus();
      });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Container(
          color: cs.surfaceContainerLowest,
          child: r.console.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Qui appare quello che scrive il programma.\nPremere Esegui per partire.',
                        textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
                  ),
                )
              : SelectionArea(
                  child: ListView.builder(
                    controller: _scroll,
                    padding: const EdgeInsets.all(12),
                    itemCount: r.console.length,
                    itemBuilder: (_, i) {
                      final l = r.console[i];
                      return switch (l.kind) {
                        LineKind.output => Text(l.text, style: _mono),
                        LineKind.input => Text('> ${l.text}', style: _mono.copyWith(color: cs.primary, fontWeight: FontWeight.w700)),
                        LineKind.error => Text(l.text, style: _mono.copyWith(color: cs.error, fontWeight: FontWeight.w600)),
                        LineKind.info => Text(l.text, style: _mono.copyWith(color: cs.onSurfaceVariant, fontStyle: FontStyle.italic)),
                      };
                    },
                  ),
                ),
        ),
      ),
      if (waiting)
        Material(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _input,
                  focusNode: _focus,
                  autofocus: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  smartQuotesType: SmartQuotesType.disabled,
                  smartDashesType: SmartDashesType.disabled,
                  style: _mono,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: cs.surface,
                    border: const OutlineInputBorder(),
                    labelText: 'Valore per ${r.inputVariable}',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _send, child: const Text('Invio')),
            ]),
          ),
        ),
    ]);
  }
}

class VariablesPanel extends StatelessWidget {
  const VariablesPanel({super.key, required this.runner});
  final Runner runner;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final vars = runner.vars.entries.toList();
    if (vars.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('Le variabili compaiono qui quando il programma le dichiara.\nCon «Passo» si segue un blocco alla volta.',
              textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        ),
      );
    }
    return ListView(padding: const EdgeInsets.all(8), children: [
      Table(
        columnWidths: const {0: IntrinsicColumnWidth(), 1: IntrinsicColumnWidth(), 2: FlexColumnWidth()},
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: cs.outlineVariant))),
            children: const [
              _Cell('Nome', bold: true),
              _Cell('Tipo', bold: true),
              _Cell('Valore', bold: true),
            ],
          ),
          for (final e in vars)
            TableRow(
              decoration: BoxDecoration(
                color: e.key == runner.lastChanged ? cs.primaryContainer : null,
                border: Border(bottom: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.5))),
              ),
              children: [
                _Cell(e.value.name, mono: true, bold: true),
                _Cell(e.value.type.label + (e.value.isArray ? '[]' : '')),
                e.value.value == null
                    ? _Cell('nessun valore', color: cs.onSurfaceVariant, italic: true)
                    : _Cell(_show(e.value), mono: true),
              ],
            ),
        ],
      ),
    ]);
  }

  static String _show(VarSlot s) {
    final v = s.value;
    if (v is List) return v.map((x) => x == null ? '?' : _one(s.type, x)).join(' | ');
    return _one(s.type, v);
  }

  static String _one(VType t, Object? v) => t == VType.string ? '"$v"' : fmt(v);
}

class _Cell extends StatelessWidget {
  const _Cell(this.text, {this.bold = false, this.mono = false, this.italic = false, this.color});
  final String text;
  final bool bold, mono, italic;
  final Color? color;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Text(text,
            style: (mono ? _mono : const TextStyle(fontSize: 14)).copyWith(
              fontWeight: bold ? FontWeight.w700 : null,
              fontStyle: italic ? FontStyle.italic : null,
              color: color,
            )),
      );
}

/// The trace table: one row each time a variable changes.
class TracePanel extends StatelessWidget {
  const TracePanel({super.key, required this.runner});
  final Runner runner;

  String _tsv() {
    final keys = runner.vars.keys.toList();
    final b = StringBuffer()..writeln(['N.', 'Blocco', ...keys.map((k) => runner.vars[k]!.name)].join('\t'));
    for (final r in runner.trace) {
      b.writeln([r.step, r.block, ...keys.map((k) => r.values[k] ?? '')].join('\t'));
    }
    return b.toString();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    if (runner.trace.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text('La tabella di traccia aggiunge una riga ogni volta che una variabile cambia valore.',
              textAlign: TextAlign.center, style: TextStyle(color: cs.onSurfaceVariant)),
        ),
      );
    }
    final keys = runner.vars.keys.toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Expanded(
        child: Scrollbar(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Table(
                defaultColumnWidth: const IntrinsicColumnWidth(),
                border: TableBorder.all(color: cs.outlineVariant),
                children: [
                  TableRow(
                    decoration: BoxDecoration(color: cs.surfaceContainerHigh),
                    children: [
                      const _Cell('N.', bold: true),
                      const _Cell('Blocco', bold: true),
                      for (final k in keys) _Cell(runner.vars[k]!.name, bold: true, mono: true),
                    ],
                  ),
                  for (final r in runner.trace)
                    TableRow(children: [
                      _Cell('${r.step}'),
                      _Cell(r.block, mono: true),
                      for (final k in keys)
                        Container(
                          color: r.changed == k ? cs.primaryContainer : null,
                          child: _Cell(r.values[k] ?? '', mono: true, bold: r.changed == k),
                        ),
                    ]),
                ],
              ),
            ),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.all(8),
        child: Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: _tsv()));
              ScaffoldMessenger.of(context)
                  .showSnackBar(const SnackBar(content: Text('Tabella copiata: si può incollare in Excel')));
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('Copia tabella'),
          ),
        ),
      ),
    ]);
  }
}

class PseudoPanel extends StatelessWidget {
  const PseudoPanel({super.key, required this.program, required this.current, required this.version});
  final Program program;
  final Node? current;
  final int version;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final lines = pseudocode(program);
    return Stack(children: [
      SelectionArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 56),
          itemCount: lines.length,
          itemBuilder: (_, i) {
            final l = lines[i];
            final hl = current != null && identical(l.node, current) && !l.keyword;
            final isComment = l.node is CommentNode;
            return Container(
              color: hl ? cs.primaryContainer : null,
              padding: EdgeInsets.only(left: 8.0 + l.indent * 22, top: 2, bottom: 2, right: 8),
              child: Text(
                l.text,
                style: _mono.copyWith(
                  fontWeight: l.keyword || l.node == null || l.text.startsWith(RegExp(r'(Se|Mentre|Per|Fai) ')) ? FontWeight.w700 : null,
                  color: isComment ? cs.onSurfaceVariant : null,
                  fontStyle: isComment ? FontStyle.italic : null,
                ),
              ),
            );
          },
        ),
      ),
      Positioned(
        right: 8,
        bottom: 8,
        child: FilledButton.tonalIcon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: pseudocodeText(program)));
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pseudocodice copiato')));
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copia'),
        ),
      ),
    ]);
  }
}
