/// Dialogs to fill in a block, the block palette and the block menu.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/settings.dart';
import '../app/theme.dart';
import '../engine/expr.dart';
import '../model/program.dart';
import 'diagram.dart';

/// Opens the form for [original] and returns the edited copy, or null.
Future<Node?> editBlock(BuildContext context, Node original, List<String> vars, {bool isNew = false}) {
  return showDialog<Node>(
    context: context,
    builder: (_) => _BlockDialog(node: original.clone(), vars: vars, isNew: isNew),
  );
}

class _BlockDialog extends StatefulWidget {
  const _BlockDialog({required this.node, required this.vars, required this.isNew});
  final Node node;
  final List<String> vars;
  final bool isNew;
  @override
  State<_BlockDialog> createState() => _BlockDialogState();
}

class _F {
  _F(String text) : c = TextEditingController(text: text);
  final TextEditingController c;
  final f = FocusNode();
  String? error;
}

class _BlockDialogState extends State<_BlockDialog> {
  late final Node n = widget.node;
  final _fields = <String, _F>{};
  _F? _lastFocused;

  _F _f(String key, String initial) => _fields.putIfAbsent(key, () {
        final f = _F(initial);
        f.f.addListener(() {
          if (f.f.hasFocus) _lastFocused = f;
        });
        return f;
      });

  @override
  void dispose() {
    for (final f in _fields.values) {
      f.c.dispose();
      f.f.dispose();
    }
    super.dispose();
  }

  String _v(String k) => normalizeQuotes(_fields[k]!.c.text.trim());

  bool _checkExpr(String key, {bool required = true}) {
    final f = _fields[key]!;
    final s = _v(key);
    f.error = null;
    if (s.isEmpty) {
      if (required) f.error = tr('Da completare', 'Required');
      return !required;
    }
    try {
      parseExpr(s);
      return true;
    } on FlowError catch (e) {
      f.error = e.message;
      return false;
    }
  }

  static final _name = RegExp(r'^[A-Za-z_À-ſ][A-Za-z0-9_À-ſ]*$');

  bool _checkName(String key, {bool list = false, bool allowIndex = false}) {
    final f = _fields[key]!;
    final s = _v(key);
    f.error = null;
    if (s.isEmpty) {
      f.error = tr('Da completare', 'Required');
      return false;
    }
    final parts = list ? s.split(',').map((x) => x.trim()).toList() : [s];
    for (final p in parts) {
      var name = p;
      if (allowIndex) {
        final m = RegExp(r'^([^\[]+)\[(.+)\]$').firstMatch(p);
        if (m != null) {
          name = m[1]!.trim();
          try {
            parseExpr(m[2]!);
          } on FlowError catch (e) {
            f.error = e.message;
            return false;
          }
        }
      }
      if (!_name.hasMatch(name)) {
        f.error = tr('«$name» non è un nome valido: lettere, cifre e _, senza spazi, non inizia con una cifra',
            '«$name» is not a valid name: letters, digits and _, no spaces, not starting with a digit');
        return false;
      }
      if (const ['and', 'or', 'not', 'mod', 'true', 'false'].contains(name.toLowerCase())) {
        f.error = tr('«$name» è una parola riservata', '«$name» is a reserved word');
        return false;
      }
    }
    return true;
  }

  void _save() {
    var ok = true;
    switch (n) {
      case DeclareNode d:
        ok = _checkName('names', list: true);
        if (d.array) ok = _checkExpr('size') && ok;
        if (ok) {
          d.names = _v('names').split(',').map((x) => x.trim()).where((x) => x.isNotEmpty).join(', ');
          d.size = d.array ? _v('size') : '';
        }
      case AssignNode a:
        ok = _checkName('variable', allowIndex: true);
        ok = _checkExpr('expression') && ok;
        if (ok) {
          a.variable = _v('variable');
          a.expression = _v('expression');
        }
      case InputNode i:
        ok = _checkName('variable', allowIndex: true);
        if (ok) i.variable = _v('variable');
      case OutputNode o:
        ok = _checkExpr('expression');
        if (ok) o.expression = _v('expression');
      case IfNode x:
        ok = _checkExpr('expression');
        if (ok) x.expression = _v('expression');
      case WhileNode x:
        ok = _checkExpr('expression');
        if (ok) x.expression = _v('expression');
      case DoNode x:
        ok = _checkExpr('expression');
        if (ok) x.expression = _v('expression');
      case ForNode x:
        ok = _checkName('variable');
        ok = _checkExpr('start') && ok;
        ok = _checkExpr('end') && ok;
        ok = _checkExpr('step', required: false) && ok;
        if (ok) {
          x.variable = _v('variable');
          x.start = _v('start');
          x.end = _v('end');
          x.step = _v('step').isEmpty ? '1' : _v('step');
        }
      case CommentNode c:
        c.text = _fields['text']!.c.text.trim();
      case CallNode c:
        c.expression = _v('expression');
      case UnknownNode():
        break;
    }
    if (ok) {
      Navigator.pop(context, n);
    } else {
      setState(() {});
    }
  }

