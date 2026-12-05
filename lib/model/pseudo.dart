/// Pseudocode in Italian, one line per row, each linked to its block so the
/// running block can be highlighted.
library;

import 'program.dart';

class PseudoLine {
  const PseudoLine(this.indent, this.text, this.node, {this.keyword = false});
  final int indent;
  final String text;
  final Node? node;
  final bool keyword; // closing lines like "Fine se"
}

List<PseudoLine> pseudocode(Program p) {
  final out = <PseudoLine>[const PseudoLine(0, 'Inizio', null, keyword: true)];
  _lines(p.body, 1, out);
  out.add(const PseudoLine(0, 'Fine', null, keyword: true));
  return out;
}

void _lines(List<Node> body, int ind, List<PseudoLine> out) {
  for (final n in body) {
    switch (n) {
      case DeclareNode():
        out.add(PseudoLine(ind, 'Dichiara ${n.names}: ${n.type.label}${n.array ? '[${n.size}]' : ''}', n));
      case AssignNode():
        out.add(PseudoLine(ind, '${n.variable} = ${n.expression}', n));
      case InputNode():
        out.add(PseudoLine(ind, 'Leggi ${n.variable}', n));
      case OutputNode():
        out.add(PseudoLine(ind, 'Scrivi ${n.expression}', n));
      case CommentNode():
        out.add(PseudoLine(ind, '// ${n.text}', n));
      case CallNode():
        out.add(PseudoLine(ind, 'Chiama ${n.expression}', n));
      case UnknownNode():
        out.add(PseudoLine(ind, '// blocco ${n.tag}', n));
      case IfNode():
        out.add(PseudoLine(ind, 'Se ${n.expression} allora', n));
        _lines(n.thenBody, ind + 1, out);
        if (n.elseBody.isNotEmpty) {
          out.add(PseudoLine(ind, 'Altrimenti', n, keyword: true));
          _lines(n.elseBody, ind + 1, out);
        }
        out.add(PseudoLine(ind, 'Fine se', n, keyword: true));
      case WhileNode():
        out.add(PseudoLine(ind, 'Mentre ${n.expression}', n));
        _lines(n.body, ind + 1, out);
        out.add(PseudoLine(ind, 'Fine mentre', n, keyword: true));
      case DoNode():
        out.add(PseudoLine(ind, 'Fai', n, keyword: true));
        _lines(n.body, ind + 1, out);
        out.add(PseudoLine(ind, 'Mentre ${n.expression}', n));
      case ForNode():
        out.add(PseudoLine(ind, 'Per ${forText(n)}', n));
        _lines(n.body, ind + 1, out);
        out.add(PseudoLine(ind, 'Fine per', n, keyword: true));
    }
  }
}

String pseudocodeText(Program p) =>
    pseudocode(p).map((l) => '${'    ' * l.indent}${l.text}').join('\n');
