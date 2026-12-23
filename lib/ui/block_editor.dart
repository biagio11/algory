/// The form to fill in a block and the menus of the arrows and the blocks.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app/settings.dart';
import '../app/theme.dart';
import '../engine/expr.dart';
import '../model/program.dart';
import 'diagram.dart';
import 'widgets/sheet.dart';

/// Opens the form for [original] and returns the edited copy, or null.
Future<Node?> editBlock(BuildContext context, Node original, List<String> vars, {bool isNew = false}) {
  return showSheet<Node>(
    context,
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
    return SheetBody(
      title: blockName(n),
      subtitle: widget.isNew ? tr('Nuovo blocco', 'New block') : tr('Modifica il blocco', 'Edit the block'),
      leading: BlockIcon(kind: kind, color: stroke),
      actions: SheetActions(ok: widget.isNew ? tr('Inserisci', 'Insert') : tr('Salva', 'Save'), onOk: _save),
      children: _content(),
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
  const _Choice(this.it, this.en, this.kind, this.make, this.helpIt, this.helpEn, this.exIt, this.exEn);
  final String it, en;
  final ShapeKind kind;
  final Node Function() make;
  final String helpIt, helpEn;
  final String exIt, exEn;
  String get name => tr(it, en);
  String get help => tr(helpIt, helpEn);
  String get example => tr(exIt, exEn);
}

typedef _Group = (String it, String en, List<_Choice> blocks);

/// The columns of the menu, by category as in Flowgorithm. On a phone the
/// first two go above the others.
final _columns = <List<_Group>>[
  [
    ('Leggi e scrivi', 'Input and output', [
      _Choice('Leggi', 'Input', ShapeKind.input, InputNode.new, 'chiede un valore', 'asks for a value', 'Leggi x', 'Input x'),
      _Choice('Scrivi', 'Output', ShapeKind.output, OutputNode.new, 'mostra un testo', 'shows a text', '"x vale " & x', '"x is " & x'),
    ]),
  ],
  [
    ('Variabili', 'Variables', [
      _Choice('Dichiara', 'Declare', ShapeKind.declare, DeclareNode.new, 'crea una variabile', 'creates a variable', 'x: Intero', 'x: Integer'),
      _Choice('Assegna', 'Assign', ShapeKind.assign, AssignNode.new, 'mette un valore', 'stores a value', 'x = x + 1', 'x = x + 1'),
    ]),
  ],
  [
    ('Scelta', 'Choice', [
      _Choice('Se', 'If', ShapeKind.decision, IfNode.new, 'sceglie tra due strade', 'picks one of two paths', 'x > 0', 'x > 0'),
    ]),
    ('Altro', 'Other', [
      _Choice('Commento', 'Comment', ShapeKind.comment, CommentNode.new, 'una nota, non fa nulla', 'a note, does nothing', '// ...', '// ...'),
    ]),
  ],
  [
    ('Cicli', 'Loops', [
      _Choice('Mentre', 'While', ShapeKind.loop, WhileNode.new, 'ripete finché è vero', 'repeats while true', 'x < 10', 'x < 10'),
      _Choice('Per', 'For', ShapeKind.hexagon, ForNode.new, 'ripete contando', 'repeats counting', 'i da 1 a 10', 'i from 1 to 10'),
      _Choice('Fai-Mentre', 'Do-While', ShapeKind.loop, DoNode.new, 'fa, poi controlla', 'runs, then checks', 'x != 0', 'x != 0'),
    ]),
  ],
];

/// "Assegna" for one block, "3 blocchi" for more.
String blocksName(List<Node> nodes) =>
    nodes.length == 1 ? blockName(nodes.first) : tr('${nodes.length} blocchi', '${nodes.length} blocks');

/// The menu of an arrow, next to it: paste, or a new block to insert.
/// Returns the new block, or null for "paste"; nothing if it was closed.
Future<(Node?,)?> insertMenu(BuildContext context, Rect at, {required List<Node> clipboard}) {
  final wide = isWide(context);
  Widget column(List<_Group> groups) => Expanded(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (it, en, blocks) in groups) ...[
              _GroupTitle(tr(it, en)),
              for (final ch in blocks) _ChoiceTile(ch, help: wide),
            ],
          ]),
        ),
      );
  Widget row(Iterable<List<_Group>> cols) =>
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final c in cols) column(c)]);
  return showPopup<(Node?,)>(
    context,
    at,
    width: wide ? 600 : 344,
    builder: (context) => Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (clipboard.isNotEmpty) ...[
        _MenuRow(
          icon: Icons.content_paste,
          label: '${tr('Incolla', 'Paste')} ${clipboard.length == 1 ? '«${_short(blockText(clipboard.first))}»' : blocksName(clipboard)}',
          onTap: () => Navigator.pop(context, (null,)),
        ),
        const SizedBox(height: 4),
      ],
      if (wide) row(_columns) else ...[row(_columns.take(2)), row(_columns.skip(2))],
    ]),
  );
}

