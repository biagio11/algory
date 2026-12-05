/// Dialogs to fill in a block, the block palette and the block menu.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../engine/expr.dart';
import '../model/program.dart';
import 'diagram.dart';
import 'style.dart';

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
      if (required) f.error = 'Da completare';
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
      f.error = 'Da completare';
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
        f.error = '«$name» non è un nome valido: lettere, cifre e _, senza spazi, non inizia con una cifra';
        return false;
      }
      if (const ['and', 'or', 'not', 'mod', 'true', 'false'].contains(name.toLowerCase())) {
        f.error = '«$name» è una parola riservata';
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
        style: expr ? monoStyle.copyWith(fontSize: 15, height: 1.2) : null,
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
            label: Text(s == '" "' ? '"…"' : s, style: monoStyle),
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
          _text('names', 'Nome della variabile', d.names,
              hint: 'es. punti (più nomi separati da virgole)', expr: false, autofocus: true),
          const Text('Tipo'),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (final t in VType.values)
              ChoiceChip(label: Text(t.label), selected: d.type == t, onSelected: (_) => setState(() => d.type = t)),
          ]),
          const SizedBox(height: 4),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Array (elenco di valori)'),
            value: d.array,
            onChanged: (v) => setState(() => d.array = v),
          ),
          if (d.array) _text('size', 'Quanti elementi', d.size.isEmpty ? '10' : d.size),
          _typeHelp(d.type),
        ];
      case AssignNode a:
        return [
          _text('variable', 'Variabile', a.variable, hint: 'dove mettere il risultato', expr: false, autofocus: a.variable.isEmpty),
          _text('expression', 'Espressione', a.expression, hint: 'es. punti + 1'),
          _chips(),
        ];
      case InputNode i:
        return [
          _text('variable', 'Variabile da leggere', i.variable, expr: false, autofocus: i.variable.isEmpty),
          _chips(symbols: false, varsReplace: true),
        ];
      case OutputNode o:
        return [
          _text('expression', 'Cosa scrivere', o.expression, hint: 'es. "Ciao " & nome', autofocus: true),
          _chips(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Andare a capo dopo'),
            value: o.newline,
            onChanged: (v) => setState(() => o.newline = v),
          ),
          Text('Il testo va tra virgolette. Per unire testo e variabili usare &.',
              style: Theme.of(context).textTheme.bodySmall),
        ];
      case IfNode x:
        return [
          _text('expression', 'Condizione', x.expression, hint: 'es. voto >= 6', autofocus: true),
          _chips(),
        ];
      case WhileNode x:
        return [
          _text('expression', 'Ripetere finché', x.expression, hint: 'es. tentativo != segreto', autofocus: true),
          _chips(),
          Text('Il ciclo controlla la condizione prima di ogni giro.', style: Theme.of(context).textTheme.bodySmall),
        ];
      case DoNode x:
        return [
          _text('expression', 'Ripetere finché', x.expression, hint: 'es. numero != 0', autofocus: true),
          _chips(),
          Text('Il ciclo fa sempre il primo giro, poi controlla la condizione.',
              style: Theme.of(context).textTheme.bodySmall),
        ];
      case ForNode x:
        return [
          _text('variable', 'Variabile', x.variable, hint: 'es. i', expr: false, autofocus: x.variable.isEmpty),
          _text('start', 'Da', x.start),
          _text('end', 'A', x.end),
          Wrap(spacing: 6, children: [
            ChoiceChip(label: const Text('Crescente'), selected: !x.descending, onSelected: (_) => setState(() => x.descending = false)),
            ChoiceChip(label: const Text('Decrescente'), selected: x.descending, onSelected: (_) => setState(() => x.descending = true)),
          ]),
          const SizedBox(height: 12),
          _text('step', 'Passo', x.step),
          _chips(),
        ];
      case CommentNode c:
        return [_text('text', 'Commento', c.text, expr: false, multiline: true, autofocus: true)];
      case CallNode c:
        return [_text('expression', 'Chiamata', c.expression)];
      case UnknownNode u:
        return [Text('Questo blocco (${u.tag}) non si può modificare qui.')];
    }
  }

  Widget _typeHelp(VType t) => Text(
        switch (t) {
          VType.integer => 'Intero: numeri senza virgola, come 7 o -3.',
          VType.real => 'Reale: numeri con la virgola, come 2.5 (si scrive con il punto).',
          VType.string => 'Stringa: testo, come "Ciao".',
          VType.boolean => 'Booleano: vero o falso (true o false).',
        },
        style: Theme.of(context).textTheme.bodySmall,
      );

  @override
  Widget build(BuildContext context) {
    final kind = switch (n) {
      DeclareNode() => ShapeKind.declare,
      AssignNode() => ShapeKind.assign,
      InputNode() => ShapeKind.input,
      OutputNode() => ShapeKind.output,
      IfNode() => ShapeKind.decision,
      WhileNode() || DoNode() => ShapeKind.loop,
      ForNode() => ShapeKind.hexagon,
      CommentNode() => ShapeKind.comment,
      _ => ShapeKind.other,
    };
    final (_, stroke) = BlockColors.of(kind, Theme.of(context).brightness);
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
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annulla')),
        FilledButton(onPressed: _save, child: Text(widget.isNew ? 'Inserisci' : 'OK')),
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
      CustomPaint(size: Size(size * 1.4, size), painter: _IconPainter(kind, color, Theme.of(context).brightness));
}