  void _insert(String s, {bool replace = false}) {
    final f = _lastFocused ?? _fields.values.first;
    final c = f.c;
    if (replace) {
      c.text = s;
      c.selection = TextSelection.collapsed(offset: s.length);
    } else {
      final sel = c.selection.isValid ? c.selection : TextSelection.collapsed(offset: c.text.length);
      final before = c.text.substring(0, sel.start);
      final pad = before.isNotEmpty && !before.endsWith(' ') && s != '"' && s != ')' && s != '(' ? ' ' : '';
      final ins = s == '" "' ? '""' : '$pad$s';
      c.text = before + ins + c.text.substring(sel.end);
      final caret = s == '" "' ? before.length + 1 : before.length + ins.length;
      c.selection = TextSelection.collapsed(offset: caret);
    }
    f.f.requestFocus();
  }

  Widget _text(String key, String label, String initial,
      {String? hint, bool expr = true, bool multiline = false, bool autofocus = false}) {
    final f = _f(key, initial);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: f.c,
        focusNode: f.f,
        autofocus: autofocus,
        autocorrect: false,
        enableSuggestions: !expr,
        smartQuotesType: SmartQuotesType.disabled,
        smartDashesType: SmartDashesType.disabled,
        textCapitalization: TextCapitalization.none,
        keyboardType: multiline ? TextInputType.multiline : TextInputType.text,
        maxLines: multiline ? 4 : 1,
        minLines: 1,
        style: expr ? monoStyle(size: 15, height: 1.2) : null,
        inputFormatters: expr ? [_QuoteFormatter()] : null,
        onSubmitted: multiline ? null : (_) => _save(),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          errorText: f.error,
          errorMaxLines: 3,
          border: const OutlineInputBorder(),
        ),
      ),
    );
  }

  Widget _chips({bool symbols = true, bool varsReplace = false}) {
    final cs = Theme.of(context).colorScheme;
    final chips = <Widget>[
      for (final v in widget.vars)
        ActionChip(
          label: Text(v),
          visualDensity: VisualDensity.compact,
          backgroundColor: cs.primaryContainer,
          onPressed: () => _insert(v, replace: varsReplace),
        ),
      if (symbols)
        for (final s in const ['" "', '&', '=', '!=', '<', '>', '<=', '>=', '+', '-', '*', '/', '(', ')', 'AND', 'OR', 'NOT', 'mod'])
          ActionChip(
            label: Text(s == '" "' ? '"…"' : s, style: monoStyle()),
            visualDensity: VisualDensity.compact,
            onPressed: () => _insert(s),
          ),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(spacing: 6, runSpacing: 4, children: chips),
    );
  }

  List<Widget> _content() {
    switch (n) {
      case DeclareNode d:
        return [
          _text('names', tr('Nome della variabile', 'Variable name'), d.names,
              hint: tr('es. punti (più nomi separati da virgole)', 'e.g. points (several names separated by commas)'), expr: false, autofocus: true),
          Text(tr('Tipo', 'Type')),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final t in VType.values)
              ChoiceChip(label: Text(t.label), selected: d.type == t, onSelected: (_) => setState(() => d.type = t)),
          ]),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Array (elenco di valori)', 'Array (list of values)')),
            value: d.array,
            onChanged: (v) => setState(() => d.array = v),
          ),
          if (d.array) _text('size', tr('Quanti elementi', 'How many items'), d.size.isEmpty ? '10' : d.size),
          _typeHelp(d.type),
        ];
      case AssignNode a:
        return [
          _text('variable', tr('Variabile', 'Variable'), a.variable, hint: tr('dove mettere il risultato', 'where the result goes'), expr: false, autofocus: a.variable.isEmpty),
          _text('expression', tr('Espressione', 'Expression'), a.expression, hint: tr('es. punti + 1', 'e.g. points + 1')),
          _chips(),
        ];
      case InputNode i:
        return [
          _text('variable', tr('Variabile da leggere', 'Variable to read'), i.variable, expr: false, autofocus: i.variable.isEmpty),
          _chips(symbols: false, varsReplace: true),
        ];
      case OutputNode o:
        return [
          _text('expression', tr('Cosa scrivere', 'What to write'), o.expression, hint: tr('es. "Ciao " & nome', 'e.g. "Hello " & name'), autofocus: true),
          _chips(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(tr('Andare a capo dopo', 'New line after')),
            value: o.newline,
            onChanged: (v) => setState(() => o.newline = v),
          ),
          Text(tr('Il testo va tra virgolette. Per unire testo e variabili usare &.', 'Text goes in quotes. To join text and variables use &.'),
              style: Theme.of(context).textTheme.bodySmall),
        ];
      case IfNode x:
        return [
          _text('expression', tr('Condizione', 'Condition'), x.expression, hint: tr('es. voto >= 6', 'e.g. mark >= 6'), autofocus: true),
          _chips(),
        ];
      case WhileNode x:
        return [
          _text('expression', tr('Ripetere finché', 'Repeat while'), x.expression, hint: tr('es. tentativo != segreto', 'e.g. guess != secret'), autofocus: true),
          _chips(),
          Text(tr('Il ciclo controlla la condizione prima di ogni giro.', 'The loop checks the condition before every round.'), style: Theme.of(context).textTheme.bodySmall),
        ];
      case DoNode x:
        return [
          _text('expression', tr('Ripetere finché', 'Repeat while'), x.expression, hint: tr('es. numero != 0', 'e.g. number != 0'), autofocus: true),
          _chips(),
          Text(tr('Il ciclo fa sempre il primo giro, poi controlla la condizione.', 'The loop always runs once, then checks the condition.'),
              style: Theme.of(context).textTheme.bodySmall),
        ];
      case ForNode x:
        return [
          _text('variable', tr('Variabile', 'Variable'), x.variable, hint: tr('es. i', 'e.g. i'), expr: false, autofocus: x.variable.isEmpty),
          _text('start', tr('Da', 'From'), x.start),
          _text('end', tr('A', 'To'), x.end),
          Wrap(spacing: 6, children: [
            ChoiceChip(label: Text(tr('Crescente', 'Up')), selected: !x.descending, onSelected: (_) => setState(() => x.descending = false)),
            ChoiceChip(label: Text(tr('Decrescente', 'Down')), selected: x.descending, onSelected: (_) => setState(() => x.descending = true)),
          ]),
          const SizedBox(height: 12),
          _text('step', tr('Passo', 'Step'), x.step),
          _chips(),
        ];
      case CommentNode c:
        return [_text('text', tr('Commento', 'Comment'), c.text, expr: false, multiline: true, autofocus: true)];
      case CallNode c:
        return [_text('expression', tr('Chiamata', 'Call'), c.expression)];
      case UnknownNode u:
        return [Text(tr('Questo blocco (${u.tag}) non si può modificare qui.', 'This block (${u.tag}) cannot be edited here.'))];
    }
  }

  Widget _typeHelp(VType t) => Text(
        switch (t) {
          VType.integer => tr('Intero: numeri senza virgola, come 7 o -3.', 'Integer: whole numbers, like 7 or -3.'),
          VType.real => tr('Reale: numeri con la virgola, come 2.5 (si scrive con il punto).', 'Real: numbers with decimals, like 2.5.'),
          VType.string => tr('Stringa: testo, come "Ciao".', 'String: text, like "Hello".'),
          VType.boolean => tr('Booleano: vero o falso (true o false).', 'Boolean: true or false.'),
        },
        style: Theme.of(context).textTheme.bodySmall,
      );

  @override
  Widget build(BuildContext context) {
    final kind = kindOf(n);
    final (_, stroke) = BlockColors.of(kind, Theme.of(context).colorScheme);
    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
      title: Row(children: [
        BlockIcon(kind: kind, color: stroke),
        const SizedBox(width: 10),
        Text(blockName(n)),
      ]),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            const SizedBox(height: 8),
            ..._content(),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Annulla', 'Cancel'))),
        FilledButton(onPressed: _save, child: Text(widget.isNew ? tr('Inserisci', 'Insert') : 'OK')),
      ],
    );
  }
}