class _GroupTitle extends StatelessWidget {
  const _GroupTitle(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    return Container(
      margin: const EdgeInsets.only(top: 2, bottom: 3),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: .14), borderRadius: appLook.br(6)),
      child: Text(text,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: cs.onSurface)),
    );
  }
}

/// A block to insert: its shape as in the diagram with the name inside, and
/// an example below. [help] adds what it does, where there is room.
class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile(this.ch, {required this.help});
  final _Choice ch;
  final bool help;
  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    final diamond = ch.kind == ShapeKind.decision || ch.kind == ShapeKind.loop;
    final tile = InkWell(
      borderRadius: appLook.br(8),
      onTap: () => Navigator.pop<(Node?,)>(context, (ch.make(),)),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          CustomPaint(
            painter: _ShapePainter(ch.kind, cs),
            child: SizedBox(
              width: diamond ? 128 : 112,
              height: diamond ? 40 : 31,
              child: Center(
                child: Text(ch.name,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling, // it has to fit in the shape
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: BlockColors.text(cs))),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(ch.example,
              style: monoStyle(size: 11.5, color: cs.onSurface, height: 1.2), maxLines: 1, overflow: TextOverflow.ellipsis),
          if (help)
            Text(ch.help,
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
        ]),
      ),
    );
    return help ? tile : Tooltip(message: ch.help, child: tile);
  }
}

class _ShapePainter extends CustomPainter {
  _ShapePainter(this.kind, this.cs);
  final ShapeKind kind;
  final ColorScheme cs;
  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(1);
    final (fill, stroke) = BlockColors.of(kind, cs);
    final path = shapePath(kind, r);
    final line = Paint()
      ..color = stroke
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(path, Paint()..color = fill);
    kind == ShapeKind.comment ? drawDashed(canvas, path, line) : canvas.drawPath(path, line);
    if (kind == ShapeKind.declare) canvas.drawLine(Offset(r.left + 7, r.top), Offset(r.left + 7, r.bottom), line);
  }

  @override
  bool shouldRepaint(_ShapePainter old) => old.kind != kind || old.cs != cs;
}

class _MenuRow extends StatelessWidget {
  const _MenuRow({required this.icon, required this.label, required this.onTap, this.color});
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Opacity(
      opacity: onTap == null ? .35 : 1,
      child: InkWell(
        borderRadius: appLook.br(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          child: Row(children: [
            Icon(icon, size: 20, color: color ?? cs.onSurfaceVariant),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14, color: color ?? cs.onSurface),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis),
            ),
          ]),
        ),
      ),
    );
  }
}

/// The colour among [options] that stands out most on [bg], pushed toward
/// [toward] until it reaches a contrast of 4.5 (the usual reading threshold).
Color readableOn(Color bg, List<Color> options, {Color? toward}) {
  final l = bg.computeLuminance();
  double contrast(Color c) {
    final a = c.computeLuminance();
    return (math.max(a, l) + .05) / (math.min(a, l) + .05);
  }

  var best = options.reduce((a, b) => contrast(a) >= contrast(b) ? a : b);
  if (toward != null) {
    final start = best;
    for (var t = .1; contrast(best) < 4.5 && t <= 1; t += .1) {
      best = Color.lerp(start, toward, t)!;
    }
  }
  return best;
}

String _short(String s) => s.length > 30 ? '${s.substring(0, 30)}…' : s;

enum BlockAction { edit, up, down, select, copy, cut, duplicate, delete }

