/// Console, variables, trace table and pseudocode.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/settings.dart';
import '../app/theme.dart';
import '../engine/expr.dart';
import '../engine/runner.dart';
import '../model/program.dart';
import '../model/pseudo.dart';

TextStyle get _mono => monoStyle();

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
                    child: Text(tr('Qui appare quello che scrive il programma.\nPremere Esegui per partire.', 'What the program writes appears here.\nPress Run to start.'),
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
                    labelText: tr('Valore per ${r.inputVariable}', 'Value for ${r.inputVariable}'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _send, child: Text(tr('Invio', 'Enter'))),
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
          child: Text(tr('Le variabili compaiono qui quando il programma le dichiara.\nCon «Passo» si segue un blocco alla volta.', 'Variables appear here when the program declares them.\nWith «Step» you follow one block at a time.'),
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
            children: [
              _Cell(tr('Nome', 'Name'), bold: true),
              _Cell(tr('Tipo', 'Type'), bold: true),
              _Cell(tr('Valore', 'Value'), bold: true),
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
                    ? _Cell(tr('nessun valore', 'no value'), color: cs.onSurfaceVariant, italic: true)
                    : e.value.isArray
                        ? _ArrayCells(e.value)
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

/// An array as a row of numbered boxes: position below, value inside.
class _ArrayCells extends StatelessWidget {
  const _ArrayCells(this.slot);
  final VarSlot slot;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final list = slot.value as List;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Wrap(spacing: 3, runSpacing: 4, children: [
        for (var i = 0; i < list.length; i++)
          Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              constraints: const BoxConstraints(minWidth: 30),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              decoration: BoxDecoration(
                color: list[i] == null ? null : cs.primary.withValues(alpha: .1),
                border: Border.all(color: cs.outline),
                borderRadius: appLook.br(3),
              ),
              child: Text(
                list[i] == null ? '?' : VariablesPanel._one(slot.type, list[i]),
                textAlign: TextAlign.center,
                style: monoStyle(size: 13, color: list[i] == null ? cs.onSurfaceVariant : null),
              ),
            ),
            Text('$i', style: monoStyle(size: 10, color: cs.onSurfaceVariant)),
          ]),
      ]),
    );
  }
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
    final b = StringBuffer()..writeln(['N.', tr('Blocco', 'Block'), ...keys.map((k) => runner.vars[k]!.name)].join('\t'));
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
          child: Text(tr('La tabella di traccia aggiunge una riga ogni volta che una variabile cambia valore.', 'The trace table adds a row every time a variable changes value.'),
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
                      _Cell(tr('Blocco', 'Block'), bold: true),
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
                  .showSnackBar(SnackBar(content: Text(tr('Tabella copiata: si può incollare in Excel', 'Table copied: it can be pasted into a spreadsheet'))));
            },
            icon: const Icon(Icons.copy, size: 18),
            label: Text(tr('Copia tabella', 'Copy table')),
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
                  fontWeight: l.keyword || l.node == null || l.node is IfNode || l.node is WhileNode || l.node is ForNode || l.node is DoNode
                      ? FontWeight.w700
                      : null,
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
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr('Pseudocodice copiato', 'Pseudocode copied'))));
          },
          icon: const Icon(Icons.copy, size: 18),
          label: Text(tr('Copia', 'Copy')),
        ),
      ),
    ]);
  }
}


/// The question of step-by-step mode with questions: guess the value or
/// whether the condition is true, then see if it was right.
class QuizCard extends StatefulWidget {
  const QuizCard({super.key, required this.runner, required this.onNext});
  final Runner runner;
  final VoidCallback onNext;
  @override
  State<QuizCard> createState() => _QuizCardState();
}

class _QuizCardState extends State<QuizCard> {
  final _c = TextEditingController();
  final _f = FocusNode();
  Question? _q;

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _send() {
    if (_c.text.trim().isEmpty) return;
    widget.runner.answer(_c.text);
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.runner;
    final q = r.question!;
    final cs = Theme.of(context).colorScheme;
    final bc = context.bc;
    if (!identical(q, _q)) {
      _q = q;
      _c.clear();
      if (!q.isCondition) {
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _f.requestFocus() : null);
      }
    }
    final code = monoStyle(size: 15, weight: FontWeight.w700, color: cs.primary);
    final ask = q.isCondition
        ? Text.rich(TextSpan(children: [
            TextSpan(text: tr('La condizione ', 'Is the condition ')),
            TextSpan(text: q.condition, style: code),
            TextSpan(text: tr(' è vera o falsa?', ' true or false?')),
          ]))
        : Text.rich(TextSpan(children: [
            TextSpan(text: tr('Quanto varrà ', 'What will ')),
            TextSpan(text: q.target, style: code),
            TextSpan(text: tr(' dopo questo blocco?', ' be after this block?')),
          ]));
    Widget body;
    if (!q.answered) {
      body = q.isCondition
          ? Row(children: [
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(backgroundColor: bc.ok.withValues(alpha: .22), foregroundColor: cs.onSurface),
                  onPressed: () => r.answer('true'),
                  child: Text(tr('Vera', 'True')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.tonal(
                  style: FilledButton.styleFrom(backgroundColor: bc.bad.withValues(alpha: .22), foregroundColor: cs.onSurface),
                  onPressed: () => r.answer('false'),
                  child: Text(tr('Falsa', 'False')),
                ),
              ),
            ])
          : Row(children: [
              Expanded(
                child: TextField(
                  controller: _c,
                  focusNode: _f,
                  autocorrect: false,
                  enableSuggestions: false,
                  smartQuotesType: SmartQuotesType.disabled,
                  style: monoStyle(size: 15),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                    isDense: true,
                    border: const OutlineInputBorder(),
                    hintText: tr('il valore', 'the value'),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(onPressed: _send, child: Text(tr('Prova', 'Check'))),
            ]);
    } else {
      final ok = q.correct!;
      body = Row(children: [
        Icon(ok ? Icons.check_circle : Icons.cancel, color: ok ? bc.ok : bc.bad),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            ok
                ? tr('Giusto!', 'Right!')
                : q.isCondition
                    ? tr('No, è ${q.expectedText}.', 'No, it is ${q.expectedText}.')
                    : tr('No, vale ${q.expectedText}.', 'No, it is ${q.expectedText}.'),
            style: TextStyle(fontWeight: FontWeight.w700, color: ok ? bc.ok : bc.bad),
          ),
        ),
        FilledButton.icon(
          onPressed: widget.onNext,
          icon: const Icon(Icons.skip_next, size: 18),
          label: Text(tr('Avanti', 'Next')),
        ),
      ]);
    }
    return Material(
      elevation: 6,
      color: bc.panelHi,
      shape: RoundedRectangleBorder(borderRadius: appLook.br(12), side: BorderSide(color: cs.primary.withValues(alpha: .6))),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.psychology_alt_outlined, size: 18, color: cs.primary),
            const SizedBox(width: 6),
            Text(tr('PREVEDI', 'PREDICT'), style: labelStyle(size: 11, color: cs.primary)),
            const Spacer(),
            Text('${r.quizRight}/${r.quizAsked}', style: monoStyle(size: 13, color: cs.onSurfaceVariant, weight: FontWeight.w700)),
          ]),
          const SizedBox(height: 6),
          DefaultTextStyle.merge(style: const TextStyle(fontSize: 15), child: ask),
          const SizedBox(height: 10),
          body,
        ]),
      ),
    );
  }
}
