/// Pseudocode in Italian, one line per row, each linked to its block so the
/// running block can be highlighted.
library;

import '../app/i18n.dart';
import 'program.dart';

class PseudoLine {
  const PseudoLine(this.indent, this.text, this.node, {this.keyword = false});
  final int indent;
  final String text;
  final Node? node;
  final bool keyword; // closing lines like "Fine se"
}

List<PseudoLine> pseudocode(Program p) {
  final out = <PseudoLine>[PseudoLine(0, tr('Inizio', 'Start'), null, keyword: true)];
  _lines(p.body, 1, out);
  out.add(PseudoLine(0, tr('Fine', 'End'), null, keyword: true));
  return out;
}

void _lines(List<Node> body, int ind, List<PseudoLine> out) {
  for (final n in body) {
    switch (n) {
      case DeclareNode():
        out.add(PseudoLine(ind, '${tr('Dichiara', 'Declare')} ${n.names}: ${n.type.label}${n.array ? '[${n.size}]' : ''}', n));
      case AssignNode():
        out.add(PseudoLine(ind, '${n.variable} = ${n.expression}', n));
      case InputNode():
        out.add(PseudoLine(ind, '${tr('Leggi', 'Input')} ${n.variable}', n));
      case OutputNode():
        out.add(PseudoLine(ind, '${tr('Scrivi', 'Output')} ${n.expression}', n));
      case CommentNode():
        out.add(PseudoLine(ind, '// ${n.text}', n));
      case CallNode():
        out.add(PseudoLine(ind, '${tr('Chiama', 'Call')} ${n.expression}', n));
      case UnknownNode():
        out.add(PseudoLine(ind, '// ${tr('blocco', 'block')} ${n.tag}', n));
      case IfNode():
        out.add(PseudoLine(ind, tr('Se ${n.expression} allora', 'If ${n.expression} then'), n));
        _lines(n.thenBody, ind + 1, out);
        if (n.elseBody.isNotEmpty) {
          out.add(PseudoLine(ind, tr('Altrimenti', 'Else'), n, keyword: true));
          _lines(n.elseBody, ind + 1, out);
        }
        out.add(PseudoLine(ind, tr('Fine se', 'End if'), n, keyword: true));
      case WhileNode():
        out.add(PseudoLine(ind, tr('Mentre ${n.expression}', 'While ${n.expression}'), n));
        _lines(n.body, ind + 1, out);
        out.add(PseudoLine(ind, tr('Fine mentre', 'End while'), n, keyword: true));
      case DoNode():
        out.add(PseudoLine(ind, tr('Fai', 'Do'), n, keyword: true));
        _lines(n.body, ind + 1, out);
        out.add(PseudoLine(ind, tr('Mentre ${n.expression}', 'While ${n.expression}'), n));
      case ForNode():
        out.add(PseudoLine(ind, '${tr('Per', 'For')} ${forText(n)}', n));
        _lines(n.body, ind + 1, out);
        out.add(PseudoLine(ind, tr('Fine per', 'End for'), n, keyword: true));
    }
  }
}

String pseudocodeText(Program p) =>
    pseudocode(p).map((l) => '${'    ' * l.indent}${l.text}').join('\n');