/// The menu of a block, next to it.
Future<BlockAction?> blockMenu(BuildContext context, Rect at, Node n, {required bool canUp, required bool canDown}) {
  return showPopup<BlockAction>(
    context,
    at,
    width: 230,
    builder: (context) {
      Widget row(BlockAction a, IconData icon, String label, {bool enabled = true, Color? color}) =>
          _MenuRow(icon: icon, label: label, color: color, onTap: enabled ? () => Navigator.pop(context, a) : null);
      return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (n is! UnknownNode) row(BlockAction.edit, Icons.edit_outlined, tr('Modifica', 'Edit')),
        Row(children: [
          Expanded(child: row(BlockAction.up, Icons.arrow_upward, tr('Su', 'Up'), enabled: canUp)),
          Expanded(child: row(BlockAction.down, Icons.arrow_downward, tr('Giù', 'Down'), enabled: canDown)),
        ]),
        const Divider(height: 9),
        row(BlockAction.copy, Icons.copy, tr('Copia', 'Copy')),
        row(BlockAction.cut, Icons.content_cut, tr('Taglia', 'Cut')),
        row(BlockAction.duplicate, Icons.control_point_duplicate, tr('Duplica', 'Duplicate')),
        row(BlockAction.select, Icons.select_all, tr('Seleziona più blocchi', 'Select more blocks')),
        const Divider(height: 9),
        row(BlockAction.delete, Icons.delete_outline, tr('Elimina', 'Delete'), color: Theme.of(context).colorScheme.error),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 4, 10, 4),
          child: Text(
            isWide(context)
                ? tr('Per spostarlo: trascinarlo su una freccia.', 'To move it: drag it onto an arrow.')
                : tr('Per spostarlo: tenerlo premuto e trascinarlo su una freccia.', 'To move it: hold it and drag it onto an arrow.'),
            style: TextStyle(fontSize: 12, height: 1.3, color: context.cs.onSurfaceVariant),
          ),
        ),
      ]);
    },
  );
}

/// Shown at the bottom of the diagram while blocks are selected: how many,
/// what to do next and the actions on all of them.
class SelectionBar extends StatelessWidget {
  const SelectionBar({super.key, required this.nodes, required this.onAction, required this.onClose});
  final List<Node> nodes;
  final void Function(BlockAction a) onAction;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final cs = context.cs;
    Widget action(BlockAction a, IconData icon, String label, {Color? color}) => Expanded(
          child: InkWell(
            borderRadius: appLook.br(8),
            onTap: () => onAction(a),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 21, color: color ?? cs.onSurface),
                const SizedBox(height: 2),
                Text(label, style: TextStyle(fontSize: 12, color: color ?? cs.onSurface), maxLines: 1),
              ]),
            ),
          ),
        );
    return Material(
      color: context.bc.panelHi,
      elevation: 6,
      shape: RoundedRectangleBorder(borderRadius: appLook.br(12), side: BorderSide(color: cs.primary)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            const SizedBox(width: 6),
            Expanded(
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: nodes.length == 1 ? tr('1 blocco. ', '1 block. ') : '${blocksName(nodes)}. ',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(
                      text: nodes.length == 1
                          ? tr('Toccare l\'ultimo blocco da prendere.', 'Tap the last block to take.')
                          : tr('Si trascinano insieme su una freccia.', 'Drag them together onto an arrow.'),
                      style: TextStyle(color: cs.onSurfaceVariant)),
                ]),
                style: const TextStyle(fontSize: 13),
                maxLines: 2,
              ),
            ),
            IconButton(
              tooltip: tr('Togli la selezione (Esc)', 'Clear the selection (Esc)'),
              visualDensity: VisualDensity.compact,
              onPressed: onClose,
              icon: const Icon(Icons.close, size: 20),
            ),
          ]),
          Row(children: [
            action(BlockAction.copy, Icons.copy, tr('Copia', 'Copy')),
            action(BlockAction.cut, Icons.content_cut, tr('Taglia', 'Cut')),
            action(BlockAction.duplicate, Icons.control_point_duplicate, tr('Duplica', 'Duplicate')),
            action(BlockAction.delete, Icons.delete_outline, tr('Elimina', 'Delete'), color: cs.error),
          ]),
        ]),
      ),
    );
  }
}