/// Turns typographic quotes into plain ones while typing.
class _QuoteFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final t = normalizeQuotes(newValue.text);
    return t == newValue.text ? newValue : newValue.copyWith(text: t);
  }
}

/// A small drawing of the block's shape.
class BlockIcon extends StatelessWidget {
  const BlockIcon({super.key, required this.kind, required this.color, this.size = 26});
  final ShapeKind kind;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size(size * 1.4, size), painter: _IconPainter(kind, color, Theme.of(context).colorScheme));
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind, this.color, this.b);
  final ShapeKind kind;
  final Color color;
  final ColorScheme b;
  @override
  void paint(Canvas canvas, Size size) {
    var r = Offset.zero & size;
    if (kind == ShapeKind.decision || kind == ShapeKind.loop) r = r.deflate(1);
    if (kind != ShapeKind.decision && kind != ShapeKind.loop) r = Rect.fromCenter(center: r.center, width: r.width, height: r.height * 0.7);
    final (fill, _) = BlockColors.of(kind, b);
    var path = shapePath(kind, r);
    if (kind == ShapeKind.input || kind == ShapeKind.output) {
      const s = 6.0;
      path = Path()
        ..moveTo(r.left + s, r.top)
        ..lineTo(r.right, r.top)
        ..lineTo(r.right - s, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..close();
    }
    canvas.drawPath(path, Paint()..color = fill);
    canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8);
    if (kind == ShapeKind.loop || kind == ShapeKind.hexagon) {
      final p = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawArc(Rect.fromCircle(center: r.center, radius: r.height * 0.18), 0.6, 4.6, false, p);
    }
  }

  @override
  bool shouldRepaint(_IconPainter old) => old.kind != kind || old.color != color || old.b != b;
}

