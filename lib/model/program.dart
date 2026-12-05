/// The program model: a list of blocks, like a Flowgorithm "Main" function.
library;

import '../app/i18n.dart';

/// Variable types, with the names used in .fprg files and in the interface.
enum VType {
  integer('Integer', 'Intero'),
  real('Real', 'Reale'),
  string('String', 'Stringa'),
  boolean('Boolean', 'Booleano');

  const VType(this.fprg, this.it);
  final String fprg;
  final String it;
  String get label => tr(it, fprg);

  static VType fromFprg(String s) =>
      VType.values.firstWhere((t) => t.fprg.toLowerCase() == s.toLowerCase(), orElse: () => VType.integer);
}

/// A block of the flowchart. Bodies are mutable lists so the editor can
/// insert and remove blocks in place.
sealed class Node {
  Node clone();
}

class DeclareNode extends Node {
  DeclareNode({this.names = '', this.type = VType.integer, this.array = false, this.size = ''});
  String names; // one or more names separated by commas
  VType type;
  bool array;
  String size;

  List<String> get nameList => names.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  @override
  DeclareNode clone() => DeclareNode(names: names, type: type, array: array, size: size);
}

class AssignNode extends Node {
  AssignNode({this.variable = '', this.expression = ''});
  String variable;
  String expression;
  @override
  AssignNode clone() => AssignNode(variable: variable, expression: expression);
}

class InputNode extends Node {
  InputNode({this.variable = ''});
  String variable;
  @override
  InputNode clone() => InputNode(variable: variable);
}

class OutputNode extends Node {
  OutputNode({this.expression = '', this.newline = true});
  String expression;
  bool newline;
  @override
  OutputNode clone() => OutputNode(expression: expression, newline: newline);
}

class CommentNode extends Node {
  CommentNode({this.text = ''});
  String text;
  @override
  CommentNode clone() => CommentNode(text: text);
}

class IfNode extends Node {
  IfNode({this.expression = '', List<Node>? thenBody, List<Node>? elseBody})
      : thenBody = thenBody ?? [],
        elseBody = elseBody ?? [];
  String expression;
  final List<Node> thenBody;
  final List<Node> elseBody;
  @override
  IfNode clone() => IfNode(
      expression: expression,
      thenBody: thenBody.map((n) => n.clone()).toList(),
      elseBody: elseBody.map((n) => n.clone()).toList());
}

class WhileNode extends Node {
  WhileNode({this.expression = '', List<Node>? body}) : body = body ?? [];
  String expression;
  final List<Node> body;
  @override
  WhileNode clone() => WhileNode(expression: expression, body: body.map((n) => n.clone()).toList());
}

class DoNode extends Node {
  DoNode({this.expression = '', List<Node>? body}) : body = body ?? [];
  String expression;
  final List<Node> body;
  @override
  DoNode clone() => DoNode(expression: expression, body: body.map((n) => n.clone()).toList());
}

class ForNode extends Node {
  ForNode({
    this.variable = '',
    this.start = '1',
    this.end = '10',
    this.descending = false,
    this.step = '1',
    List<Node>? body,
  }) : body = body ?? [];
  String variable;
  String start;
  String end;
  bool descending;
  String step;
  final List<Node> body;
  @override
  ForNode clone() => ForNode(
      variable: variable,
      start: start,
      end: end,
      descending: descending,
      step: step,
      body: body.map((n) => n.clone()).toList());
}

/// A function call block. Kept so files survive a round trip, not run.
class CallNode extends Node {
  CallNode({this.expression = ''});
  String expression;
  @override
  CallNode clone() => CallNode(expression: expression);
}

/// A block this app does not know (for example from a newer version of
/// Flowgorithm). Its XML is written back unchanged.
class UnknownNode extends Node {
  UnknownNode(this.tag, this.xml);
  final String tag;
  final String xml;
  @override
  UnknownNode clone() => UnknownNode(tag, xml);
}

class Program {
  Program({
    Map<String, String>? attributes,
    List<Node>? body,
    this.fileVersion = '3.0',
    List<String>? otherFunctions,
  })  : attributes = attributes ?? {'name': '', 'authors': '', 'about': ''},
        body = body ?? [],
        otherFunctions = otherFunctions ?? [];

  /// The `<attributes>` of the file, in order (name, authors, about, saved...).
  final Map<String, String> attributes;
  final List<Node> body;
  String fileVersion;

  /// Functions other than Main, kept as raw XML so they are not lost.
  final List<String> otherFunctions;

  String get name => attributes['name'] ?? '';
  set name(String v) => attributes['name'] = v;
  String get authors => attributes['authors'] ?? '';
  set authors(String v) => attributes['authors'] = v;
  String get about => attributes['about'] ?? '';
  set about(String v) => attributes['about'] = v;
}

/// The bodies (lists of blocks) contained directly in a block.
List<List<Node>> childLists(Node n) => switch (n) {
      IfNode() => [n.thenBody, n.elseBody],
      WhileNode() => [n.body],
      DoNode() => [n.body],
      ForNode() => [n.body],
      _ => const [],
    };

/// Calls [f] on every block, depth first, in program order.
void walk(List<Node> body, void Function(Node n) f) {
  for (final n in body) {
    f(n);
    for (final l in childLists(n)) {
      walk(l, f);
    }
  }
}

/// The text shown inside the block in the diagram.
String blockText(Node n) => switch (n) {
      DeclareNode() =>
        '${n.names.isEmpty ? '?' : n.names}: ${n.type.label}${n.array ? '[${n.size}]' : ''}',
      AssignNode() => '${n.variable.isEmpty ? '?' : n.variable} = ${n.expression.isEmpty ? '?' : n.expression}',
      InputNode() => n.variable.isEmpty ? '?' : n.variable,
      OutputNode() => n.expression.isEmpty ? '?' : n.expression,
      CommentNode() => n.text,
      IfNode() => n.expression.isEmpty ? '?' : n.expression,
      WhileNode() => n.expression.isEmpty ? '?' : n.expression,
      DoNode() => n.expression.isEmpty ? '?' : n.expression,
      ForNode() => forText(n),
      CallNode() => n.expression,
      UnknownNode() => '[${n.tag}]',
    };

String forText(ForNode n) {
  final dir = n.descending ? tr(' (decrescente)', ' (down)') : '';
  final step = n.step.trim().isEmpty || n.step.trim() == '1' ? '' : tr(', passo ${n.step}', ', step ${n.step}');
  return '${n.variable.isEmpty ? '?' : n.variable} ${tr('da', 'from')} ${n.start} ${tr('a', 'to')} ${n.end}$dir$step';
}

/// The block's name, as in the palette.
String blockName(Node n) => switch (n) {
      DeclareNode() => tr('Dichiara', 'Declare'),
      AssignNode() => tr('Assegna', 'Assign'),
      InputNode() => tr('Leggi', 'Input'),
      OutputNode() => tr('Scrivi', 'Output'),
      CommentNode() => tr('Commento', 'Comment'),
      IfNode() => tr('Se', 'If'),
      WhileNode() => tr('Mentre', 'While'),
      DoNode() => tr('Fai-Mentre', 'Do-While'),
      ForNode() => tr('Per', 'For'),
      CallNode() => tr('Chiama', 'Call'),
      UnknownNode() => tr('Blocco sconosciuto', 'Unknown block'),
    };