class _IconPainter extends CustomPainter {
  _IconPainter(this.kind, this.color, this.b);
  final ShapeKind kind;
  final Color color;
  final Brightness b;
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
  const _Choice(this.name, this.kind, this.make, this.help);
  final String name;
  final ShapeKind kind;
  final Node Function() make;
  final String help;
}

final _choices = <_Choice>[
  _Choice('Dichiara', ShapeKind.declare, DeclareNode.new, 'crea una variabile'),
  _Choice('Assegna', ShapeKind.assign, AssignNode.new, 'mette un valore'),
  _Choice('Leggi', ShapeKind.input, InputNode.new, 'chiede un valore'),
  _Choice('Scrivi', ShapeKind.output, OutputNode.new, 'mostra un testo'),
  _Choice('Se', ShapeKind.decision, IfNode.new, 'sceglie tra due strade'),
  _Choice('Mentre', ShapeKind.loop, WhileNode.new, 'ripete finché vero'),
  _Choice('Per', ShapeKind.hexagon, ForNode.new, 'ripete contando'),
  _Choice('Fai-Mentre', ShapeKind.loop, DoNode.new, 'fa, poi controlla'),
  _Choice('Commento', ShapeKind.comment, CommentNode.new, 'una nota'),
];

/// Asks which block to insert. Returns a new block, or the pasted one.
Future<(Node, bool)?> pickBlock(BuildContext context, {Node? clipboard}) {
  return showModalBottomSheet<(Node, bool)>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) {
      final b = Theme.of(context).brightness;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.only(left: 6, bottom: 8),
              child: Text('Inserisci un blocco', style: Theme.of(context).textTheme.titleMedium),
            ),
            if (clipboard != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FilledButton.tonalIcon(
                  onPressed: () => Navigator.pop(context, (clipboard.clone(), true)),
                  icon: const Icon(Icons.content_paste),
                  label: Text('Incolla: ${blockName(clipboard)} ${_short(blockText(clipboard))}'),
                ),
              ),
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth > 560 ? 3 : 2;
              final w = (c.maxWidth - (cols - 1) * 8) / cols;
              return Wrap(spacing: 8, runSpacing: 8, children: [
                for (final ch in _choices)
                  SizedBox(
                    width: w,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        alignment: Alignment.centerLeft,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => Navigator.pop(context, (ch.make(), false)),
                      child: Row(children: [
                        BlockIcon(kind: ch.kind, color: BlockColors.of(ch.kind, b).$2, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(ch.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(ch.help,
                                style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
                          ]),
                        ),
                      ]),
                    ),
                  ),
              ]);
            }),
          ]),
        ),
      );
    },
  );
}

String _short(String s) => s.length > 30 ? '${s.substring(0, 30)}…' : s;

enum BlockAction { edit, up, down, copy, cut, delete }

Future<BlockAction?> blockMenu(BuildContext context, Node n, {required bool canUp, required bool canDown}) {
  return showModalBottomSheet<BlockAction>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        ListTile(
          title: Text(blockName(n), style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(_short(blockText(n))),
        ),
        const Divider(height: 1),
        if (n is! UnknownNode)
          ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Modifica'),
              onTap: () => Navigator.pop(context, BlockAction.edit)),
        Row(children: [
          Expanded(
            child: ListTile(
                enabled: canUp,
                leading: const Icon(Icons.arrow_upward),
                title: const Text('Su'),
                onTap: () => Navigator.pop(context, BlockAction.up)),
          ),
          Expanded(
            child: ListTile(
                enabled: canDown,
                leading: const Icon(Icons.arrow_downward),
                title: const Text('Giù'),
                onTap: () => Navigator.pop(context, BlockAction.down)),
          ),
        ]),
        Row(children: [
          Expanded(
            child: ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('Copia'),
                onTap: () => Navigator.pop(context, BlockAction.copy)),
          ),
          Expanded(
            child: ListTile(
                leading: const Icon(Icons.content_cut),
                title: const Text('Taglia'),
                onTap: () => Navigator.pop(context, BlockAction.cut)),
          ),
        ]),
        ListTile(
            leading: Icon(Icons.delete_outline, color: Theme.of(context).colorScheme.error),
            title: Text('Elimina', style: TextStyle(color: Theme.of(context).colorScheme.error)),
            onTap: () => Navigator.pop(context, BlockAction.delete)),
        const SizedBox(height: 8),
      ]),
    ),
  );
}