// ----------------------------------------------------------------- palette

class _Choice {
  const _Choice(this.it, this.en, this.kind, this.make, this.helpIt, this.helpEn, this.example);
  final String it, en;
  final ShapeKind kind;
  final Node Function() make;
  final String helpIt, helpEn;
  final String example;
  String get name => tr(it, en);
  String get help => tr(helpIt, helpEn);
}

final _groups = <(String, String, List<_Choice>)>[
  ('Variabili', 'Variables', [
    _Choice('Dichiara', 'Declare', ShapeKind.declare, DeclareNode.new, 'crea una variabile', 'creates a variable', 'x: Intero'),
    _Choice('Assegna', 'Assign', ShapeKind.assign, AssignNode.new, 'mette un valore', 'stores a value', 'x = x + 1'),
  ]),
  ('Ingresso e uscita', 'Input and output', [
    _Choice('Leggi', 'Input', ShapeKind.input, InputNode.new, 'chiede un valore', 'asks for a value', 'Leggi x'),
    _Choice('Scrivi', 'Output', ShapeKind.output, OutputNode.new, 'mostra un testo', 'shows a text', '"x vale " & x'),
  ]),
  ('Scelte e cicli', 'Choices and loops', [
    _Choice('Se', 'If', ShapeKind.decision, IfNode.new, 'sceglie tra due strade', 'picks one of two paths', 'x > 0'),
    _Choice('Mentre', 'While', ShapeKind.loop, WhileNode.new, 'ripete finché è vero', 'repeats while true', 'x < 10'),
    _Choice('Per', 'For', ShapeKind.hexagon, ForNode.new, 'ripete contando', 'repeats counting', 'i da 1 a 10'),
    _Choice('Fai-Mentre', 'Do-While', ShapeKind.loop, DoNode.new, 'fa, poi controlla', 'runs, then checks', 'x != 0'),
  ]),
  ('Altro', 'Other', [
    _Choice('Commento', 'Comment', ShapeKind.comment, CommentNode.new, 'una nota, non fa nulla', 'a note, does nothing', '// ...'),
  ]),
];

/// Asks which block to insert. Returns a new block, or the pasted one.
/// [where] says where it goes ("dopo …"), shown under the title.
Future<(Node, bool)?> pickBlock(BuildContext context, {Node? clipboard, String? where}) {
  return showModalBottomSheet<(Node, bool)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 720),
    builder: (context) {
      final cs = Theme.of(context).colorScheme;
      final h = MediaQuery.sizeOf(context).height;
      return ConstrainedBox(
        constraints: BoxConstraints(maxHeight: h * .86),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Text('>', style: pixelStyle(size: 13, color: cs.primary)),
                const SizedBox(width: 8),
                Text(tr('INSERISCI UN BLOCCO', 'INSERT A BLOCK'), style: pixelStyle(size: 12, color: cs.onSurface)),
              ]),
              if (where != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4, left: 2),
                  child: Text(where, style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
                ),
              const SizedBox(height: 10),
              if (clipboard != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: appLook.br(10)),
                    ),
                    onPressed: () => Navigator.pop(context, (clipboard.clone(), true)),
                    icon: const Icon(Icons.content_paste),
                    label: Text('${tr('Incolla', 'Paste')}: ${blockName(clipboard)} ${_short(blockText(clipboard))}',
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                  ),
                ),
              for (final (it, en, list) in _groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
                  child: Text(tr(it, en).toUpperCase(), style: pixelStyle(size: 10, color: cs.primary)),
                ),
                LayoutBuilder(builder: (context, c) {
                  final cols = c.maxWidth > 520 ? 4 : 2;
                  final w = (c.maxWidth - (cols - 1) * 8) / cols;
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final ch in list) SizedBox(width: w, child: _ChoiceCard(ch)),
                  ]);
                }),
              ],
              const SizedBox(height: 12),
              Row(children: [
                Icon(Icons.pan_tool_alt_outlined, size: 16, color: cs.onSurfaceVariant),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                      tr('Per spostare un blocco: tenerlo premuto e trascinarlo su un +.',
                          'To move a block: hold it and drag it onto a +.'),
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ),
              ]),
            ]),
          ),
        ),
      );
    },
  );
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard(this.ch);
  final _Choice ch;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final (fill, stroke) = BlockColors.of(ch.kind, cs);
    return Material(
      color: Color.lerp(cs.surfaceContainerHigh, fill, .5),
      shape: RoundedRectangleBorder(
        borderRadius: appLook.br(10),
        side: BorderSide(color: stroke.withValues(alpha: .45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.pop(context, (ch.make(), false)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 8, 10),
          child: Row(children: [
            BlockIcon(kind: ch.kind, color: stroke, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(ch.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                Text(ch.help, style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text(ch.example, style: monoStyle(size: 11.5, color: stroke), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

String _short(String s) => s.length > 30 ? '${s.substring(0, 30)}…' : s;

enum BlockAction { edit, up, down, copy, cut, duplicate, delete }

Future<BlockAction?> blockMenu(BuildContext context, Node n, {required bool canUp, required bool canDown}) {
  return showModalBottomSheet<BlockAction>(
    context: context,
    showDragHandle: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (context) {
      final cs = Theme.of(context).colorScheme;
      final kind = kindOf(n);
      final (_, stroke) = BlockColors.of(kind, cs);
      Widget tile(BlockAction a, IconData icon, String label, {bool enabled = true, Color? color}) => Expanded(
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Material(
                color: cs.surfaceContainerHigh,
                shape: RoundedRectangleBorder(borderRadius: appLook.br(10)),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: enabled ? () => Navigator.pop(context, a) : null,
                  child: Opacity(
                    opacity: enabled ? 1 : .35,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Column(children: [
                        Icon(icon, color: color ?? cs.onSurface),
                        const SizedBox(height: 4),
                        Text(label, style: TextStyle(fontSize: 12.5, color: color ?? cs.onSurface)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 0, 6, 10),
              child: Row(children: [
                BlockIcon(kind: kind, color: stroke, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(blockName(n), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    Text(blockText(n), style: monoStyle(size: 13, color: cs.onSurfaceVariant), maxLines: 2, overflow: TextOverflow.ellipsis),
                  ]),
                ),
              ]),
            ),
            if (n is! UnknownNode)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => Navigator.pop(context, BlockAction.edit),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(tr('Modifica', 'Edit')),
                ),
              ),
            const SizedBox(height: 4),
            Row(children: [
              tile(BlockAction.up, Icons.arrow_upward, tr('Su', 'Up'), enabled: canUp),
              tile(BlockAction.down, Icons.arrow_downward, tr('Giù', 'Down'), enabled: canDown),
              tile(BlockAction.duplicate, Icons.control_point_duplicate, tr('Duplica', 'Duplicate')),
            ]),
            Row(children: [
              tile(BlockAction.copy, Icons.copy, tr('Copia', 'Copy')),
              tile(BlockAction.cut, Icons.content_cut, tr('Taglia', 'Cut')),
              tile(BlockAction.delete, Icons.delete_outline, tr('Elimina', 'Delete'), color: cs.error),
            ]),
            const SizedBox(height: 6),
            Text(
              tr('Suggerimento: tenere premuto il blocco nel diagramma e trascinarlo su un + per spostarlo.',
                  'Tip: hold the block in the diagram and drag it onto a + to move it.'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
          ]),
        ),
      );
    },
  );
}
